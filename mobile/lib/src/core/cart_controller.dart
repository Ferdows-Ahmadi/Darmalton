part of 'providers.dart';

final cartProvider = AsyncNotifierProvider<CartController, Cart>(
  CartController.new,
);

typedef _CartScope = ({String? auth, String? owner, int generation});

class CartController extends AsyncNotifier<Cart> {
  ApiClient get _api => ref.read(apiClientProvider);
  GuestSessionStore get _guest => ref.read(guestSessionStoreProvider);
  CartDraftStore get _drafts => ref.read(cartDraftStoreProvider);
  Future<void> _tail = Future.value();

  _CartScope get _scope {
    final auth = ref.read(authProvider).value?.id;
    return (
      auth: auth,
      owner: auth ?? ref.read(offlineOwnerProvider),
      generation: ref.read(authProvider.notifier)._authenticationGeneration,
    );
  }

  bool _active(_CartScope s) => ref.mounted && _scope == s;
  void _guard(_CartScope s) {
    if (!_active(s)) throw const ApiException('Request superseded');
  }

  // Sequence rapid local edits and reconnects. A new session has its own queue
  // so a late HTTP response can never hold the next account hostage.
  Future<T> _run<T>(Future<T> Function(_CartScope) action) {
    final s = _scope;
    final result = _tail.then((_) async {
      if (state.isLoading && !state.hasValue) await future;
      _guard(s);
      return action(s);
    });
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<Cart> build() async {
    _tail = Future.value();
    ref.watch(offlineOwnerProvider);
    await ref.watch(authProvider.future);
    final s = _scope;
    ref.listen(offlineProvider, (old, next) {
      if (old == true && !next && _active(s)) unawaited(refresh());
    });
    final saved = await _saved(s);
    _guard(s);
    if (saved.lines.isNotEmpty || ref.read(offlineProvider)) {
      if (!ref.read(offlineProvider)) {
        Future<void>.delayed(Duration.zero, () {
          if (_active(s)) return refresh();
        });
      }
      return _preview(saved.lines);
    }
    return _sync(s, saved);
  }

  Future<CartDraft> _saved(_CartScope s) async {
    final owner = s.owner;
    if (owner == null) return CartDraft('', await _guest.loadCart());
    return await _drafts.read(owner) ?? const CartDraft('', []);
  }

  Future<Cart> _server(_CartScope s) async {
    _guard(s);
    final response = await _api.get<Map<String, dynamic>>('/cart/');
    _guard(s);
    final cart = Cart.fromJson(response.data!);
    if (cart.branchId.isNotEmpty && _api.pricingBranchId != cart.branchId) {
      _api.pricingBranchId = cart.branchId;
      scheduleMicrotask(() {
        if (_active(s) && _api.pricingBranchId == cart.branchId) {
          ref.read(pricingRevisionProvider.notifier).refresh();
        }
      });
    }
    return cart;
  }

  Cart _preview(List<GuestCartEntry> entries, {String id = 'draft:local'}) {
    final estimate = id != 'guest';
    final items = <CartItem>[];
    var subtotal = 0;
    for (final e in entries.where((e) => e.quantity > 0)) {
      final m = e.medicine;
      final price = m.currentPrice ?? (estimate ? m.lastKnownPrice : null);
      final amount = moneyToMinorUnits(price) * e.quantity;
      subtotal += amount;
      items.add(
        CartItem(
          id: e.lineId ?? 'guest:${m.id}',
          medicine: m,
          quantity: e.quantity,
          availableQuantity: estimate ? 0 : m.availableQuantity,
          pricing: estimate ? null : m.pricing,
          unitPrice: price,
          lineTotal: price == null ? null : minorUnitsToMoney(amount),
        ),
      );
    }
    return Cart(id: id, items: items, subtotal: minorUnitsToMoney(subtotal));
  }

  Future<Cart> _refreshGuest(_CartScope s, List<GuestCartEntry> rows) async {
    var stale = false;
    final checked = <GuestCartEntry>[];
    for (var i = 0; i < rows.length; i += 3) {
      _guard(s);
      checked.addAll(
        await Future.wait(
          rows.skip(i).take(3).map((e) async {
            try {
              final result = await _api.get<Map<String, dynamic>>(
                '/medicines/${e.medicine.id}/',
              );
              return e.copyWith(medicine: Medicine.fromJson(result.data!));
            } on ApiException catch (error) {
              stale = true;
              if (error.statusCode == null && _active(s)) {
                ref.read(offlineProvider.notifier).markOffline();
              }
              return e;
            }
          }),
        ),
      );
    }
    _guard(s);
    if (checked.isNotEmpty) await _guest.saveCart(checked);
    return _preview(checked, id: stale ? 'draft:local' : 'guest');
  }

  Future<void> _apply(_CartScope s, String cartId, GuestCartEntry line) async {
    _guard(s);
    await _api.post(
      '/cart/draft/',
      data: {
        'cart_id': cartId,
        'medicine_id': line.medicine.id,
        'item_id': line.lineId,
        'previous': line.previous,
        'quantity': line.quantity,
      },
    );
    _guard(s);
  }

  Future<Cart> _sync(_CartScope s, CartDraft draft) async {
    _guard(s);
    if (s.owner == null) return _refreshGuest(s, draft.lines);
    if (s.auth == null) return _preview(draft.lines);
    final owner = s.auth!;
    try {
      var cart = await _server(s);
      var changed = false;
      if (draft.pending) {
        if (draft.cartId.isNotEmpty && draft.cartId != cart.id) {
          return _preview(draft.lines, id: 'draft:conflict');
        }
        if (draft.cartId.isEmpty) {
          await _drafts.write(owner, CartDraft(cart.id, draft.lines));
        }
        for (final line in draft.lines.where((e) => e.changed)) {
          await _apply(s, cart.id, line);
        }
        cart = await _server(s);
      }
      final guest = [...await _guest.loadCart()];
      while (guest.isNotEmpty) {
        _guard(s);
        final line = guest.first;
        final existing = cart.items
            .where((i) => i.medicine.id == line.medicine.id)
            .firstOrNull;
        // Never overwrite an existing line on another device. Only new guest
        // lines are imported. A lost success is recognized by the next GET.
        if (existing == null) {
          draft = CartDraft(cart.id, [
            ...CartDraft.capture(cart).lines,
            ...guest,
          ]);
          await _apply(s, cart.id, line);
          changed = true;
        }
        guest.removeAt(0);
        await _guest.saveCart(guest);
      }
      if (changed) cart = await _server(s);
      _guard(s);
      await _drafts.write(owner, CartDraft.capture(cart));
      _guard(s);
      return cart;
    } on ApiException catch (error) {
      _guard(s);
      if (error.statusCode == 401) {
        await ref.read(authProvider.notifier).sessionExpired();
        rethrow;
      }
      if (error.statusCode == null || error.statusCode! >= 500) {
        ref.read(offlineProvider.notifier).markOffline();
        return _preview(draft.lines);
      }
      if (draft.pending &&
          const {400, 404, 405, 409}.contains(error.statusCode)) {
        return _preview(draft.lines, id: 'draft:conflict');
      }
      rethrow;
    }
  }

  Future<void> refresh() => _run((s) async {
    final next = await AsyncValue.guard(() async => _sync(s, await _saved(s)));
    if (_active(s)) state = next;
  });

  Future<void> useOnlineCart() => _run((s) async {
    if (s.auth == null || state.value?.id != 'draft:conflict') return;
    final cart = await _server(s);
    await _drafts.write(s.auth!, CartDraft.capture(cart));
    _guard(s);
    await _guest.saveCart([]);
    _guard(s);
    state = AsyncData(cart);
  });

  Future<void> _edit(
    _CartScope s,
    Medicine medicine,
    int quantity,
    Future<void> Function() online,
  ) async {
    final owner = s.owner;
    final cached =
        draftCart(state.value) ||
        (!medicine.inStock && medicine.canDraftOffline) ||
        ref.read(offlineProvider) ||
        (owner != null && s.auth == null);
    if (owner != null && !cached) {
      try {
        await online();
        _guard(s);
        final cart = await _server(s);
        await _drafts.write(owner, CartDraft.capture(cart));
        _guard(s);
        state = AsyncData(cart);
        return;
      } on ApiException catch (error) {
        _guard(s);
        // Lost responses may already have changed the cart. Only preserve
        // absolute OTC intent. Never repeat the original additive request.
        if (error.statusCode != null ||
            !medicine.canDraftOffline ||
            state.value == null) {
          rethrow;
        }
        ref.read(offlineProvider.notifier).markOffline();
      }
    }
    if (medicine.requiresPrescriptionForPurchase ||
        !medicine.canOrder ||
        (cached && quantity > 0 && !medicine.canDraftOffline)) {
      throw ApiException(
        DariStrings.t(
          'برای این بسته به اینترنت وصل شوید.',
          'Connect to check this pack.',
        ),
      );
    }
    final draft = await _saved(s);
    _guard(s);
    final lines = [...draft.lines];
    final index = lines.indexWhere((e) => e.medicine.id == medicine.id);
    if (index < 0) {
      if (quantity <= 0) return;
      lines.add(GuestCartEntry(medicine: medicine, quantity: quantity));
    } else if (quantity <= 0 && lines[index].previous == 0) {
      lines.removeAt(index);
    } else {
      lines[index] = lines[index].copyWith(quantity: quantity);
    }
    final next = CartDraft(draft.cartId, lines);
    if (owner == null) {
      await _guest.saveCart(lines);
    } else {
      await _drafts.write(owner, next);
    }
    _guard(s);
    state = AsyncData(_preview(lines));
    if (!ref.read(offlineProvider)) {
      final live = await _sync(s, next);
      _guard(s);
      state = AsyncData(live);
    }
  }

  Future<void> add(
    Medicine medicine, {
    int quantity = 1,
    String? prescriptionId,
  }) => _run((s) async {
    if (!medicine.canOrder || quantity < 1) {
      throw ApiException(
        DariStrings.t(
          'وضعیت عرضه در دست بررسی فارمسست است.',
          'Dispensing status is under pharmacist review.',
        ),
      );
    }
    if (medicine.requiresPrescriptionForPurchase &&
        (prescriptionId == null || prescriptionId.isEmpty)) {
      throw ApiException(
        DariStrings.t(
          'برای این بسته نسخهٔ تأییدشده لازم است.',
          'This pack requires an approved prescription.',
        ),
      );
    }
    final current =
        state.value?.items
            .where((e) => e.medicine.id == medicine.id)
            .firstOrNull
            ?.quantity ??
        0;
    await _edit(s, medicine, current + quantity, () async {
      await _api.post(
        '/cart/items/',
        data: {
          'medicine_id': medicine.id,
          'quantity': quantity,
          'prescription_id': ?prescriptionId,
        },
      );
    });
  });

  Future<void> updateQuantity(CartItem item, int quantity) => _run(
    (s) => _edit(s, item.medicine, quantity, () async {
      await _api.patch('/cart/items/${item.id}/', data: {'quantity': quantity});
    }),
  );

  Future<void> remove(String id) => _run((s) async {
    final item = state.value?.items.where((i) => i.id == id).firstOrNull;
    if (item == null) return;
    await _edit(s, item.medicine, 0, () async {
      await _api.delete('/cart/items/$id/');
    });
  });

  Future<({int added, int alreadyPresent})> addApprovedMedicines(
    String prescriptionId, {
    String? medicineId,
  }) => _run((s) async {
    if (s.auth == null || ref.read(offlineProvider) || draftCart(state.value)) {
      throw ApiException(
        DariStrings.t(
          'نخست سبد را آنلاین بررسی کنید.',
          'Check the cart online first.',
        ),
      );
    }
    final action = medicineId == null
        ? 'add-authorized-to-cart'
        : 'add-selected-to-cart';
    final response = await _api.post<Map<String, dynamic>>(
      '/prescriptions/$prescriptionId/$action/',
      data: {'medicine_id': ?medicineId},
    );
    _guard(s);
    final data = response.data!;
    final cart = Cart.fromJson(data['cart'] as Map<String, dynamic>);
    await _drafts.write(s.auth!, CartDraft.capture(cart));
    _guard(s);
    state = AsyncData(cart);
    return (
      added: data['added_count'] as int? ?? 0,
      alreadyPresent: data['already_present_count'] as int? ?? 0,
    );
  });
}
