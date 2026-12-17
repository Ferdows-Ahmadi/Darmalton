import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pack = <String, dynamic>{
    'id': 'exact-pack',
    'brand_name': 'Product',
    'pharmacy_in_stock': true,
    'available_quantity': 0,
    'dispensing_status': 'unverified',
  };

  test('pharmacy availability never grants online stock or review', () {
    final item = Medicine.fromJson(pack);
    expect(item.pharmacyInStock, isTrue);
    expect(item.inStock, isFalse);
    expect(item.canOrder, isFalse);
    expect(item.currentPrice, isNull);
    expect(item.availableQuantity, 0);
    expect(Medicine.fromJson(item.toJson()).pharmacyInStock, isTrue);
    expect(Medicine.fromJson(item.toCacheJson()).pharmacyInStock, isFalse);
  });

  test('never infer local availability from a sibling or malformed report', () {
    final item = Medicine.fromJson({
      ...pack,
      'pharmacy_in_stock': 'true',
      'family_variants': [pack],
    });
    expect(item.pharmacyInStock, isFalse);
    expect(item.familyVariants.single.pharmacyInStock, isTrue);
    expect(
      Medicine.fromJson(
        item.toCacheJson(),
      ).familyVariants.single.pharmacyInStock,
      isFalse,
    );
  });
}
