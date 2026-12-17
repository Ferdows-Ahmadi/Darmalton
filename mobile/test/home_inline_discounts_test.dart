import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'home_rail_data_test.dart' as fixture;
import 'v2_home_screen_test.dart' as harness;

Medicine exact(String id, {bool discounted = false, bool expired = false}) =>
    Medicine.fromJson({
      ...fixture.offered(id, expired: expired),
      'brand_name': 'Medicine $id',
      'brand_name_dari': 'دوای $id',
      'family_code': 'explicit-family',
      'category': {'id': 'category-id', 'slug': 'antibiotic'},
      'strength': id == 'five' ? '5mg' : '10mg',
      'pack_size': '20 tablets',
      if (!discounted) 'pricing': null,
      if (!discounted) 'price': '40.00',
    });

Medicine family(List<Medicine> children) => Medicine.fromJson({
  ...children.first.toJson(),
  'family_variants': [for (final child in children) child.toJson()],
});

void main() {
  test(
    'ordinary family slot keeps its representative when only a sibling is discounted',
    () {
      final discounted = exact('five', discounted: true);
      final other = exact('ten');
      final parent = family([other, discounted]);
      final result = homeInlineDiscountProducts([parent], [discounted]);
      expect(result.single, same(parent));
      expect(result.single.id, other.id);
      expect(result.single.currentPrice, '40.00');
      expect(result.single.strength, '10mg');
      expect(parent.variants.length, 2);
    },
  );

  test(
    'multiple eligible siblings still have one representative and one quote',
    () {
      final first = exact('five', discounted: true);
      final second = exact('ten', discounted: true);
      final result = homeInlineDiscountProducts(
        [
          family([first, second]),
          first,
        ],
        [first, second, first],
      );
      expect(result.map((m) => m.id), ['five']);
      expect(result.map((m) => m.pricing!.skuId), ['five']);
      expect(result.every((m) => m.variants.length == 1), isTrue);
    },
  );

  test(
    'same name or family code alone never supplies an unlisted child price',
    () {
      final offered = exact('not-an-explicit-child', discounted: true);
      final parent = family([exact('five'), exact('ten')]);
      final result = homeInlineDiscountProducts([parent], [offered]);
      expect(result.single, same(parent));
      expect(result.single.variants.length, 2);
    },
  );

  test('expired quotes cannot become an ordinary exact promotion card', () {
    final stale = exact('five', discounted: true, expired: true);
    final parent = family([stale, exact('ten')]);
    expect(homeInlineDiscountProducts([parent], [stale]).single, same(parent));
  });

  test(
    'normal shelf stays bounded to two rows of genuine products with inline offers',
    () {
      final discounted = exact('five', discounted: true);
      final selected = HomeRailSelection(
        products: [
          family([discounted, exact('ten')]),
          for (var i = 0; i < 25; i++) fixture.product('real-$i'),
        ],
        collections: const [],
        inlineDiscounts: [discounted],
      );
      expect(selected.featured.length, homeRailProductLimit);
      expect(selected.featured.first, same(discounted));
      expect(selected.discovery.length, homeRailProductLimit);
      expect(
        selected.featured.map((m) => m.id).toSet().length,
        homeRailProductLimit,
      );
    },
  );

  for (final language in ['en', 'fa']) {
    testWidgets(
      'Home reserves an exactly quoted SKU for Offers, once across all shelves $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final offered = exact('five', discounted: true);
        final feed = HomeFeedState(
          items: [
            family([offered, exact('ten')]),
            fixture.product('another'),
            fixture.product('third'),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(harness.Guest.new),
              cartProvider.overrideWith(harness.EmptyCart.new),
              appSettingsProvider.overrideWith(harness.Settings.new),
              homeFeedProvider.overrideWith(() => harness.Feed(feed)),
              homeRecentProductsProvider.overrideWith((ref) async => []),
              homeOffersProvider.overrideWith((ref) async => [offered]),
              homeWellnessPreviewProvider.overrideWith((_, _) async => []),
              homeAdditionalShelvesProvider.overrideWith(
                (ref) async => [
                  HomeCategoryShelf(
                    category: const Category(
                      id: 'antibiotic',
                      slug: 'antibiotic',
                      name: 'Antibiotics',
                      nameDari: '',
                    ),
                    products: [
                      exact('ten'),
                      fixture.product('another'),
                      fixture.product('third'),
                    ],
                  ),
                ],
              ),
              homeCollectionsProvider.overrideWith((ref) async => []),
              categoriesProvider.overrideWith((ref) => Stream.value([])),
              manufacturersProvider.overrideWith((ref) async => []),
              promotionalBannersProvider.overrideWith(
                (ref) => Stream.value([]),
              ),
              healthArticlesProvider.overrideWith((ref) => Stream.value([])),
              medicinesProvider.overrideWith((ref, query) => Stream.value([])),
            ],
            child: MaterialApp(
              theme: buildV2Theme(),
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('fa')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const V2HomeScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final captured = <String, List<Medicine>>{};
        final scroll = find.byKey(const PageStorageKey('v2-home-scroll'));
        for (int i = 0; i < 7; i++) {
          for (final rail in tester.widgetList<V2ProductRail>(
            find.byType(V2ProductRail, skipOffstage: false),
          )) {
            captured[(rail.key! as PageStorageKey).value as String] =
                rail.items;
          }
          await tester.drag(scroll, const Offset(0, -350));
          await tester.pump(const Duration(milliseconds: 200));
        }
        final displayed = captured.values.expand((m) => m).toList();
        expect(
          displayed.map((m) => m.id),
          unorderedEquals([offered.id, 'another', 'third']),
        );
        expect(
          captured['home-collection-featured']!.map((m) => m.id),
          unorderedEquals(['another', 'third']),
        );
        final quote = captured['home-collection-offers']!.single;
        expect(quote.id, offered.id);
        expect(quote.currentPrice, '90.00');
        expect(quote.pricing!.skuId, offered.id);
        expect(quote.pricing!.discountPercent, 10);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
