import 'package:darmalton_pharmacy/src/features/home/stitch_discovery.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_discovery.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'v2_home_screen_test.dart' as harness;

final _categories = [
  const Category(
    id: 'antibacterial',
    slug: 'antibacterial',
    name: 'Antibacterial',
    nameDari: '',
  ),
  const Category(
    id: 'antibiotic',
    slug: 'antibiotic',
    name: 'Antibiotic',
    nameDari: '',
  ),
  const Category(
    id: 'dietary-supplement',
    slug: 'dietary-supplement',
    name: 'Dietary Supplement',
    nameDari: '',
  ),
  const Category(
    id: 'iron-supplement',
    slug: 'iron-supplement',
    name: 'Iron Supplement',
    nameDari: '',
  ),
  const Category(
    id: 'kidney-stones',
    slug: 'kidney-stones',
    name: 'Kidney stones',
    nameDari: '',
  ),
  const Category(
    id: 'pain-relief',
    slug: 'pain-relief',
    name: 'Pain relief',
    nameDari: '',
  ),
];

void main() {
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });

  for (final language in ['en', 'fa']) {
    for (final width in [360.0, 390.0, 430.0]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
          'approved photography fits, departments retain their exact destination $language/$width/$scale',
          (tester) async {
            DariStrings.configure(language);
            addTearDown(() => DariStrings.configure('fa'));
            await tester.binding.setSurfaceSize(Size(width, 840));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            String? selected;
            final router = GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (_, _) => const Scaffold(body: ListViewForTest()),
                ),
                GoRoute(
                  path: '/search',
                  builder: (_, state) {
                    selected = state.uri.queryParameters['shopper_category'];
                    return const Scaffold();
                  },
                ),
              ],
            );
            addTearDown(router.dispose);
            await tester.pumpWidget(
              MaterialApp.router(
                routerConfig: router,
                theme: buildV2Theme(),
                locale: Locale(language),
                supportedLocales: const [Locale('en'), Locale('fa')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(
                    c,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byType(EditorialHero), findsOneWidget);
            final images = tester.widgetList<Image>(find.byType(Image));
            expect(
              images.where((i) {
                final src = i.image is ResizeImage
                    ? (i.image as ResizeImage).imageProvider
                    : i.image;
                return src is AssetImage &&
                    src.assetName.startsWith('assets/stitch/');
              }),
              isNotEmpty,
            );
            final name = language == 'en' ? 'Medicines' : 'دواها';
            expect(find.text(name), findsOneWidget);
            await tester.tap(find.text(name));
            await tester.pumpAndSettle();
            expect(selected, 'medicines');
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
  for (final language in ['en', 'fa']) {
    testWidgets(
      'Home shows distinct real shelves and published, routable banners $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        Medicine product(String id, {String category = ''}) =>
            Medicine.fromJson({
              'id': id,
              'sku': id,
              'dispensing_status': 'non_prescription',
              'brand_name': 'Medicine $id',
              'brand_name_dari': 'دوای $id',
              'category': {'slug': category},
              'image_url': 'https://example.invalid/unit-$id.jpg',
              'price': '100.00',
              'available_quantity': 10,
            });
        final feed = HomeFeedState(
          items: List.generate(20, (i) => product('product-$i')),
        );
        final collection = [
          for (var i = 0; i < 3; i++)
            product('supplement-$i', category: 'dietary-supplement'),
          product('iron', category: 'iron-supplement'),
        ];
        final now = DateTime.now().toUtc();
        final discount = Medicine.fromJson({
          ...product('offer').toJson(),
          'price': '80.00',
          'pricing': {
            'sku_id': 'offer',
            'sku': 'offer',
            'regular_price': '100.00',
            'selling_price': '80.00',
            'currency_code': 'AFN',
            'decimal_places': 2,
            'eligible': true,
            'promotion_id': 'approved-campaign',
            'pricing_version': 'test-price',
            'discount_percent': 20,
            'server_time': now.toIso8601String(),
            'starts_at': now
                .subtract(const Duration(hours: 1))
                .toIso8601String(),
            'ends_at': now.add(const Duration(days: 1)).toIso8601String(),
            'quote_expires_at': now
                .add(const Duration(minutes: 8))
                .toIso8601String(),
          },
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(harness.Guest.new),
              cartProvider.overrideWith(harness.EmptyCart.new),
              appSettingsProvider.overrideWith(harness.Settings.new),
              homeFeedProvider.overrideWith(() => harness.Feed(feed)),
              homeRecentProductsProvider.overrideWith((ref) async => []),
              homeOffersProvider.overrideWith((ref) async => [discount]),
              homeWellnessPreviewProvider.overrideWith(
                (ref, slug) async => [
                  if (slug == 'daily-supplements') ...collection,
                  if (slug == 'iron-supplements')
                    product('iron-receipt', category: 'iron-supplements'),
                  if (slug == 'everyday-care') ...[
                    product('iron-receipt', category: 'iron-supplements'),
                    product('everyday'),
                    product('product-0'),
                    Medicine.fromJson({
                      ...product('awaits').toJson(),
                      'dispensing_status': 'unverified',
                    }),
                  ],
                ],
              ),
              homeAdditionalShelvesProvider.overrideWith((ref) async => []),
              homeCollectionsProvider.overrideWith((ref) async => collection),
              categoriesProvider.overrideWith(
                (ref) => Stream.value(_categories),
              ),
              manufacturersProvider.overrideWith((ref) async => []),
              promotionalBannersProvider.overrideWith(
                (ref) => Stream.value([
                  const PromotionalBanner(
                    id: 'real',
                    title: 'Shopping',
                    titleDari: 'خرید',
                    imageUrl: 'https://example.invalid/banner.webp',
                    altText: 'Shopping',
                    altTextDari: 'خرید',
                    actionUrl: '/collections/daily-supplements',
                    displayOrder: 1,
                  ),
                ]),
              ),
              healthArticlesProvider.overrideWith((ref) => Stream.value([])),
              medicinesProvider.overrideWith((ref, query) => Stream.value([])),
            ],
            child: MaterialApp(
              theme: buildV2Theme(),
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('fa')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: const V2HomeScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('home-wordmark')), findsOneWidget);
        final cart = tester.getCenter(find.byKey(const Key('header-cart')));
        final bell = tester.getCenter(
          find.byKey(const Key('notification-button')),
        );
        expect(
          language == 'en' ? cart.dx > bell.dx : cart.dx < bell.dx,
          isTrue,
        );
        final rails = <String>{};
        final seen = <String, Set<String>>{};
        bool sawPromo = false;

        final feedScroll = find.byKey(const PageStorageKey('v2-home-scroll'));
        for (var i = 0; i < 14; i++) {
          for (final rail in tester.widgetList<V2ProductRail>(
            find.byType(V2ProductRail, skipOffstage: false),
          )) {
            rails.add((rail.key! as PageStorageKey).value as String);

            seen.putIfAbsent(
              (rail.key! as PageStorageKey).value as String,
              () => rail.items.map((m) => m.id).toSet(),
            );
            expect(rail.presentation, ProductCardPresentation.homeDiscovery);
            expect(rail.items.length, lessThanOrEqualTo(9));
          }
          sawPromo |= find
              .byKey(const Key('cms-promotion-carousel'))
              .evaluate()
              .isNotEmpty;
          expect(tester.takeException(), isNull);
          await tester.drag(feedScroll, const Offset(0, -500));
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(rails, {
          'home-collection-featured',
          'home-collection-popular',
          'home-collection-supplements',
          'home-collection-offers',
        });
        expect(sawPromo, isTrue);

        expect(seen['home-collection-offers'], {'offer'});
        final identities = seen.values.expand((v) => v).toList();
        expect(identities.toSet().length, identities.length);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final language in ['en', 'fa']) {
    testWidgets(
      'consumer shortcuts keep the localized leading edge and exact destination $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) =>
                  Scaffold(body: V2CategoryShortcuts(categories: _categories)),
            ),
            GoRoute(
              path: '/collections/:collection',
              builder: (_, state) => Text(state.pathParameters['collection']!),
            ),
            GoRoute(
              path: '/search',
              builder: (_, state) => Text(state.uri.query),
            ),
            GoRoute(
              path: '/categories',
              builder: (_, state) => const Text('category-browser'),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            theme: buildV2Theme(),
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('fa')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          ),
        );
        await tester.pumpAndSettle();
        final all = find.text(DariStrings.t('دواها', 'Medicines'));
        final box = tester.getRect(
          find.ancestor(of: all, matching: find.byType(InkWell)).first,
        );
        expect(
          language == 'fa' ? box.right : box.left,
          closeTo(language == 'fa' ? 376 : 14, .02),
        );
        for (final entry in [
          (
            DariStrings.t('ویتامین‌ها', 'Vitamins'),
            'shopper_category=vitamins-supplements',
          ),
          (DariStrings.t('تسکین درد', 'Pain relief'), 'category=pain-relief'),
          (DariStrings.t('دواها', 'Medicines'), 'shopper_category=medicines'),
        ]) {
          await tester.tap(find.text(entry.$1));
          await tester.pumpAndSettle();
          expect(find.text(entry.$2), findsOneWidget);
          router.pop();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}

class ListViewForTest extends StatelessWidget {
  const ListViewForTest({super.key});
  @override
  Widget build(BuildContext context) =>
      ListView(children: const [EditorialHero(), DepartmentPhotos()]);
}
