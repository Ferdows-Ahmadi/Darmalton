import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_composition.dart';
import 'package:darmalton_pharmacy/src/features/home/home_discovery.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/campaign.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/hero_carousel.dart';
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

final _products = [
  Medicine.fromJson({
    'id': 'test-supplement',
    'brand_name': 'Osteo One',
    'category': {'slug': 'dietary-supplement'},
    'image_url': 'https://example.invalid/unit-test-supplement.jpg',
  }),
  Medicine.fromJson({
    'id': 'test-iron',
    'brand_name': 'Rubifer',
    'category': {'slug': 'iron-supplement'},
    'image_url': 'https://example.invalid/unit-test-iron.jpg',
  }),
];

void main() {
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });

  for (final language in ['en', 'fa']) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets('discovery layout remains bounded $language/$width/$scale', (
          tester,
        ) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          final errors = <FlutterErrorDetails>[];
          final originalErrorHandler = FlutterError.onError;
          FlutterError.onError = (details) {
            errors.add(details);
            originalErrorHandler?.call(details);
          };
          addTearDown(() => FlutterError.onError = originalErrorHandler);
          await tester.binding.setSurfaceSize(Size(width, 1100));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final title = DariStrings.t(
            'سلامتی امروز،\nزندگی بهتر فردا',
            'A healthier\ntomorrow',
          );
          final subtitle = DariStrings.t(
            'محصولات صحی برای زندگی روزانه',
            'Explore everyday health products',
          );
          final cta = DariStrings.t('خرید کنید', 'Shop now');
          var heroTaps = 0, supplementTaps = 0, ironTaps = 0, supportTaps = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildV2Theme(),
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('fa')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: V2HeroCarousel(
                          visible: false,
                          campaigns: [
                            (
                              V2CampaignData(
                                artwork:
                                    'assets/home/discovery/discovery-hero.png',
                                title: title,
                                subtitle: subtitle,
                                cta: cta,
                                homeDiscovery: true,
                              ),
                              () => heroTaps++,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      V2CategoryShortcuts(categories: _categories),
                      const SizedBox(height: 12),
                      HomeCollectionPair(
                        products: _products,
                        onSupplements: () => supplementTaps++,
                        onIron: () => ironTaps++,
                      ),
                      const SizedBox(height: 12),
                      HomeServiceStrip(
                        key: const Key('unit-home-support'),
                        title: DariStrings.t(
                          'نیاز به راهنمایی دارید؟',
                          'Need help with your medicines?',
                        ),
                        subtitle: DariStrings.t(
                          'با تیم پشتیبانی تماس بگیرید.',
                          'Contact our support team.',
                        ),
                        icon: Icons.headset_mic_outlined,
                        onTap: () => supportTaps++,
                        support: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          // Catalogue HTTP is deliberately isolated in widget tests. Let asset
          // decoding/layout settle without waiting on the network placeholder.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(
            tester.takeException(),
            isNull,
            reason: errors.map((error) => error.toString()).join('\n'),
          );
          final hero = tester.getRect(find.byType(V2HeroCarousel));
          expect(hero.width, closeTo(width - 32, .01));
          final copy = tester.getRect(find.text(title));
          final button = tester.getRect(find.text(cta));
          for (final text in [title, subtitle, cta]) {
            final rect = tester.getRect(find.text(text));
            expect(rect.left, greaterThanOrEqualTo(hero.left));
            expect(rect.right, lessThanOrEqualTo(hero.right));
            expect(rect.top, greaterThanOrEqualTo(hero.top));
            expect(rect.bottom, lessThanOrEqualTo(hero.bottom));
          }
          expect(
            language == 'fa' ? copy.center.dx : button.center.dx,
            language == 'fa'
                ? greaterThan(hero.center.dx)
                : lessThan(hero.center.dx),
          );
          await tester.tap(find.text(cta));
          expect(heroTaps, 1);

          final group = find.byType(V2CategoryShortcuts);
          final bounds = tester.getRect(group);
          final links = find.descendant(
            of: group,
            matching: find.byType(InkWell),
          );
          expect(links, findsNWidgets(3));
          for (final element in links.evaluate()) {
            final tile = tester.getRect(find.byWidget(element.widget));
            expect(tile.left, greaterThanOrEqualTo(bounds.left));
            expect(tile.right, lessThanOrEqualTo(bounds.right + .01));
            expect(tile.height, greaterThanOrEqualTo(48));
          }

          final supplement = find.byKey(
            const Key('home-supplement-collection'),
          );
          final iron = find.byKey(const Key('home-iron-collection'));
          final supplementBounds = tester.getRect(supplement);
          final ironBounds = tester.getRect(iron);
          for (final (tile, asset) in [
            (supplement, 'assets/home/discovery/discovery-supplements.png'),
            (iron, 'assets/home/v2/campaign-wellness-demo.jpg'),
          ]) {
            final images = find.descendant(
              of: tile,
              matching: find.byType(Image),
            );
            expect(images, findsOneWidget);
            final image = tester.widget<Image>(images);
            expect(image.image, isA<AssetImage>());
            expect((image.image as AssetImage).assetName, asset);
            expect(image.fit, BoxFit.cover);
            expect(tester.getRect(images), tester.getRect(tile));
            final artworkTransform = tester.widget<Transform>(
              find.ancestor(of: images, matching: find.byType(Transform)).first,
            );
            expect(
              artworkTransform.transform.storage[0],
              language == 'fa' ? -1.0 : 1.0,
              reason: 'Text-free subject composition follows the copy side',
            );
          }
          if (scale == 1) {
            expect(supplementBounds.top, closeTo(ironBounds.top, .01));
            expect(supplementBounds.width, closeTo((width - 42) / 2, .01));
            final supplementTitle = tester.getRect(
              find.descendant(
                of: supplement,
                matching: find.text(
                  DariStrings.t('مکمل‌های غذایی', 'Daily supplements'),
                ),
              ),
            );
            final ironTitle = tester.getRect(
              find.descendant(
                of: iron,
                matching: find.text(
                  DariStrings.t('مکمل‌های آهن', 'Iron supplements'),
                ),
              ),
            );
            final supplementCta = tester.getRect(
              find.descendant(
                of: supplement,
                matching: find.text(DariStrings.t('مشاهده', 'Explore')),
              ),
            );
            final ironCta = tester.getRect(
              find.descendant(
                of: iron,
                matching: find.text(DariStrings.t('مشاهده', 'Explore')),
              ),
            );
            expect(supplementTitle.top, closeTo(ironTitle.top, .01));
            expect(supplementCta.top, closeTo(ironCta.top, .01));
          } else {
            expect(supplementBounds.width, closeTo(width - 32, .01));
            expect(
              ironBounds.top,
              greaterThanOrEqualTo(supplementBounds.bottom + 9.9),
            );
          }
          await tester.ensureVisible(supplement);
          await tester.tap(supplement);
          expect(supplementTaps, 1);
          await tester.ensureVisible(iron);
          await tester.tap(iron);
          expect(ironTaps, 1);
          final support = find.byKey(const Key('unit-home-support'));
          await tester.ensureVisible(support);
          await tester.tap(support);
          expect(supportTaps, 1);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        });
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
        final account = tester.getRect(
          find.byKey(const Key('account-menu-button')),
        );
        final logo = tester.getRect(find.byKey(const Key('home-wordmark')));
        final notification = tester.getRect(
          find.byKey(const Key('notification-button')),
        );
        expect(account.height, 44);
        expect(notification.height, 44);
        expect(logo.width, 112);
        expect(logo.height, 42);
        final ltr = language == 'en';
        expect(
          ltr
              ? account.left >= notification.right
              : account.right <= notification.left,
          isTrue,
        );
        expect(
          ltr
              ? notification.left >= logo.right
              : notification.right <= logo.left,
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
            expect(rail.items.length, lessThanOrEqualTo(3));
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
          'home-collection-supplements',
          'home-collection-everyday',
          'home-collection-offers',
          'home-collection-iron',
        });
        expect(sawPromo, isTrue);
        expect(seen['home-collection-everyday'], {'everyday'});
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
          closeTo(language == 'fa' ? 374 : 16, .02),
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
