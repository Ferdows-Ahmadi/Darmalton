import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

enum CheckoutCartIssue { empty, stock, price }

CheckoutCartIssue? checkoutCartIssue(Cart cart) {
  if (cart.items.isEmpty) return CheckoutCartIssue.empty;
  for (final line in cart.items) {
    if (line.quantity < 1 || line.quantity > line.availableQuantity) {
      return CheckoutCartIssue.stock;
    }
    if (line.unitPrice == null || line.lineTotal == null) {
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
  final rx = cart.items
      .where((line) => line.medicine.prescriptionRequired)
      .toList();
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
  final rx = cart.items
      .where((line) => line.medicine.prescriptionRequired)
      .toList();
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
