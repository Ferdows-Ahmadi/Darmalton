import '../../presentation/v2/care_layout.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../presentation/v2/workflow_header.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import '../cart/cart_components.dart' show cartCount;
import 'order_confirmation_components.dart';
import 'order_tracking_copy.dart';
import 'order_tracking_state.dart';

class TrackingHeader extends ConsumerWidget implements PreferredSizeWidget {
  const TrackingHeader({
    required this.back,
    this.number,
    this.title,
    this.onListRefresh,
    this.listRefreshLabel,
    this.refresh,
    super.key,
  });
  final VoidCallback back;
  final String? number, title, listRefreshLabel;
  final VoidCallback? onListRefresh;
  final VoidCallback? refresh;
  @override
  Size get preferredSize => const Size.fromHeight(54);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TrackingCopy.of(context);
    return WorkflowHeader(
      title ?? (number != null ? c.title : c.t('سفارش‌های من', 'My orders')),
      backKey: const Key('tracking-back'),
      onBack: back,
      actions: [
        if (number != null)
          IconButton(
            key: const Key('tracking-refresh'),
            tooltip: c.refresh,
            onPressed: refresh,
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
        if (title != null)
          IconButton(
            tooltip: listRefreshLabel ?? c.refresh,
            onPressed: onListRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
      ],
    );
  }
}

class TrackingCopyButton extends StatefulWidget {
  const TrackingCopyButton({required this.number, super.key});
  final String number;
  @override
  State<TrackingCopyButton> createState() => _TrackingCopyButtonState();
}

class _TrackingCopyButtonState extends State<TrackingCopyButton> {
  bool copied = false;
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TrackingCopy.of(context);
    return IconButton(
      key: const Key('tracking-copy'),
      tooltip: copied ? c.copied : c.copy,
      icon: Icon(copied ? Icons.check_rounded : Icons.copy_outlined, size: 19),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.number));
        if (!mounted) return;
        timer?.cancel();
        setState(() => copied = true);
        timer = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => copied = false);
        });
      },
    );
  }
}

({Color ink, Color surface, IconData icon}) trackingRole(
  String state, [
  CustomerPalette colors = const CustomerPalette.light(),
]) => switch (state) {
  'DELIVERED' => (
    ink: colors.success,
    surface: colors.successSurface,
    icon: Icons.check_rounded,
  ),
  'CANCELLED' || 'REJECTED' => (
    ink: colors.danger,
    surface: colors.ice,
    icon: Icons.cancel_outlined,
  ),
  'PENDING' => (
    ink: colors.body,
    surface: colors.tint,
    icon: Icons.receipt_long_outlined,
  ),
  'CONFIRMED' => (
    ink: colors.action,
    surface: colors.tint,
    icon: Icons.verified_outlined,
  ),
  'PREPARING' || 'READY_FOR_DELIVERY' => (
    ink: colors.action,
    surface: colors.tint,
    icon: Icons.inventory_2_outlined,
  ),
  'OUT_FOR_DELIVERY' => (
    ink: colors.action,
    surface: colors.tint,
    icon: StitchSymbols.localShipping,
  ),
  _ => (ink: colors.body, surface: colors.surface, icon: Icons.info_outline),
};

class TrackingStatusBanner extends StatelessWidget {
  const TrackingStatusBanner({required this.status, this.number, super.key});
  final String? number;
  final String status;
  @override
  Widget build(BuildContext context) {
    final role = trackingRole(status, V2.of(context));
    final copy = TrackingCopy.of(context);
    return AnimatedSwitcher(
      duration: V2Motion.of(context, const Duration(milliseconds: 220)),
      child: Container(
        key: ValueKey('tracking-status-$status'),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: V2.of(context).panel,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: role.surface,
              child: Icon(role.icon, color: role.ink),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (number != null)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            number!,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.start,
                            style: V2
                                .of(context)
                                .text(13, weight: FontWeight.w700),
                          ),
                        ),
                        TrackingCopyButton(number: number!),
                      ],
                    ),
                  Text(
                    copy.label(status),
                    style: V2.text(
                      17,
                      color: role.ink,
                      weight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    copy.description(status),
                    style: V2.text(12, color: role.ink, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TrackingTimeline extends StatelessWidget {
  const TrackingTimeline({required this.order, super.key});
  final Order order;
  @override
  Widget build(BuildContext context) {
    final copy = TrackingCopy.of(context);
    final steps = trackingSteps(order);
    return DecoratedBox(
      decoration: careSurface(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              copy.t('مراحل سفارش', 'Order progress'),
              style: V2.text(
                13,
                color: V2.of(context).ink,
                weight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            for (final step in steps)
              _StageMarker(step: step, copy: copy, last: step == steps.last),
          ],
        ),
      ),
    );
  }
}

class _StageMarker extends StatelessWidget {
  const _StageMarker({
    required this.step,
    required this.copy,
    required this.last,
  });
  final TrackingStep step;
  final TrackingCopy copy;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final active = step.completed || step.current;
    final timing = step.timestamp == null
        ? (step.current
              ? copy.current
              : step.completed
              ? ''
              : copy.upcoming)
        : trackingDate(step.timestamp!, copy.language);
    final label = copy.label(step.state);
    return Semantics(
      label: timing.isEmpty ? label : '$label · $timing',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: active ? V2.action : V2.of(context).ice,
                child: Icon(
                  step.completed
                      ? StitchSymbols.check
                      : trackingRole(step.state, V2.of(context)).icon,
                  color: active ? Colors.white : V2.of(context).muted,
                  size: 15,
                ),
              ),
              if (!last)
                Container(
                  height: 21,
                  width: 2,
                  color: step.completed ? V2.action : V2.of(context).line,
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: V2.text(
                    13,
                    weight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? V2.of(context).ink : V2.of(context).muted,
                  ),
                ),
                if (timing.isNotEmpty)
                  Text(timing, style: V2.text(11, color: V2.of(context).muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String trackingDate(DateTime time, String language) {
  final date = time.toLocal();
  final value =
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  return language == 'en'
      ? value
      : value.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
        );
}

class TrackingItems extends StatefulWidget {
  const TrackingItems({required this.order, super.key});
  final Order order;
  @override
  State<TrackingItems> createState() => _TrackingItemsState();
}

class _TrackingItemsState extends State<TrackingItems> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final copy = TrackingCopy.of(context);
    return ConfirmationPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('tracking-items'),
            onTap: () => setState(() => expanded = !expanded),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          copy.items(cartCount(order.items.length)),
                          style: V2.text(
                            14,
                            color: V2.of(context).ink,
                            weight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            for (final item in order.items.take(2))
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 5,
                                ),
                                child: OrderPackThumbnail(snapshot: item.pack),
                              ),
                            Expanded(
                              child: Text(
                                order.items
                                    .map(
                                      (i) =>
                                          '${i.displayName} ×${cartCount(i.quantity)}',
                                    )
                                    .join(', '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: V2.text(
                                  11,
                                  color: V2.of(context).muted,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    expanded ? Icons.expand_less : Icons.chevron_right,
                    textDirection: Directionality.of(context),
                    size: 22,
                    color: V2.of(context).action,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(height: 16, color: V2.of(context).line),
            for (final item in order.items)
              ConfirmationItem(item: item, currency: order.currencyCode),
            const SizedBox(height: 6),
            ConfirmationSummary(order: order),
            if (order.prescriptionId != null &&
                order.prescriptionStatusSnapshot.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConfirmationPrescription(
                status: order.prescriptionStatusSnapshot,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class TrackingFooter extends StatelessWidget {
  const TrackingFooter({super.key});
  @override
  Widget build(BuildContext context) {
    final copy = TrackingCopy.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: V2.of(context).tint,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 20, color: V2.of(context).action),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  copy.info,
                  style: V2.text(11, color: V2.of(context).body, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('tracking-support'),
          onPressed: () => context.push('/settings/help'),
          style: OutlinedButton.styleFrom(
            backgroundColor: V2.of(context).surface,
            minimumSize: const Size(0, 46),
            side: BorderSide(color: V2.of(context).brand.withValues(alpha: .6)),
          ),
          icon: const Icon(Icons.headset_mic_outlined, size: 21),
          label: Text(
            copy.support,
            style: V2.text(
              14,
              color: V2.of(context).action,
              weight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// No GPS, courier or delivery estimate is inferred from an order status.
class DeliveryStageArt extends StatelessWidget {
  const DeliveryStageArt({this.destination = '', super.key});
  final String destination;
  @override
  Widget build(BuildContext context) {
    final c = TrackingCopy.of(context);
    return ConfirmationPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.route_outlined,
                color: V2.of(context).action,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.t('مسیر ارسال', 'Delivery route'),
                  style: V2.of(context).text(14, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: V2.of(context).surface,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.local_pharmacy_outlined,
                      color: V2.of(context).action,
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Flexible(child: Text(c.t('دواخانه', 'Pharmacy'))),
                    const Expanded(child: Divider(indent: 10, endIndent: 10)),
                    Icon(
                      Icons.home_outlined,
                      color: V2.of(context).action,
                      size: 17,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        destination.isEmpty
                            ? c.t('آدرس تحویل', 'Delivery address')
                            : destination,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  c.t(
                    'موقعیت زندۀ پیک در دسترس نیست.',
                    'Live courier location is unavailable.',
                  ),
                  style: V2.text(11, color: V2.of(context).muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
