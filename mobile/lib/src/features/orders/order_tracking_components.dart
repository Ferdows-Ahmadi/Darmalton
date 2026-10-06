import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/top_bar.dart' show V2Wordmark;
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import '../cart/cart_components.dart' show CartColors, cartCount;
import 'order_confirmation_components.dart';
import 'order_tracking_copy.dart';
import 'order_tracking_state.dart';

class TrackingHeader extends ConsumerWidget implements PreferredSizeWidget {
  const TrackingHeader({required this.back, super.key});
  final VoidCallback back;
  @override
  Size get preferredSize => const Size.fromHeight(56);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = TrackingCopy.of(context);
    final unread =
        ref
            .watch(notificationsProvider)
            .value
            ?.where((n) => !n.isRead)
            .length ??
        0;
    return AppBar(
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
                key: const Key('tracking-back'),
                tooltip: copy.back,
                onPressed: back,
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
    );
  }
}

class TrackingNumber extends StatefulWidget {
  const TrackingNumber({required this.number, super.key});
  final String number;
  @override
  State<TrackingNumber> createState() => _TrackingNumberState();
}

class _TrackingNumberState extends State<TrackingNumber> {
  bool copied = false;
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = TrackingCopy.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 5, 4, 5),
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
                Text(copy.number, style: V2.text(11, color: V2.muted)),
                Text(
                  widget.number,
                  key: const Key('tracking-order-number'),
                  textDirection: TextDirection.ltr,
                  style: V2.text(13, color: V2.ink, weight: FontWeight.w700),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('tracking-copy'),
            tooltip: copied ? copy.copied : copy.copy,
            icon: Icon(
              copied ? Icons.check_rounded : Icons.copy_outlined,
              size: 18,
              color: copied ? V2.success : V2.muted,
            ),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.number));
              if (!mounted) return;
              timer?.cancel();
              setState(() => copied = true);
              timer = Timer(const Duration(seconds: 2), () {
                if (mounted) setState(() => copied = false);
              });
            },
          ),
        ],
      ),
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
          color: role.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: status == 'DELIVERED'
                    ? V2.success
                    : role.ink.withValues(alpha: .09),
              ),
              child: Icon(
                role.icon,
                size: 22,
                color: status == 'DELIVERED' ? Colors.white : role.ink,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    copy.label(status),
                    style: V2.text(
                      14,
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
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _TimelineRow(step: steps[i], last: i == steps.length - 1, copy: copy),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.step,
    required this.last,
    required this.copy,
  });
  final TrackingStep step;
  final bool last;
  final TrackingCopy copy;
  @override
  Widget build(BuildContext context) {
    final role = trackingRole(step.state);
    final current = step.current;
    final positive = step.completed && step.state == 'DELIVERED';
    final filled = step.completed;
    final ink = current
        ? role.ink
        : filled
        ? V2.ink
        : V2.muted;
    final dotColor = positive
        ? V2.success
        : filled
        ? V2.action
        : current
        ? role.surface
        : V2.surface;
    final glyph = filled ? Icons.check_rounded : role.icon;
    final subtitle = step.timestamp != null
        ? trackingDate(step.timestamp!, copy.language)
        : current
        ? copy.current
        : filled
        ? ''
        : copy.upcoming;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 38,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: V2Motion.of(
                    context,
                    const Duration(milliseconds: 220),
                  ),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor,
                    border: current
                        ? Border.all(color: role.ink.withValues(alpha: .2))
                        : null,
                  ),
                  child: Icon(
                    glyph,
                    size: filled ? 19 : 21,
                    color: filled
                        ? Colors.white
                        : current
                        ? role.ink
                        : V2.muted,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: filled ? V2.action.withValues(alpha: .6) : V2.line,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 2, bottom: last ? 6 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    copy.label(step.state),
                    style: V2.text(
                      13,
                      color: ink,
                      weight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        subtitle,
                        style: V2.text(11, color: V2.muted, height: 1.35),
                      ),
                    ),
                ],
              ),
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
                            color: V2.ink,
                            weight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            for (final item in order.items.take(2))
                              if (item.medicineId != null)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 5,
                                  ),
                                  child: TrackingThumbnail(
                                    id: item.medicineId!,
                                  ),
                                ),
                            Expanded(
                              child: Text(
                                order.items
                                    .map(
                                      (i) =>
                                          '${i.medicineName} ×${cartCount(i.quantity)}',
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

class TrackingThumbnail extends ConsumerWidget {
  const TrackingThumbnail({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medicine = ref.watch(medicineProvider(id)).value;
    final image = medicine?.id == id ? medicine?.imageUrl : null;
    return Container(
      width: 27,
      height: 30,
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: CartColors.imageSurface,
        borderRadius: BorderRadius.circular(4),
      ),
      child: image == null || image.isEmpty
          ? const SizedBox.shrink()
          : CachedNetworkImage(
              imageUrl: image,
              fit: BoxFit.contain,
              memCacheWidth: 90,
              memCacheHeight: 100,
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) => const SizedBox.shrink(),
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
