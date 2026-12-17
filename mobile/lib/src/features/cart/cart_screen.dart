import '../../presentation/v2/product_card.dart';
import '../addresses/address_selector.dart';
import '../../core/auth_gate.dart';
import '../../presentation/v2/tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/guest_session.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart'
    show MainScaffold, CustomerDestination, AsyncMessage;
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/workflow_header.dart';
import 'cart_components.dart';
import 'cart_feedback.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep the scroll view alive through refreshes, quantities and removals.
    final phase = ref.watch(
      cartProvider.select(
        (value) => (value.hasValue, value.isLoading, value.hasError),
      ),
    );
    return MainScaffold(
      destination: CustomerDestination.cart,
      animateCartBadge: true,
      hasUsableContent: phase.$1,
      onOfflineRetry: ref.read(cartProvider.notifier).refresh,
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        appBar: phase.$1
            ? null
            : WorkflowHeader(DariStrings.t('سبد خرید', 'Your cart')),
        body: phase.$1
            ? const SafeArea(bottom: false, child: _CartBody())
            : phase.$3
            ? AsyncMessage(
                message: DariStrings.t(
                  'سبد بارگیری نشد.',
                  'Could not load your cart.',
                ),
                onRetry: ref.read(cartProvider.notifier).refresh,
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _CartBody extends ConsumerStatefulWidget {
  const _CartBody();
  @override
  ConsumerState<_CartBody> createState() => _CartBodyState();
}

class _CartBodyState extends ConsumerState<_CartBody> {
  final listKey = GlobalKey<SliverAnimatedListState>();
  final busy = ValueNotifier<bool>(false);
  late final List<String> ids;
  late Map<String, CartItem> snapshots;
  late bool settledEmpty;
  Timer? emptyTimer;

  @override
  void initState() {
    super.initState();
    final items = ref.read(cartProvider).requireValue.items;
    ids = items.map((item) => item.id).toList();
    snapshots = {for (final item in items) item.id: item};
    settledEmpty = items.isEmpty;
    ref.listenManual(cartProvider, (_, next) {
      if (next.value != null) sync(next.value!.items);
    });
  }

  void sync(List<CartItem> items) {
    emptyTimer?.cancel();
    final duration = V2Motion.of(context, const Duration(milliseconds: 240));
    final nextIds = items.map((item) => item.id).toSet();
    for (var index = ids.length - 1; index >= 0; index--) {
      if (nextIds.contains(ids[index])) continue;
      final removed = snapshots[ids.removeAt(index)]!;
      listKey.currentState?.removeItem(
        index,
        (context, animation) => SizeTransition(
          sizeFactor: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: FadeTransition(
            opacity: animation,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CartLineCard(item: removed, enabled: false),
            ),
          ),
        ),
        duration: duration,
      );
    }
    snapshots = {for (final item in items) item.id: item};
    for (var index = 0; index < items.length; index++) {
      if (ids.contains(items[index].id)) continue;
      ids.insert(index, items[index].id);
      listKey.currentState?.insertItem(index, duration: duration);
    }
    if (items.isNotEmpty && settledEmpty) setState(() => settledEmpty = false);
    if (items.isEmpty && !settledEmpty) {
      // Only empty-state presentation waits; totals/badge already reflect state.
      emptyTimer = Timer(duration, () {
        if (mounted) setState(() => settledEmpty = true);
      });
    }
  }

  @override
  void dispose() {
    emptyTimer?.cancel();
    busy.dispose();
    super.dispose();
  }

  Future<void> mutate(Future<void> Function() operation) async {
    if (busy.value) return;
    busy.value = true;
    try {
      await operation();
      if (!mounted) return;
      // refresh() reports load failures through AsyncValue rather than throwing.
      final error = ref.read(cartProvider).error;
      if (error != null) throw error;
    } catch (error) {
      if (mounted) {
        final fallback = DariStrings.t(
          'تغییر سبد انجام نشد. دوباره کوشش کنید.',
          'Could not update your cart. Please try again.',
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiException ? cartFailure(error, fallback) : fallback,
            ),
          ),
        );
      }
    } finally {
      if (mounted) busy.value = false;
    }
  }

  Future<bool> confirm({CartItem? item}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            item == null
                ? DariStrings.t('پاک کردن همه محصولات؟', 'Clear all items?')
                : DariStrings.t('حذف از سبد خرید؟', 'Remove from cart?'),
          ),
          content: Text(
            item == null
                ? DariStrings.t(
                    'همه محصولات از سبد خرید حذف می‌شوند.',
                    'All items will be removed from your cart.',
                  )
                : DariStrings.t(
                    '${item.medicine.displayName} از سبد حذف شود؟',
                    'Remove ${item.medicine.displayName} from the cart?',
                    pashto: '${item.medicine.displayName} له ټوکرۍ لرې شي؟',
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(DariStrings.t('خیر', 'Cancel')),
            ),
            FilledButton(
              key: const ValueKey('confirm-cart-remove'),
              style: FilledButton.styleFrom(
                backgroundColor: CartColors.destructive,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                item == null
                    ? DariStrings.t('پاک کردن همه', 'Clear all')
                    : DariStrings.t('حذف', 'Remove'),
              ),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> remove(CartItem item) async {
    if (busy.value || !await confirm(item: item) || !mounted) return;
    await mutate(() => ref.read(cartProvider.notifier).remove(item.id));
  }

  Future<void> clear() async {
    if (busy.value || !await confirm() || !mounted) return;
    await mutate(() async {
      final current = List<CartItem>.of(
        ref.read(cartProvider).requireValue.items,
      );
      for (final item in current) {
        if (!mounted) break;
        // Reuse exact-item persistence. Stop on failure; never hide unremoved rows.
        await ref.read(cartProvider.notifier).remove(item.id);
        final error = ref.read(cartProvider).error;
        if (error != null) throw error;
      }
    });
  }

  @override
  Widget build(BuildContext context) => settledEmpty
      ? Column(
          children: [
            WorkflowHeader(DariStrings.t('سبد خرید', 'Your cart')),
            _DraftNotice(
              onDiscard: () =>
                  mutate(ref.read(cartProvider.notifier).useOnlineCart),
            ),
            Expanded(
              child: CartEmptyState(onDiscover: () => context.go('/catalogue')),
            ),
          ],
        )
      : CustomScrollView(
          key: const PageStorageKey('cart-scroll'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(4, 3, 8, 9),
              sliver: SliverToBoxAdapter(
                child: CartTitle(busy: busy, onClear: clear),
              ),
            ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
              sliver: SliverToBoxAdapter(child: _CartAddress()),
            ),
            SliverToBoxAdapter(
              child: _DraftNotice(
                onDiscard: () =>
                    mutate(ref.read(cartProvider.notifier).useOnlineCart),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverAnimatedList(
                key: listKey,
                initialItemCount: ids.length,
                itemBuilder: (context, index, animation) => SizeTransition(
                  sizeFactor: animation,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _LiveCartLine(
                      key: ValueKey(ids[index]),
                      id: ids[index],
                      busy: busy,
                      onRemove: remove,
                      onQuantity: (item, quantity) => mutate(
                        () => ref
                            .read(cartProvider.notifier)
                            .updateQuantity(item, quantity),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: V2.of(context).panel,
                    border: Border.all(color: V2.of(context).line),
                    borderRadius: V2.cardRadius,
                  ),
                  child: CartFooter(busy: busy),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: _CareShelf()),
          ],
        );
}

class _DraftNotice extends ConsumerWidget {
  const _DraftNotice({required this.onDiscard});
  final VoidCallback onDiscard;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider).value;
    final offline = ref.watch(offlineProvider);
    if (!draftCart(cart) && !offline) return const SizedBox.shrink();
    final conflict = cart?.id == 'draft:conflict';
    final t = DariStrings.t;
    final useOnline = t(
      'استفاده از سبد آنلاین',
      'Use online cart',
      pashto: 'آنلاین ټوکرۍ وکاروئ',
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: V2.of(context).tint,
        borderRadius: V2.cardRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            conflict
                ? t(
                    'تغییرات این دستگاه تأیید نشد. قیمت و موجودی را در سبد آنلاین بررسی کنید.',
                    'Some edits could not be verified. Check prices and stock in the online cart.',
                    pashto:
                        'ځینې بدلونونه تایید نه شول. په آنلاین ټوکرۍ کې بیې او موجودي وګورئ.',
                  )
                : t(
                    'پیش‌نویس روی این دستگاه است. قیمت‌ها تخمینی‌اند. پس از اتصال، قیمت و موجودی دوباره بررسی می‌شود.',
                    'Draft on this device. Prices are estimates. We’ll recheck prices and stock when connected.',
                    pashto:
                        'مسوده دلته خوندي ده. بیې اټکلي دي. له نښلېدو وروسته بیې او موجودي بیا کتل کېږي.',
                  ),
            textDirection: DariStrings.isEnglish
                ? TextDirection.ltr
                : TextDirection.rtl,
            style: V2.text(13, color: V2.of(context).ink),
          ),
          if (!offline)
            Wrap(
              children: [
                TextButton(
                  onPressed: ref.read(cartProvider.notifier).refresh,
                  child: Text(
                    t('بررسی دوباره', 'Check again', pashto: 'بیا وګورئ'),
                  ),
                ),
                if (conflict)
                  TextButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(useOnline),
                          content: Text(
                            t(
                              'تغییرات تأییدنشدهٔ این دستگاه حذف شود؟',
                              'Discard unconfirmed edits on this phone?',
                              pashto:
                                  'په دې وسیله کې ناتایید شوي بدلونونه لرې شي؟',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: Text(
                                t('انصراف', 'Cancel', pashto: 'لغوه کول'),
                              ),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: Text(useOnline),
                            ),
                          ],
                        ),
                      );
                      if (context.mounted && confirmed == true) onDiscard();
                    },
                    child: Text(useOnline),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _LiveCartLine extends ConsumerWidget {
  const _LiveCartLine({
    required this.id,
    required this.busy,
    required this.onRemove,
    required this.onQuantity,
    super.key,
  });
  final String id;
  final ValueNotifier<bool> busy;
  final void Function(CartItem) onRemove;
  final void Function(CartItem, int) onQuantity;

  CartItem? find(Cart? cart) {
    for (final item in cart?.items ?? <CartItem>[]) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(
      cartProvider.select((value) {
        final i = find(value.value);
        final m = i?.medicine;
        // Structural selection avoids rebuilding unchanged refreshed row instances.
        return (
          i?.quantity,
          i?.lineTotal,
          i?.unitPrice,
          i?.availableQuantity,
          i?.authorization?.status,
          i?.authorization?.remaining,
          i?.authorization?.limit,
          m?.id,
          m?.retailImage,
          m?.retailPackSummary,
          m?.displayName,
          m?.brandName,
          m?.brandNameDari,
          m?.strength,
          m?.dosageForm,
          m?.dosageFormDari,
          m?.packSize,
          m?.prescriptionRequired,
        );
      }),
    );
    final item = find(ref.read(cartProvider).value);
    if (item == null) return const SizedBox.shrink();
    return CartLineCard(
      item: item,
      busy: busy,
      saved: ref.watch(
        favoritesProvider.select(
          (v) => v.value?.contains(item.medicine.id) ?? false,
        ),
      ),
      onFavorite: () async {
        try {
          await ref.read(favoritesProvider.notifier).toggleSku(item.medicine);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  DariStrings.t(
                    'ذخیره نشد. دوباره کوشش کنید.',
                    'Could not save. Try again.',
                  ),
                ),
              ),
            );
          }
        }
      },
      onRemove: () => onRemove(item),
      onDecrease: item.quantity <= 1
          ? null
          : () => onQuantity(item, item.quantity - 1),
      onIncrease:
          (item.quantity >= item.availableQuantity &&
                  !(draftCart(ref.watch(cartProvider).value) &&
                      item.medicine.canDraftOffline)) ||
              (item.authorization != null &&
                  (!item.authorization!.approved ||
                      item.authorization!.remaining <= 0))
          ? null
          : () => onQuantity(item, item.quantity + 1),
    );
  }
}

class _CartAddress extends ConsumerWidget {
  const _CartAddress();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value, t = DariStrings.t;
    final records = user == null
        ? const <Address>[]
        : (ref.watch(addressesProvider).value ?? const <Address>[]);
    final selected = user == null
        ? null
        : ref.watch(selectedAddressIdProvider).value;
    final address =
        records.where((a) => a.id == selected).firstOrNull ??
        records.where((a) => a.isDefault).firstOrNull ??
        records.firstOrNull;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: V2.of(context).panel,
        border: Border.all(color: V2.of(context).line),
        borderRadius: V2.cardRadius,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: V2.of(context).ice,
            child: Icon(
              StitchSymbols.locationOn,
              size: 17,
              color: V2.of(context).action,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('آدرس تحویل', 'Delivery address'),
                  style: V2.text(
                    11,
                    color: V2.of(context).action,
                    weight: FontWeight.bold,
                  ),
                ),
                Text(
                  address == null
                      ? t(
                          'آدرس تحویل را انتخاب کنید',
                          'Select a delivery address',
                        )
                      : [
                          address.city,
                          address.streetAddress,
                        ].where((v) => v.isNotEmpty).join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V2.text(12, color: V2.of(context).ink),
                ),
              ],
            ),
          ),
          Flexible(
            child: TextButton(
              onPressed: () => user == null
                  ? context.push(
                      authenticationLocation(
                        'login',
                        '/addresses?intent=select',
                      ),
                    )
                  : showAddressSelector(context, ref),
              child: Text(
                t('تغییر آدرس', 'Change address'),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final _carePacks = FutureProvider.autoDispose<List<Medicine>>((ref) async {
  final api = ref.watch(apiClientProvider);
  final response = await api.get<Map<String, dynamic>>(
    '/medicines/',
    skipAuthorization: true,
    query: {
      'shopper_category': 'medical-devices',
      'prescription_required': false,
      'in_stock': true,
      'page_size': 6,
      'family_listing': true,
    },
  );
  return (response.data!['results'] as List)
      .cast<Map<String, dynamic>>()
      .map(Medicine.fromJson)
      .where((m) => !m.prescriptionRequired)
      .toList();
}, retry: (_, _) => null);

class _CareShelf extends ConsumerWidget {
  const _CareShelf();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(_carePacks).value ?? const <Medicine>[];
    final cart = ref.watch(cartProvider).value;
    final picks = rows
        .where((m) => !(cart?.items.any((i) => i.medicine.id == m.id) ?? false))
        .toList();
    if (picks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DariStrings.t('لوازم مراقبتی و طبی', 'Care supplies & devices'),
            style: V2.of(context).text(15, weight: FontWeight.bold),
          ),
          const SizedBox(height: 7),
          SizedBox(
            height:
                220 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: picks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => SizedBox(
                width: 113,
                child: V2ProductCard(medicine: picks[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
