import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';

// Isolated synthetic inputs exercise the real quote validation contract.
// These fixtures are never connected to the running development catalogue.
final _at = DateTime.utc(2026, 10, 11, 12);

Medicine _sku({
  String? price = '80.00',
  int stock = 3,
  bool rx = false,
  String image = 'https://example.invalid/unit-test-only.png',
  List<Medicine> variants = const [],
}) => Medicine.fromJson({
  'id': 'unit-test-exact-sku',
  'sku': 'UNIT-TEST-ONLY',
  'brand_name': 'Unit test medicine with a long product name',
  'brand_name_dari': 'دوای آزمایشی برای بررسی نمایشی',
  'price': price,
  'available_quantity': stock,
  'prescription_required': rx,
  'image_url': image,
  'family_variants': variants.map((variant) => variant.toJson()).toList(),
});

VerifiedHomeOffer? _offer({
  Medicine? medicine,
  String skuId = 'unit-test-exact-sku',
  String promotion = 'unit-test-promotion',
  String quote = 'unit-test-quote',
  String original = '100.00',
  String selling = '80.00',
  String currency = 'AFN',
  int discount = 20,
  bool eligible = true,
  DateTime? starts,
  DateTime? ends,
}) => VerifiedHomeOffer.tryCreate(
  exactSku: medicine ?? _sku(),
  skuId: skuId,
  promotionId: promotion,
  priceQuoteId: quote,
  originalPrice: original,
  sellingPrice: selling,
  currencyCode: currency,
  discountPercent: discount,
  eligible: eligible,
  validFrom: starts ?? _at.subtract(const Duration(hours: 1)),
  validUntil: ends ?? _at.add(const Duration(hours: 1)),
  evaluatedAt: _at,
);

class _Favorites extends FavoritesController {
  @override
  Future<Set<String>> build() async => {};
}

Medicine _quotedSku({bool rx = true}) {
  final at = DateTime.now().toUtc();
  return Medicine.fromJson({
    ..._sku(rx: rx).toJson(),
    'pricing': {
      'sku_id': 'unit-test-exact-sku',
      'sku': 'UNIT-TEST-ONLY',
      'regular_price': '100.00',
      'selling_price': '80.00',
      'currency_code': 'AFN',
      'decimal_places': 2,
      'eligible': true,
      'promotion_id': 'test-promotion',
      'pricing_version': 'test-quote',
      'discount_percent': 20,
      'is_development_test': true,
      'starts_at': at.subtract(const Duration(hours: 1)).toIso8601String(),
      'ends_at': at.add(const Duration(days: 7)).toIso8601String(),
      'server_time': at.toIso8601String(),
      'quote_expires_at': at.add(const Duration(minutes: 5)).toIso8601String(),
    },
  });
}

void main() {
  test(
    'future offer requires exact live SKU and authoritative eligible prices',
    () {
      expect(_offer(), isNotNull);
      expect(_offer(original: '100', selling: '80'), isNotNull);
      final invalid = [
        _offer(skuId: 'another-sku'),
        _offer(promotion: ''),
        _offer(quote: ''),
        _offer(eligible: false),
        _offer(currency: 'USD'),
        _offer(medicine: _sku(price: null)),
        _offer(medicine: _sku(price: '81')),
        _offer(medicine: _sku(stock: 0)),
        _offer(medicine: _sku(image: '')),
        _offer(
          medicine: _sku(
            image: 'https://example.invalid/static/medicine-fallback.svg',
          ),
        ),
        _offer(
          medicine: _sku(
            variants: [
              _sku(),
              _sku(price: '90'),
            ],
          ),
        ),
        _offer(original: '80'),
        _offer(original: '70'),
        _offer(original: 'NaN'),
        _offer(original: '100.001'),
        _offer(selling: '-80'),
        _offer(selling: '0'),
        _offer(discount: 0),
        _offer(discount: 21),
        _offer(discount: 100),
        _offer(starts: _at.add(const Duration(seconds: 1))),
        _offer(ends: _at),
        _offer(ends: _at.subtract(const Duration(hours: 2))),
        _offer(starts: DateTime(2026, 10, 11, 11)),
      ];
      expect(invalid, everyElement(isNull));
    },
  );

  test(
    'percentage validation uses integer money and agreed display rounding',
    () {
      expect(
        _offer(
          medicine: _sku(price: '79.99'),
          selling: '79.99',
          discount: 20,
        ),
        isNotNull,
      );
      expect(
        _offer(
          medicine: _sku(price: '79.99'),
          selling: '79.99',
          discount: 21,
        ),
        isNull,
      );
    },
  );

  testWidgets('absent, offline or expired offers occupy no space', (
    tester,
  ) async {
    for (final state in [
      (offers: <VerifiedHomeOffer?>[], live: true, at: _at),
      (offers: <VerifiedHomeOffer?>[null], live: true, at: _at),
      (offers: <VerifiedHomeOffer?>[_offer()], live: false, at: _at),
      (
        offers: <VerifiedHomeOffer?>[_offer()],
        live: true,
        at: _at.add(const Duration(hours: 2)),
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: HomeOffersSection(
              key: const Key('future-home-offers'),
              offers: state.offers,
              live: state.live,
              now: state.at,
              onOpenSku: (_) => fail('An absent offer must have no action'),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byKey(const Key('future-home-offers'))),
        Size.zero,
      );
      expect(find.byType(MedicineImage), findsNothing);
      expect(find.byType(IconButton), findsNothing);
    }
  });

  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('live offers retain shared compact Rx route $language/$scale', (
        tester,
      ) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final medicine = _quotedSku();
        var discoveries = 0;
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: SingleChildScrollView(
                  child: HomeOffersSection(
                    offers: [VerifiedHomeOffer.fromMedicine(medicine)],
                    live: true,
                    // A device-clock offset must not override the live server quote.
                    now: DateTime.utc(2100),
                    onOpenSku: (_) {},
                    onSeeAll: () => discoveries++,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/medicines/:id',
              builder: (_, state) =>
                  Scaffold(body: Text('detail ${state.pathParameters['id']}')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [favoritesProvider.overrideWith(_Favorites.new)],
            child: MaterialApp.router(
              theme: buildV2Theme(),
              routerConfig: router,
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('fa')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        expect(find.byType(V2ProductRail), findsOneWidget);
        expect(
          find.text(language == 'en' ? 'Offers' : 'تخفیف‌ها'),
          findsOneWidget,
        );
        expect(
          find.text(language == 'en' ? 'Development test' : 'آزمایشی'),
          findsNothing,
        );
        expect(find.text(language == 'en' ? '20%' : '۲۰٪'), findsOneWidget);
        final oldPrice = tester.widget<Text>(
          find.byKey(const ValueKey('card-previous-price-unit-test-exact-sku')),
        );
        expect(oldPrice.style!.decoration, TextDecoration.lineThrough);
        expect(find.byIcon(Icons.receipt_long_outlined), findsNothing);
        expect(
          find.byKey(const ValueKey('home-rx-badge-unit-test-exact-sku')),
          findsOneWidget,
        );
        expect(find.text(language == 'en' ? 'Rx' : 'نسخه‌ای'), findsOneWidget);
        final action = find.byKey(
          const ValueKey('product-card-open-unit-test-exact-sku'),
        );
        expect(
          find.byKey(const ValueKey('home-add-unit-test-exact-sku')),
          findsNothing,
        );
        expect(find.byIcon(Icons.description_outlined), findsNothing);
        expect(find.byIcon(Icons.add_shopping_cart_outlined), findsNothing);
        expect(
          find.byKey(const ValueKey('product-card-open-unit-test-exact-sku')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('home-see-all-offers')), findsNothing);
        await tester.tap(find.text(DariStrings.seeAll));
        expect(discoveries, 1);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text('detail unit-test-exact-sku'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
