import '../cart/cart_feedback.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/home_back.dart';
import '../home/published_content.dart';
import '../../core/auth_gate.dart';
import '../../core/guest_session.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/money.dart';
import '../../presentation/v2/workflow_header.dart';
import '../addresses/address_selector.dart';
import '../cart/cart_components.dart' show cartCount;
import 'checkout_components.dart';
import 'checkout_copy.dart';
import 'checkout_readiness.dart';

String? resolveCheckoutAddressId({
  required List<Address> addresses,
  required String? currentId,
  required String? persistedId,
  required bool selectionInitialized,
  required bool persistedSelectionLoaded,
}) {
  if (addresses.isEmpty) return null;
  final currentIsValid = addresses.any((item) => item.id == currentId);
  if (selectionInitialized && currentIsValid) return currentId;
  if (!persistedSelectionLoaded) return currentIsValid ? currentId : null;
  final persistedIsValid = addresses.any((item) => item.id == persistedId);
  if (persistedIsValid) return persistedId;
  return addresses.where((item) => item.isDefault).firstOrNull?.id ??
      addresses.first.id;
}

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});
  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  bool _showItems = false;
  String? _selected;
  String _delivery = 'STANDARD', _payment = 'CASH_ON_DELIVERY';
  bool _selectionInitialized = false, _busy = false;
  String? _error;

  ({String owner, String quote})? uncertainOrder;
  bool _checkingStored = true;
  bool _storageUnavailable = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(authProvider.select((state) => state.value?.id), (
      _,
      owner,
    ) {
      uncertainOrder = null;
      _error = null;
      _storageUnavailable = false;
      _checkingStored = owner != null;
      if (owner != null) _readReceipt(owner);
    }, fireImmediately: true);
  }

  Future<void> _readReceipt(String owner) async {
    try {
      final receipt = await ref.read(cartDraftStoreProvider).receipt(owner);
      if (!mounted || ref.read(authProvider).value?.id != owner) return;
      setState(() {
        if (receipt != null && receipt.isNotEmpty) {
          uncertainOrder = (owner: owner, quote: receipt);
        }
        _checkingStored = false;
      });
    } catch (_) {
      if (mounted && ref.read(authProvider).value?.id == owner) {
        // Keep submission blocked until we know whether a receipt exists.
        setState(() => _storageUnavailable = true);
      }
    }
  }

  Future<void> _forgetReceipt(String owner) async {
    try {
      await ref.read(cartDraftStoreProvider).rememberReceipt(owner, null);
    } catch (_) {
      // A later read-only receipt check remains safe if the storage is locked.
    }
  }

  Future<void> _checkReceipt() async {
    final attempt = uncertainOrder;
    if (_busy ||
        attempt == null ||
        ref.read(authProvider).value?.id != attempt.owner) {
      return;
    }
    final copy = CheckoutCopy.of(context);
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(apiClientProvider)
          .get<Map<String, dynamic>>(
            '/orders/accepted/',
            query: {'checkout_version': attempt.quote},
          );
      if (!mounted || ref.read(authProvider).value?.id != attempt.owner) return;
      final order = Order.fromJson(result.data!);
      await _forgetReceipt(attempt.owner);
      if (!mounted || ref.read(authProvider).value?.id != attempt.owner) return;
      ref.invalidate(ordersProvider);
      ref.invalidate(cartProvider);
      uncertainOrder = null;
      context.go('/orders/${order.id}/confirmation', extra: order);
    } catch (e) {
      if (!mounted || ref.read(authProvider).value?.id != attempt.owner) return;
      final missing = e is ApiException && e.statusCode == 404;
      if (missing) await _forgetReceipt(attempt.owner);
      if (mounted && ref.read(authProvider).value?.id == attempt.owner) {
        setState(() {
          if (missing) {
            uncertainOrder = null;
            _error = copy.t(
              'سفارش با این رسید یافت نشد. سبد و سفارش‌ها را پیش از ثبت دوباره بررسی کنید.',
              'No order was found for this review. Check your cart and orders before submitting again.',
            );
          } else {
            _error = copy.t(
              'رسید هنوز بررسی نشد. پس از اتصال دوباره بررسی کنید.',
              'Could not check the receipt. Reconnect and check again.',
            );
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(addressesProvider);
    ref.invalidate(checkoutRxProvider);
    ref.invalidate(checkoutQuoteProvider);
    await ref.read(cartProvider.notifier).refresh();
  }

  Future<void> _changeAddress() async {
    if (ref.read(authProvider).value == null) {
      context.push(authenticationLocation('login', '/checkout'));
      return;
    }
    final selected = await showAddressSelector(context, ref);
    if (!mounted) return;
    if (selected != null) {
      setState(() {
        _selected = selected;
        _delivery = 'STANDARD';
        _selectionInitialized = true;
        _error = null;
      });
    }
  }

  Future<void> _editCart() async {
    await context.push('/cart');
    if (mounted) await _refresh();
  }

  Future<void> _prescription() async {
    await context.push('/prescription');
    if (mounted) await _refresh();
  }

  String _issue(CheckoutCopy copy, CheckoutCartIssue issue) => switch (issue) {
    CheckoutCartIssue.empty => copy.empty,
    CheckoutCartIssue.stock => copy.stock,
    CheckoutCartIssue.price => copy.price,
  };

  Future<void> _confirmAndPlaceOrder(CheckoutQuote quote) async {
    if (_busy ||
        _selected == null ||
        _checkingStored ||
        uncertainOrder != null) {
      return;
    }
    final owner = ref.read(authProvider).value?.id;
    if (owner == null) return;
    bool currentOwner() => mounted && ref.read(authProvider).value?.id == owner;
    final displayed = ref.read(cartProvider).value;
    if (displayed == null) return;
    final copy = CheckoutCopy.of(context);
    final quotedTotal = formatV2Afn(quote.total, copy.language);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(copy.place),
        content: Text(
          '${copy.confirmBody}\n\n${copy.currentTotal}: $quotedTotal',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(copy.cancel),
          ),
          FilledButton(
            key: const Key('checkout-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(copy.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !currentOwner() ||
        _busy ||
        _selected != quote.addressId ||
        ref.read(offlineProvider)) {
      return;
    }
    final addressId = _selected;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await ref.read(authProvider.future);
      if (user == null || user.id != owner || !currentOwner()) {
        throw ApiException(copy.identity);
      }
      final api = ref.read(apiClientProvider);
      // Re-read the owner-scoped exact address and latest cart before submission.
      // Server transaction remains the final authority for FEFO/prices/stock/Rx.
      final address = await api.get<Map<String, dynamic>>(
        '/addresses/$addressId/',
      );
      if (!currentOwner() || address.data?['id'] != addressId) {
        throw ApiException(copy.missingAddress);
      }
      await ref.read(cartProvider.notifier).refresh();
      if (!currentOwner()) return;
      final current = ref.read(cartProvider);
      if (current.hasError || !current.hasValue) {
        throw ApiException(copy.loadFailure);
      }
      if (checkoutPricingChanged(displayed, current.requireValue)) {
        throw ApiException(
          DariStrings.t(
            'قیمت‌ها تغییر کرده‌اند. مجموع تازه را بررسی و دوباره تأیید کنید.',
            'Prices changed. Review the updated total and confirm again.',
          ),
          code: 'pricing_changed',
        );
      }
      final issue = checkoutCartIssue(current.requireValue);
      if (issue != null) throw ApiException(_issue(copy, issue));
      if (!await verifyCheckoutPrescriptions(api, current.requireValue)) {
        throw ApiException(copy.rxBody);
      }
      if (!currentOwner() || ref.read(offlineProvider)) return;
      // Persist only the opaque checkout version before sending. On a lost
      // response or process restart, offer a GET receipt lookup, never a POST.
      await ref
          .read(cartDraftStoreProvider)
          .rememberReceipt(owner, quote.version);
      if (!currentOwner()) return;
      uncertainOrder = (owner: user.id, quote: quote.version);
      final response = await api.post<Map<String, dynamic>>(
        '/orders/',
        data: {
          'address_id': addressId,
          'channel': 'mobile',
          'checkout_version': quote.version,
          'replay': true,
          'delivery_method': quote.delivery,
          'payment_method': quote.payment,
          'pricing_version': quote.pricingVersion,
        },
      );
      final order = Order.fromJson(response.data!);
      if (!currentOwner()) return;
      await _forgetReceipt(owner);
      if (!currentOwner()) return;
      uncertainOrder = null;
      ref.invalidate(ordersProvider);
      ref.invalidate(cartProvider);
      if (mounted) context.go('/orders/${order.id}/confirmation', extra: order);
    } on ApiException catch (error) {
      if (!currentOwner()) return;
      // A gateway timeout can arrive after the server accepted the order.
      if (error.statusCode != null &&
          error.statusCode! < 500 &&
          error.statusCode != 408) {
        if (uncertainOrder != null) await _forgetReceipt(owner);
        if (!currentOwner()) return;
        uncertainOrder = null;
      }
      final revised =
          error.code == 'pricing_changed' || error.code == 'checkout_changed';
      if (revised) {
        if (uncertainOrder != null) await _forgetReceipt(owner);
        if (!currentOwner()) return;
        uncertainOrder = null;
        ref.invalidate(checkoutQuoteProvider);
        await ref.read(cartProvider.notifier).refresh();
      }
      if (error.statusCode == 401) {
        if (!currentOwner()) return;
        await ref.read(authProvider.notifier).sessionExpired();
      }
      if (currentOwner()) {
        setState(
          () => _error = uncertainOrder != null
              ? copy.uncertain
              : error.statusCode == 401
              ? copy.identity
              : revised
              ? DariStrings.t(
                  'قیمت‌ها تغییر کرده‌اند. مجموع تازه را بررسی و دوباره تأیید کنید.',
                  'Prices changed. Review the updated total and confirm again.',
                )
              : cartFailure(error, copy.failure, language: copy.language),
        );
      }
    } catch (_) {
      if (currentOwner()) {
        setState(
          () => _error = uncertainOrder == null ? copy.failure : copy.uncertain,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = CheckoutCopy.of(context);
    ref.watch(pricingRefreshProvider);
    final auth = ref.watch(authProvider);
    final addresses = ref.watch(addressesProvider);
    final persisted = ref.watch(selectedAddressIdProvider);
    final cart = ref.watch(cartProvider);
    final offline = ref.watch(offlineProvider);
    final records = addresses.value ?? const <Address>[];
    if (addresses.hasValue) {
      _selected = resolveCheckoutAddressId(
        addresses: records,
        currentId: _selected,
        persistedId: persisted.value,
        selectionInitialized: _selectionInitialized,
        persistedSelectionLoaded: persisted.hasValue,
      );
      if (_selected != null) _selectionInitialized = true;
      if (records.isEmpty) _selectionInitialized = false;
    }
    final selected = records.where((a) => a.id == _selected).firstOrNull;
    final value = cart.value;
    final hasRx = value?.items.any((line) => line.requiresPrescription) == true;
    final rx = hasRx
        ? ref.watch(checkoutRxProvider(value!))
        : const AsyncData(true);
    final issue = value == null ? null : checkoutCartIssue(value);
    final quoteKey = (
      address: selected?.id ?? '',
      delivery: _delivery,
      payment: _payment,
      pricing: value?.pricingVersion ?? '',
    );
    final quote =
        selected != null &&
            auth.value != null &&
            value != null &&
            issue == null &&
            !offline
        ? ref.watch(checkoutQuoteProvider(quoteKey))
        : null;
    final acceptedQuote =
        quote != null &&
            !quote.hasError &&
            !quote.isLoading &&
            quote.value?.addressId == selected?.id
        ? quote.value
        : null;
    final ready =
        !_checkingStored &&
        uncertainOrder == null &&
        acceptedQuote != null &&
        auth.value != null &&
        selected != null &&
        cart.hasValue &&
        !cart.hasError &&
        !cart.isLoading &&
        !addresses.hasError &&
        !addresses.isLoading &&
        rx.value == true &&
        !rx.hasError &&
        !rx.isLoading &&
        issue == null &&
        !offline &&
        !_busy;
    final buttonInk = ready ? Colors.white : V2.of(context).muted;
    final border = BorderSide(color: V2.of(context).line);
    Widget section(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
      sliver: SliverToBoxAdapter(child: child),
    );
    return SavingPopScope(
      saving: _busy,
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        appBar: WorkflowHeader(
          copy.title,
          height: WorkflowHeader.compactHeight,
          backKey: const Key('address-back'),
          fallback: '/cart',
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_storageUnavailable && auth.value != null)
                CheckoutMessage(
                  message: copy.receiptUnavailable,
                  error: true,
                  action: TextButton(
                    key: const Key('checkout-retry-storage'),
                    onPressed: () {
                      if (!_storageUnavailable) return;
                      final owner = ref.read(authProvider).value?.id;
                      if (owner == null) return;
                      setState(() => _storageUnavailable = false);
                      _readReceipt(owner);
                    },
                    child: Text(copy.retry),
                  ),
                )
              else if (_error != null)
                CheckoutMessage(
                  key: const Key('checkout-error'),
                  message: _error!,
                  error: true,
                ),
              if (uncertainOrder != null &&
                  !_busy &&
                  uncertainOrder?.owner == auth.value?.id)
                TextButton.icon(
                  key: const Key('checkout-recover-receipt'),
                  onPressed: _checkReceipt,
                  icon: const Icon(Icons.receipt_outlined),
                  label: Text(
                    copy.t(
                      'بررسی ثبت سفارش',
                      'Check whether the order was placed',
                    ),
                  ),
                ),
              FilledButton(
                key: const Key('checkout-place'),
                onPressed: ready
                    ? () => _confirmAndPlaceOrder(acceptedQuote)
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: V2.action,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_busy)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: buttonInk,
                        ),
                      ),
                    if (_busy) const SizedBox(width: 10),
                    Text(
                      _busy
                          ? (uncertainOrder == null
                                ? copy.placing
                                : copy.checkingReceipt)
                          : copy.place,
                      style: V2.text(
                        16,
                        color: buttonInk,
                        weight: FontWeight.w600,
                      ),
                    ),
                    if (acceptedQuote != null) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 17,
                        child: VerticalDivider(
                          color: buttonInk.withValues(alpha: 0.6),
                          width: 1,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          formatV2Afn(
                            acceptedQuote.total,
                            Localizations.localeOf(context).languageCode,
                          ),
                          overflow: TextOverflow.ellipsis,
                          style: V2.text(
                            14,
                            color: buttonInk,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                section(const PublishedNotices(placement: 'CHECKOUT')),
                const SliverToBoxAdapter(child: SizedBox(height: 6)),
                section(const CheckoutProgress()),
                section(
                  CheckoutAddress(
                    address: selected,
                    authenticated: auth.value != null,
                    onChange: _busy ? null : _changeAddress,
                  ),
                ),
                section(
                  CheckoutMethods(
                    quote: acceptedQuote,
                    payment: _payment,
                    delivery: _delivery,
                    busy: _busy || quote?.isLoading == true,
                    onPayment: (v) => setState(() {
                      _payment = v;
                      _error = null;
                    }),
                    onDelivery: (v) => setState(() {
                      _delivery = v;
                      _error = null;
                    }),
                  ),
                ),
                if (auth.isLoading || addresses.isLoading || cart.isLoading)
                  section(const LinearProgressIndicator(minHeight: 2)),
                if (addresses.hasError || cart.hasError || auth.hasError)
                  section(
                    CheckoutMessage(
                      message: copy.loadFailure,
                      error: !offline,
                      action: CheckoutAction(
                        label: copy.retry,
                        onPressed: _busy ? null : _refresh,
                      ),
                    ),
                  ),
                if (value != null) ...[
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                        decoration: BoxDecoration(
                          color: V2.of(context).panel,
                          border: Border(
                            top: border,
                            left: border,
                            right: border,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                copy.items(cartCount(value.items.length)),
                                style: V2.text(
                                  16,
                                  color: V2.of(context).ink,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              key: const Key('checkout-expand-items'),
                              onPressed: () =>
                                  setState(() => _showItems = !_showItems),
                              tooltip: _showItems
                                  ? MaterialLocalizations.of(
                                      context,
                                    ).expandedIconTapHint
                                  : MaterialLocalizations.of(
                                      context,
                                    ).collapsedIconTapHint,
                              icon: Icon(
                                _showItems
                                    ? Icons.expand_less
                                    : StitchSymbols.expandMore,
                              ),
                            ),
                            CheckoutAction(
                              key: const Key('checkout-edit-cart'),
                              label: copy.editCart,
                              onPressed: _busy ? null : _editCart,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_showItems)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.builder(
                        itemCount: value.items.length,
                        itemBuilder: (context, index) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: V2.of(context).panel,
                            border: Border(left: border, right: border),
                          ),
                          child: Column(
                            children: [
                              if (index > 0)
                                Divider(height: 1, color: V2.of(context).line),
                              CheckoutItem(item: value.items[index]),
                            ],
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: V2.of(context).panel,
                          border: Border(
                            left: border,
                            right: border,
                            bottom: border,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasRx)
                    section(
                      CheckoutPrescription(
                        valid: rx.value == true,
                        loading: rx.isLoading,
                        failed: rx.hasError,
                        onPressed: _busy
                            ? null
                            : rx.hasError
                            ? () => ref.invalidate(checkoutRxProvider(value))
                            : _prescription,
                      ),
                    ),
                ],

                if (value != null)
                  section(CheckoutSummary(cart: value, quote: acceptedQuote)),
                if (quote?.hasError == true)
                  section(
                    CheckoutMessage(
                      message: quote?.error is ApiException
                          ? cartFailure(
                              quote!.error! as ApiException,
                              copy.quoteFailure,
                              language: copy.language,
                            )
                          : copy.quoteFailure,
                      action: CheckoutAction(
                        label: copy.retry,
                        onPressed: () =>
                            ref.invalidate(checkoutQuoteProvider(quoteKey)),
                      ),
                    ),
                  ),
                if (issue != null)
                  section(
                    CheckoutMessage(
                      message: _issue(copy, issue),
                      action: CheckoutAction(
                        label: copy.editCart,
                        onPressed: _busy ? null : _editCart,
                      ),
                    ),
                  ),
                if (offline)
                  section(
                    CheckoutMessage(
                      message: copy.offline,
                      action: CheckoutAction(
                        label: copy.retry,
                        onPressed: _busy ? null : _refresh,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
