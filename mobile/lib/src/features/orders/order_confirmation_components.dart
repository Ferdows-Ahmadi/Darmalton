import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/design_system.dart' show DarmaltonColors;
import '../../presentation/v2/money.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';
import '../addresses/address_components.dart' show addressIcon;
import '../addresses/address_copy.dart';
import '../cart/cart_components.dart' show CartColors, cartMetadata, cartCount;
import 'order_confirmation_copy.dart';

class ConfirmationPanel extends StatelessWidget {
  const ConfirmationPanel({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: V2.line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class ConfirmationSuccess extends StatelessWidget {
  const ConfirmationSuccess({super.key});
  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: V2Motion.of(context, const Duration(milliseconds: 220)),
          curve: Curves.easeOut,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.scale(scale: .96 + .04 * value, child: child),
          ),
          child: Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(
                0xFFE5F5EB,
              ), // Approved prescription success surface.
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded, color: V2.success, size: 30),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          copy.title,
          style: V2.text(20, weight: FontWeight.w700, color: V2.ink),
          textAlign: TextAlign.center,
        ),
        Text(
          copy.thanks,
          style: V2.text(12, color: V2.muted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class ConfirmationAddress extends StatelessWidget {
  const ConfirmationAddress({required this.snapshot, super.key});
  final Map<String, String> snapshot;
  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    final aliases = AddressCopy.of(context);
    final locality = <String>{
      snapshot['city'] ?? '',
      snapshot['province'] ?? '',
    }.where((s) => s.isNotEmpty).join(', ');
    final country = aliases.country(snapshot['country_code'] ?? '');
    return ConfirmationPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _IconTile(icon: addressIcon(snapshot['label'] ?? '')),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  copy.address,
                  style: V2.text(13, color: V2.ink, weight: FontWeight.w700),
                ),
                if ((snapshot['label'] ?? '').isNotEmpty)
                  Text(
                    aliases.label(snapshot['label']!),
                    style: V2.text(12, color: V2.ink, weight: FontWeight.w600),
                  ),
                if ((snapshot['street_address'] ?? '').isNotEmpty)
                  Text(
                    snapshot['street_address']!,
                    style: V2.text(11, color: V2.muted),
                  ),
                if (locality.isNotEmpty || country.isNotEmpty)
                  Text(
                    [locality, country].where((s) => s.isNotEmpty).join(', '),
                    style: V2.text(11, color: V2.muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ConfirmationPayment extends StatelessWidget {
  const ConfirmationPayment({required this.order, super.key});
  final Order order;
  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    final label = switch (order.paymentStatus) {
      'UNPAID' => copy.due,
      'PAID' => copy.paid,
      'PENDING' => copy.pending,
      'FAILED' => copy.failed,
      'REFUNDED' => copy.refunded,
      _ => order.paymentStatus,
    };
    final color = switch (order.paymentStatus) {
      'PAID' => V2.success,
      'FAILED' => CartColors.destructive,
      _ => V2.muted,
    };
    return ConfirmationPanel(
      child: Row(
        children: [
          const _IconTile(icon: Icons.payments_outlined),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  copy.payment,
                  style: V2.text(13, color: V2.ink, weight: FontWeight.w700),
                ),
                Text(
                  order.paymentMethod == 'CASH_ON_DELIVERY'
                      ? copy.cod
                      : copy.unavailablePayment,
                  style: V2.text(12, color: V2.ink, weight: FontWeight.w600),
                ),
                Text(label, style: V2.text(11, color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: const BoxDecoration(
      color: DarmaltonColors.mint,
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: 21, color: V2.action),
  );
}

// Only images are optionally enriched from this exact retained medicine ID.
// All displayed names, strengths, forms, quantities and amounts are snapshots.
class ConfirmationItem extends ConsumerWidget {
  const ConfirmationItem({
    required this.item,
    required this.currency,
    super.key,
  });
  final OrderItem item;
  final String currency;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = item.medicineId == null
        ? null
        : ref.watch(medicineProvider(item.medicineId!)).value;
    final image = media?.id == item.medicineId ? media?.imageUrl : null;
    final metadata = [
      item.strength,
      item.dosageForm,
    ].where((s) => s.isNotEmpty).map(cartMetadata).join(' · ');
    final copy = ConfirmationCopy.of(context);
    return Padding(
      key: ValueKey('confirmation-item-${item.id}'),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          if (item.medicineId != null) ...[
            Container(
              width: 38,
              height: 42,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: CartColors.imageSurface,
                borderRadius: BorderRadius.circular(7),
              ),
              child: image == null || image.isEmpty
                  ? const SizedBox.shrink()
                  : CachedNetworkImage(
                      imageUrl: image,
                      fit: BoxFit.contain,
                      memCacheWidth: 140,
                      memCacheHeight: 150,
                      placeholder: (_, _) => const SizedBox.shrink(),
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.medicineName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V2.text(12, color: V2.ink, height: 1.3),
                ),
                if (metadata.isNotEmpty)
                  Text(
                    metadata,
                    style: V2.text(10, color: V2.muted, height: 1.4),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${cartCount(item.quantity)} ×',
                  textDirection: TextDirection.ltr,
                  style: V2.text(11, color: V2.muted),
                ),
                Text(
                  confirmationAmount(item.lineTotal, currency, copy.language),
                  style: V2.text(12, color: V2.ink, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String confirmationAmount(String amount, String currency, String language) =>
    currency == 'AFN' ? formatV2Afn(amount, language) : '$amount $currency';

class ConfirmationSummary extends StatelessWidget {
  const ConfirmationSummary({required this.order, super.key});
  final Order order;
  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    Widget row(String label, String amount, {bool strong = false}) => Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: V2.text(
              strong ? 14 : 12,
              color: strong ? V2.ink : V2.muted,
              weight: strong ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          confirmationAmount(amount, order.currencyCode, copy.language),
          style: V2.text(
            strong ? 16 : 12,
            color: V2.ink,
            weight: strong ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    );
    return ConfirmationPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            copy.summary,
            style: V2.text(14, color: V2.ink, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          row(copy.subtotal(cartCount(order.items.length)), order.subtotal),
          const SizedBox(height: 3),
          row(copy.fee, order.deliveryFee),
          const Divider(height: 12, color: V2.line),
          row(copy.total, order.grandTotal, strong: true),
        ],
      ),
    );
  }
}

class ConfirmationPrescription extends StatelessWidget {
  const ConfirmationPrescription({required this.status, super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    final (ink, surface) = switch (status) {
      'APPROVED' => (V2.success, const Color(0xFFE5F5EB)),
      'CLARIFICATION_REQUESTED' ||
      'EXPIRED' => (CartColors.prescription, CartColors.prescriptionSurface),
      'REJECTED' ||
      'CANCELLED' => (CartColors.destructive, CartColors.destructiveSurface),
      _ => (V2.body, CartColors.information),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.description_outlined, color: ink, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  copy.rx(status),
                  style: V2.text(12, color: ink, weight: FontWeight.w600),
                ),
                Text(copy.atPlacement, style: V2.text(10, color: ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
