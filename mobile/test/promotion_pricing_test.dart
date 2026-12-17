import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/pricing_session.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_readiness.dart';
import 'v2_checkout_test.dart' as support;

Map<String, dynamic> priceData({
  String skuId = 'sku',
  String regular = '60.00',
  String selling = '54.00',
  int percent = 10,
  bool expired = false,
}) {
  final now = DateTime.now().toUtc();
  return {
    'sku_id': skuId,
    'sku': 'MED-0058',
    'branch_id': 'branch',
    'channel': 'mobile',
    'regular_price': regular,
    'selling_price': selling,
    'currency_code': 'AFN',
    'decimal_places': 2,
    'promotion_id': 'promo',
    'pricing_version': 'version',
    'discount_percent': percent,
    'eligible': true,
    'is_development_test': true,
    'starts_at': now.subtract(const Duration(days: 1)).toIso8601String(),
    'ends_at': now.add(const Duration(days: 7)).toIso8601String(),
    'server_time': now.toIso8601String(),
    'quote_expires_at': now
        .add(Duration(seconds: expired ? -1 : 60))
        .toIso8601String(),
  };
}

Medicine quoted(Map<String, dynamic> pricing) => Medicine.fromJson({
  'id': 'sku',
  'sku': 'MED-0058',
  'brand_name': 'The complete authoritative name',
  'price': pricing['selling_price'],
  'pricing': pricing,
  'available_quantity': 5,
});

Cart review(
  String version,
  String price, {
  int quantity = 2,
  String branch = 'branch',
}) => Cart(
  id: 'cart',
  branchId: branch,
  pricingVersion: version,
  subtotal: minorUnitsToMoney(moneyToMinorUnits(price) * quantity),
  items: [
    CartItem(
      id: 'line',
      medicine: support.medicine(),
      quantity: quantity,
      availableQuantity: 10,
      unitPrice: price,
      lineTotal: minorUnitsToMoney(moneyToMinorUnits(price) * quantity),
    ),
  ],
);

class _RepricingApi extends support.CheckoutApi {
  final versions = <String>[];
  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    final result = await super.post<T>(path, data: data);
    if (path == '/orders/quote/') {
      versions.add(quotePricing);
      final quote = result.data! as Map<String, dynamic>;
      if (quotePricing == 'old') {
        quote['checkout_version'] = 'before-discount';
      } else {
        quote['subtotal'] = '108.00';
        quote['total'] = '108.00';
        quote['discount_total'] = '12.00';
      }
    } else if (path == '/orders/') {
      (result.data! as Map<String, dynamic>)['grand_total'] = '108.00';
    }
    return result;
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'genuine 10/15/20 rounded-price offers pass, inconsistent percentages do not',
    () {
      for (final row in [
        ('60.00', '54.00', 10),
        ('80.00', '68.00', 15),
        ('140.00', '112.00', 20),
      ]) {
        final m = quoted(
          priceData(regular: row.$1, selling: row.$2, percent: row.$3),
        );
        expect(m.pricing!.isCurrentOffer, isTrue);
        expect(m.currentPrice, row.$2);
      }
      final inconsistent = quoted(priceData(percent: 20));
      expect(inconsistent.pricing!.isCurrentOffer, isFalse);
      expect(inconsistent.currentPrice, isNull);
    },
  );
  test(
    'wrong SKU, currency, amount and expired quotes cannot advertise a sale',
    () {
      for (final q in [
        priceData(skuId: 'other'),
        {...priceData(), 'currency_code': 'USD'},
        {...priceData(), 'selling_price': '1.00'},
        priceData(expired: true),
      ]) {
        expect(quoted(q).currentPrice, isNull);
      }
    },
  );
  test(
    'descriptive cache keeps full medicine identity and strips all verified pricing',
    () {
      final m = quoted(priceData());
      final cached = Medicine.fromJson(m.toCacheJson());
      expect(cached.brandName, m.brandName);
      expect(cached.id, m.id);
      expect(cached.pricing, isNull);
      expect(cached.price, isNull);
      expect(cached.inStock, isFalse);
    },
  );
  test('order review compares price, quantity, scope and quote version', () {
    final old = review('a', '60.00');
    expect(checkoutPricingChanged(old, review('a', '60.00')), isFalse);
    for (final next in [
      review('b', '60.00'),
      review('a', '54.00'),
      review('a', '60.00', quantity: 3),
      review('a', '60.00', branch: 'other'),
    ]) {
      expect(checkoutPricingChanged(old, next), isTrue);
    }
  });
  testWidgets('a quote for another cart version never enables checkout', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final router = support.router();
    addTearDown(router.dispose);
    final api = _RepricingApi()..quotePricing = 'fresh';
    final cart = support.ReviewCart(review('old', '60.00'));
    await support.open(tester, router, support.harness(router, cart, api));
    // Riverpod can retry a failed quote read. No attempt may enable placement.
    expect(api.versions, isNotEmpty);
    expect(api.versions, everyElement('fresh'));
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('checkout-place')),
    );
    expect(button.onPressed, isNull);
    expect(api.posts, isEmpty);
  });
  testWidgets(
    'repricing requires a second explicit confirmation before sending the accepted quote',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final router = support.router();
      addTearDown(router.dispose);
      final api = _RepricingApi()..quotePricing = 'old';
      final cart = support.ReviewCart(review('old', '60.00'))
        ..afterRefresh = review('fresh', '54.00');
      await support.open(tester, router, support.harness(router, cart, api));
      // The first review must match the old cart. Reprice during confirmation,
      // exactly when the app reads the authoritative cart again.
      expect(api.versions, ['old']);
      api.quotePricing = 'fresh';
      await support.confirm(tester);
      expect(api.posts, isEmpty);
      expect(api.versions.last, 'fresh');
      await tester.ensureVisible(find.byKey(const Key('checkout-error')));
      expect(
        find.text(
          'Prices changed. Review the updated total and confirm again.',
        ),
        findsOneWidget,
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('checkout-place'))),
        alignment: 1,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('checkout-place')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('checkout-confirm')));
      await tester.pumpAndSettle();
      expect(api.posts.single.$2, {
        'address_id': 'a',
        'pricing_version': 'fresh',
        'channel': 'mobile',
        'checkout_version': 'quote-a',
        'replay': true,
        'payment_method': 'CASH_ON_DELIVERY',
        'delivery_method': 'STANDARD',
      });
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
    },
  );
  testWidgets(
    'server-expiry timer and resume trigger refetch without periodic polling',
    (tester) async {
      var refreshes = 0;
      final service = PricingRefresh(() => refreshes++);
      addTearDown(service.dispose);
      final now = DateTime.now().toUtc();
      service.observe({
        'server_time': now.toIso8601String(),
        'quote_expires_at': now
            .add(const Duration(seconds: 2))
            .toIso8601String(),
      });
      await tester.pump(const Duration(milliseconds: 2101));
      expect(refreshes, 1);
      service.didChangeAppLifecycleState(AppLifecycleState.paused);
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(refreshes, 2);
    },
  );
  testWidgets('near-expiry responses cannot form an immediate refresh loop', (
    tester,
  ) async {
    var refreshes = 0;
    final now = DateTime.now().toUtc();
    final q = {
      'server_time': now.toIso8601String(),
      'quote_expires_at': now.add(const Duration(seconds: 1)).toIso8601String(),
    };
    late PricingRefresh service;
    service = PricingRefresh(() {
      refreshes++;
      service.observe(q);
    });
    addTearDown(service.dispose);
    service.observe(q);
    await tester.pump(const Duration(milliseconds: 500));
    expect(refreshes, 0);
    await tester.pump(const Duration(milliseconds: 1101));
    expect(refreshes, 1);
    await tester.pump(const Duration(milliseconds: 500));
    expect(refreshes, 1);
    service.dispose();
  });
}
