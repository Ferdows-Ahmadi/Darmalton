import '../../presentation/v2/care_layout.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../presentation/v2/workflow_header.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import '../cart/cart_components.dart' show CartColors, cartCount;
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
      number ?? title ?? c.t('سفارش‌های من', 'My orders'),
      backKey: const Key('tracking-back'),
      onBack: back,
      actions: [
        if (number != null) TrackingCopyButton(number: number!),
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
        if (number == null)
          IconButton(
            tooltip: c.notifications,
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_none_outlined),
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

({Color ink, Color surface, IconData icon}) trackingRole(String state) =>
    switch (state) {
      'DELIVERED' => (
        ink: V2.success,
        surface: const Color(0xFFE5F5EB),
        icon: Icons.check_rounded,
      ),
      'CANCELLED' || 'REJECTED' => (
        ink: CartColors.destructive,
        surface: CartColors.destructiveSurface,
        icon: Icons.cancel_outlined,
      ),
      'PENDING' => (
        ink: V2.body,
        surface: CartColors.information,
        icon: Icons.receipt_long_outlined,
      ),
      'CONFIRMED' => (
        ink: V2.action,
        surface: CartColors.information,
        icon: Icons.verified_outlined,
      ),
      'PREPARING' || 'READY_FOR_DELIVERY' => (
        ink: V2.action,
        surface: CartColors.information,
        icon: Icons.inventory_2_outlined,
      ),
      'OUT_FOR_DELIVERY' => (
        ink: V2.action,
        surface: CartColors.information,
        icon: Icons.local_shipping_outlined,
      ),
      _ => (ink: V2.body, surface: V2.surface, icon: Icons.info_outline),
    };

class TrackingStatusBanner extends StatelessWidget {
  const TrackingStatusBanner({required this.status, super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final role = trackingRole(status);
    final copy = TrackingCopy.of(context);
    return AnimatedSwitcher(
      duration: V2Motion.of(context, const Duration(milliseconds: 220)),
      child: Container(
        key: ValueKey('tracking-status-$status'),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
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
      decoration: careSurface(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              copy.t('مراحل سفارش', 'Order progress'),
              style: V2.text(13, color: V2.ink, weight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final perRow = constraints.maxWidth / steps.length < 46 * scale
                    ? 3
                    : steps.length;
                return Column(
                  children: [
                    for (var start = 0; start < steps.length; start += perRow)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (
                              var i = start;
                              i < start + perRow && i < steps.length;
                              i++
                            )
                              Expanded(
                                child: _StageMarker(
                                  step: steps[i],
                                  copy: copy,
                                  first: i == start,
                                  last:
                                      i == steps.length - 1 ||
                                      i == start + perRow - 1,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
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
    required this.first,
    required this.last,
  });
  final TrackingStep step;
  final TrackingCopy copy;
  final bool first, last;
  @override
  Widget build(BuildContext context) {
    final role = trackingRole(step.state);
    final active = step.completed || step.current;
    final label = copy.label(step.state);
    final timing = step.timestamp != null
        ? trackingDate(step.timestamp!, copy.language)
        : step.current
        ? copy.current
        : step.completed
        ? ''
        : copy.upcoming;
    final hint = timing.isEmpty ? label : '$label · $timing';
    return Tooltip(
      message: hint,
      child: Semantics(
        label: hint,
        excludeSemantics: true,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 2,
                    color: first
                        ? Colors.transparent
                        : active
                        ? V2.success
                        : V2.line,
                  ),
                ),
                AnimatedContainer(
                  duration: V2Motion.of(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: step.completed
                        ? V2.success
                        : step.current
                        ? (step.state == 'CANCELLED' || step.state == 'REJECTED'
                              ? CartColors.destructive
                              : V2.action)
                        : V2.surface,
                  ),
                  child: Icon(
                    step.completed ? Icons.check_rounded : role.icon,
                    size: 15,
                    color: active ? Colors.white : V2.muted,
                  ),
                ),
                Expanded(
                  child: Container(
                    height: 2,
                    color: last
                        ? Colors.transparent
                        : step.completed
                        ? V2.success
                        : V2.line,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: V2.text(
                  10,
                  color: active ? V2.ink : V2.body,
                  height: 1.18,
                  weight: active ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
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
                            color: V2.ink,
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
                                  color: V2.muted,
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
                    color: V2.action,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 16, color: V2.line),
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
            color: CartColors.information,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 20, color: V2.action),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  copy.info,
                  style: V2.text(11, color: V2.body, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('tracking-support'),
          onPressed: () => context.push('/settings/contact'),
          style: OutlinedButton.styleFrom(
            backgroundColor: V2.surface,
            minimumSize: const Size(0, 46),
            side: BorderSide(color: V2.brand.withValues(alpha: .6)),
          ),
          icon: const Icon(Icons.headset_mic_outlined, size: 21),
          label: Text(
            copy.support,
            style: V2.text(14, color: V2.action, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// The order snapshot is the only delivery authority. This illustration has no
/// geographic meaning and does not imply live tracking or an ETA.
class DeliveryStageArt extends StatelessWidget {
  const DeliveryStageArt({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: (MediaQuery.sizeOf(context).width * .39).clamp(118.0, 177.0),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffe1ecff), Color(0xfff3f6ff), Color(0xffd7e6ff)],
        ),
      ),
      child: Image.asset(
        'assets/redesign/fidelity-truck.webp',
        fit: BoxFit.contain,
        cacheWidth: 492,
      ),
    ),
  );
}
