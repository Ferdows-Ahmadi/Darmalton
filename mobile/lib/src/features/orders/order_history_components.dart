import 'package:go_router/go_router.dart';
import 'order_reorder_button.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../core/models.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/money.dart';
import 'order_confirmation_components.dart'
    show ConfirmationPanel, OrderPackThumbnail;
import 'order_tracking_components.dart' show trackingDate, trackingRole;
import 'order_tracking_copy.dart';
import 'order_tracking_state.dart';
import 'order_history_copy.dart';

List<Order> historyFilter(List<Order> orders, HistoryFilter filter) => orders
    .where(
      (order) => switch (filter) {
        HistoryFilter.all => true,
        HistoryFilter.review => order.status == 'PENDING',
        HistoryFilter.preparing => [
          'CONFIRMED',
          'PREPARING',
          'READY_FOR_DELIVERY',
        ].contains(order.status),
        HistoryFilter.shipping => order.status == 'OUT_FOR_DELIVERY',
        HistoryFilter.active => trackingActive(order.status),
        HistoryFilter.completed => order.status == 'DELIVERED',
        HistoryFilter.cancelled => {
          'CANCELLED',
          'REJECTED',
        }.contains(order.status),
      },
    )
    .toList();

class HistoryCard extends StatelessWidget {
  const HistoryCard({required this.order, required this.open, super.key});
  final Order order;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final copy = HistoryCopy.of(context);
    final role = trackingRole(order.status, V2.of(context));
    final active = trackingActive(order.status);
    final total = order.currencyCode == 'AFN'
        ? formatV2Afn(order.grandTotal, copy.language)
        : '${order.grandTotal} ${order.currencyCode}';
    final buttonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
    return ConfirmationPanel(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.orderNumber,
                      textDirection: TextDirection.ltr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: V2.text(
                        13,
                        color: V2.of(context).ink,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      trackingDate(order.placedAt, copy.language),
                      style: V2.text(10.5, color: V2.of(context).muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: AnimatedSwitcher(
                  duration: V2Motion.of(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  child: Container(
                    key: ValueKey(order.status),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: role.surface,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(role.icon, size: 16, color: role.ink),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            TrackingCopy.of(context).label(order.status),
                            maxLines: 2,
                            style: V2.text(
                              10.5,
                              color: role.ink,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          if (active)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  for (final step in trackingStages)
                    Expanded(
                      child: Container(
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color:
                              trackingStages.indexOf(step) <=
                                  trackingStages.indexOf(order.status)
                              ? V2.action
                              : V2.of(context).ice,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              for (final item in order.items.take(2)) ...[
                OrderPackThumbnail(snapshot: item.pack),
                const SizedBox(width: 4),
              ],
              if (order.items.length > 2) ...[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: V2.of(context).tint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '+${copy.count(order.items.length - 2)}',
                    style: V2.text(10, color: V2.of(context).muted),
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  copy.productsAndPacks(order.items.length, order.packCount),
                  style: V2.text(11, color: V2.of(context).muted),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    total,
                    key: ValueKey('history-total-${order.id}'),
                    style: V2.text(
                      14,
                      color: V2.of(context).ink,
                      weight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.end,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          if (order.items.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                order.items.take(2).map((i) => i.displayName).join('، '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: V2.text(
                  12,
                  color: V2.of(context).ink,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          if ((order.deliveryAddress['city'] ?? '').isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                [order.deliveryAddress['label'], order.deliveryAddress['city']]
                    .whereType<String>()
                    .where((v) => v.trim().isNotEmpty)
                    .join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V2.text(11, color: V2.of(context).muted),
              ),
            ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.end,
            children: [
              if (active)
                OutlinedButton.icon(
                  style: buttonStyle,
                  onPressed: () => context.push('/settings/help'),
                  icon: const Icon(Icons.support_agent, size: 16),
                  label: Text(copy.t('پشتیبانی', 'Support', 'مرسته')),
                ),
              if (!active) OrderReorderButton(order: order),
              if (!active)
                OutlinedButton.icon(
                  style: buttonStyle,
                  onPressed: () => context.push('/orders/${order.id}/receipt'),
                  icon: const Icon(Icons.receipt_outlined, size: 16),
                  label: Text(copy.t('رسید', 'Receipt', 'رسید')),
                ),
              FilledButton.icon(
                key: ValueKey('history-open-${order.id}'),
                style: buttonStyle,
                onPressed: open,
                icon: Icon(
                  active
                      ? StitchSymbols.localShipping
                      : StitchSymbols.arrowForward,
                  size: 16,
                ),
                label: Text(active ? copy.track : copy.details),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
