import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/money.dart';
import '../cart/cart_components.dart' show CartColors;
import 'order_confirmation_components.dart' show ConfirmationPanel;
import 'order_tracking_components.dart';
import 'order_tracking_copy.dart';
import 'order_tracking_state.dart';
import 'order_history_copy.dart';

List<Order> historyFilter(List<Order> orders, HistoryFilter filter) => orders
    .where(
      (order) => switch (filter) {
        HistoryFilter.all => true,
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
    final role = trackingRole(order.status);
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
                        color: V2.ink,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      trackingDate(order.placedAt, copy.language),
                      style: V2.text(10.5, color: V2.muted),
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
          Row(
            children: [
              for (final item in order.items.take(2)) ...[
                if (item.medicineId != null)
                  TrackingThumbnail(id: item.medicineId!)
                else
                  const SizedBox(width: 27, height: 30),
                const SizedBox(width: 4),
              ],
              if (order.items.length > 2) ...[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: CartColors.information,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '+${copy.count(order.items.length - 2)}',
                    style: V2.text(10, color: V2.muted),
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  copy.items(order.items.length),
                  style: V2.text(11, color: V2.muted),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    total,
                    key: ValueKey('history-total-${order.id}'),
                    style: V2.text(14, color: V2.ink, weight: FontWeight.w700),
                    textAlign: TextAlign.end,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          SizedBox(
            width: double.infinity,
            child: active
                ? FilledButton.icon(
                    key: ValueKey('history-open-${order.id}'),
                    style: buttonStyle,
                    onPressed: open,
                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: Text(
                      copy.track,
                      style: V2.text(
                        12,
                        color: Colors.white,
                        weight: FontWeight.w700,
                      ),
                    ),
                  )
                : OutlinedButton.icon(
                    key: ValueKey('history-open-${order.id}'),
                    style: buttonStyle,
                    onPressed: open,
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: Text(
                      copy.details,
                      style: V2.text(
                        12,
                        color: V2.action,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
