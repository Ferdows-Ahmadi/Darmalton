import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/guest_session.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

enum CheckoutCartIssue { empty, stock, price }

bool checkoutPricingChanged(Cart displayed, Cart current) =>
    displayed.id != current.id ||
    displayed.pricingVersion != current.pricingVersion ||
    displayed.subtotal != current.subtotal ||
    displayed.branchId != current.branchId ||
    displayed.items.length != current.items.length ||
    displayed.items.any(
      (line) => !current.items.any(
        (next) =>
            next.id == line.id &&
            next.prescriptionId == line.prescriptionId &&
            next.medicine.id == line.medicine.id &&
            next.quantity == line.quantity &&
            next.unitPrice == line.unitPrice,
      ),
    );

CheckoutCartIssue? checkoutCartIssue(Cart cart) {
  if (draftCart(cart)) return CheckoutCartIssue.price;
  if (cart.items.isEmpty) return CheckoutCartIssue.empty;
  for (final line in cart.items) {
    if (line.quantity < 1 || line.quantity > line.availableQuantity) {
      return CheckoutCartIssue.stock;
    }
    if (line.unitPrice == null || line.lineTotal == null) {
      return CheckoutCartIssue.price;
    }
    if (line.pricing != null && !line.pricing!.isFresh) {
      return CheckoutCartIssue.price;
    }
  }
  return null;
}

bool checkoutPrescriptionsValid(
  Cart cart,
  List<Prescription> records,
  DateTime now,
) {
  final rx = cart.items.where((line) => line.requiresPrescription).toList();
  if (rx.isEmpty) return true;
  // Mirrors the existing single-authorization order contract, using exact IDs.
  final ids = rx.map((line) => line.prescriptionId).toSet();
  if (ids.contains(null) || ids.length != 1) return false;
  final record = records.where((p) => p.id == ids.single).firstOrNull;
  if (record == null ||
      record.status != 'APPROVED' ||
      !record.canAddToCart ||
      record.expiresAt == null ||
      !record.expiresAt!.isAfter(now)) {
    return false;
  }
  return rx.every(
    (line) => record.authorizedMedicines.any(
      (allowed) =>
          allowed.medicineId == line.medicine.id &&
          line.quantity <= allowed.maxQuantity,
    ),
  );
}

Future<bool> verifyCheckoutPrescriptions(ApiClient api, Cart cart) async {
  final rx = cart.items.where((line) => line.requiresPrescription).toList();
  if (rx.isEmpty) return true;
  final ids = rx.map((line) => line.prescriptionId).toSet();
  if (ids.contains(null) || ids.length != 1) return false;
  final response = await api.get<Map<String, dynamic>>(
    '/prescriptions/${ids.single}/',
  );
  return checkoutPrescriptionsValid(cart, [
    Prescription.fromJson(response.data!),
  ], DateTime.now());
}

final checkoutRxProvider = FutureProvider.autoDispose.family<bool, Cart>(
  (ref, cart) =>
      verifyCheckoutPrescriptions(ref.watch(apiClientProvider), cart),
);

class CheckoutQuote {
  const CheckoutQuote({
    required this.addressId,
    required this.version,
    required this.pricingVersion,
    required this.gross,
    required this.subtotal,
    required this.discount,
    required this.fee,
    required this.total,
    required this.productCount,
    required this.packCount,
    this.deliveries = const ['STANDARD'],
    this.payments = const ['CASH_ON_DELIVERY'],
    this.delivery = 'STANDARD',
    this.payment = 'CASH_ON_DELIVERY',
  });
  final String addressId,
      version,
      pricingVersion,
      gross,
      subtotal,
      discount,
      fee,
      total;
  final int productCount, packCount;
  final String delivery, payment;
  final List<String> deliveries, payments;
  factory CheckoutQuote.fromJson(Map<String, dynamic> json) => CheckoutQuote(
    addressId: json['address_id'] as String,
    delivery: json['delivery_method'] as String? ?? 'STANDARD',
    payment: json['payment_method'] as String? ?? 'CASH_ON_DELIVERY',
    deliveries:
        (json['delivery_options'] as List?)?.whereType<String>().toList() ??
        const ['STANDARD'],
    payments:
        (json['payment_options'] as List?)?.whereType<String>().toList() ??
        const ['CASH_ON_DELIVERY'],
    version: json['checkout_version'] as String,
    pricingVersion: json['pricing_version'] as String,
    gross: json['gross_subtotal'] as String,
    subtotal: json['subtotal'] as String,
    discount: json['discount_total'] as String,
    fee: json['delivery_fee'] as String,
    total: json['total'] as String,
    productCount: json['product_count'] as int,
    packCount: json['pack_count'] as int,
  );
}

final checkoutQuoteProvider = FutureProvider.autoDispose
    .family<
      CheckoutQuote,
      ({String address, String pricing, String delivery, String payment})
    >((ref, key) async {
      final response = await ref
          .watch(apiClientProvider)
          .post<Map<String, dynamic>>(
            '/orders/quote/',
            data: {
              'address_id': key.address,
              'channel': 'mobile',
              'delivery_method': key.delivery,
              'payment_method': key.payment,
            },
          );
      final quote = CheckoutQuote.fromJson(response.data!);
      if (quote.addressId != key.address ||
          quote.delivery != key.delivery ||
          quote.payment != key.payment ||
          !quote.deliveries.contains(quote.delivery) ||
          !quote.payments.contains(quote.payment) ||
          (key.pricing.isNotEmpty && quote.pricingVersion != key.pricing) ||
          quote.version.isEmpty ||
          quote.pricingVersion.isEmpty) {
        throw const FormatException('Invalid checkout quote');
      }
      return quote;
    });
