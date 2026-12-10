import '../../presentation/v2/tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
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
        backgroundColor: V2.surface,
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
              sliver: SliverToBoxAdapter(child: CartFooter(busy: busy)),
            ),
          ],
        );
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
      onRemove: () => onRemove(item),
      onDecrease: item.quantity <= 1
          ? null
          : () => onQuantity(item, item.quantity - 1),
      onIncrease:
          item.quantity >= item.availableQuantity ||
              (item.authorization != null &&
                  (!item.authorization!.approved ||
                      item.authorization!.remaining <= 0))
          ? null
          : () => onQuantity(item, item.quantity + 1),
    );
  }
}
