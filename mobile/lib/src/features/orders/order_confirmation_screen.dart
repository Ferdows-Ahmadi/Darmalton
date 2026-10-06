import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/top_bar.dart' show V2Wordmark;
import '../cart/cart_components.dart' show CartColors, cartCount;
import 'order_confirmation_copy.dart';
import 'order_confirmation_components.dart';

// The success route is ephemeral. A URL without its successful response receipt
// goes to the existing owner-scoped order detail rather than replaying success.
Order? createdOrderForConfirmation(Object? receipt, String id) =>
    receipt is Order && receipt.id == id ? receipt : null;

class OrderConfirmationScreen extends ConsumerStatefulWidget {
  const OrderConfirmationScreen({required this.order, super.key});
  final Order order;
  @override
  ConsumerState<OrderConfirmationScreen> createState() =>
      _OrderConfirmationScreenState();
}

class _OrderConfirmationScreenState
    extends ConsumerState<OrderConfirmationScreen> {
  bool copied = false;
  Timer? copyTimer;
  @override
  void dispose() {
    copyTimer?.cancel();
    super.dispose();
  }

  void _back() => context.go('/orders');
  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.order.orderNumber));
    if (!mounted) return;
    copyTimer?.cancel();
    setState(() => copied = true);
    copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    final order = widget.order;
    final unread =
        ref
            .watch(notificationsProvider)
            .value
            ?.where((n) => !n.isRead)
            .length ??
        0;
    final border = const BorderSide(color: V2.line);
    Widget section(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      sliver: SliverToBoxAdapter(child: child),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 0,
          toolbarHeight: 56,
          title: SizedBox(
            height: 56,
            child: Stack(
              children: [
                const Center(child: V2Wordmark()),
                Positioned(
                  left: 8,
                  top: 4,
                  child: IconButton(
                    key: const Key('confirmation-back'),
                    tooltip: copy.back,
                    onPressed: _back,
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      textDirection: TextDirection.ltr,
                      size: 23,
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 4,
                  child: IconButton(
                    tooltip: copy.notifications,
                    onPressed: () => context.push('/notifications'),
                    icon: Badge(
                      isLabelVisible: unread > 0,
                      label: Text('$unread'),
                      child: const Icon(
                        Icons.notifications_none_outlined,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                sliver: const SliverToBoxAdapter(child: ConfirmationSuccess()),
              ),
              section(
                Container(
                  padding: const EdgeInsetsDirectional.only(
                    start: 10,
                    end: 4,
                    top: 5,
                    bottom: 5,
                  ),
                  decoration: BoxDecoration(
                    color: V2.surface,
                    border: Border.all(color: V2.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              copy.number,
                              style: V2.text(10, color: V2.muted),
                            ),
                            Text(
                              order.orderNumber,
                              key: const Key('confirmation-order-number'),
                              textDirection: TextDirection.ltr,
                              style: V2.text(
                                13,
                                color: V2.ink,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('confirmation-copy'),
                        tooltip: copied ? copy.copied : copy.copy,
                        onPressed: _copy,
                        icon: Icon(
                          copied ? Icons.check_rounded : Icons.copy_outlined,
                          size: 18,
                          color: copied ? V2.success : V2.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              section(ConfirmationAddress(snapshot: order.deliveryAddress)),
              section(ConfirmationPayment(order: order)),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                    decoration: BoxDecoration(
                      border: Border(top: border, left: border, right: border),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                    ),
                    child: Text(
                      copy.items(cartCount(order.items.length)),
                      style: V2.text(
                        14,
                        color: V2.ink,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.builder(
                  itemCount: order.items.length,
                  itemBuilder: (context, index) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      border: Border(left: border, right: border),
                    ),
                    child: Column(
                      children: [
                        if (index > 0) const Divider(height: 1, color: V2.line),
                        ConfirmationItem(
                          item: order.items[index],
                          currency: order.currencyCode,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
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
              if (order.prescriptionId != null &&
                  order.prescriptionStatusSnapshot.isNotEmpty)
                section(
                  ConfirmationPrescription(
                    status: order.prescriptionStatusSnapshot,
                  ),
                ),
              section(ConfirmationSummary(order: order)),
              section(
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: CartColors.information,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 19,
                        color: V2.action,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          copy.info,
                          style: V2.text(11, color: V2.body),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              section(
                FilledButton.icon(
                  key: const Key('confirmation-track'),
                  onPressed: () => context.go('/orders/${order.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: V2.action,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.local_shipping_outlined, size: 21),
                  label: Text(
                    copy.track,
                    style: V2.text(
                      14,
                      color: Colors.white,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                sliver: SliverToBoxAdapter(
                  child: OutlinedButton.icon(
                    key: const Key('confirmation-shop'),
                    onPressed: () => context.go('/catalogue'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: V2.surface,
                      foregroundColor: V2.action,
                      minimumSize: const Size(0, 46),
                      side: BorderSide(color: V2.brand.withValues(alpha: .55)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.shopping_bag_outlined, size: 21),
                    label: Text(
                      copy.shop,
                      style: V2.text(
                        14,
                        color: V2.action,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
