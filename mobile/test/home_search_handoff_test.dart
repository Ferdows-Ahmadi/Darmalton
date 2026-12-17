import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Guest extends AuthController {
  @override
  Future<User?> build() async => null;
}

class _EmptyCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'test', items: [], subtotal: '0');
}

class _Settings extends AppSettingsController {
  _Settings(this.language);
  final String language;

  @override
  Future<AppSettings> build() async => AppSettings(languageCode: language);
}

class _Feed extends HomeFeedController {
  @override
  Future<HomeFeedState> build() async => HomeFeedState(
    items: List.generate(
      // Keep two real-sized shelves in this geometry harness: ten items now
      // fill only Featured, whose compact cards no longer force a tall feed.
      20,
      (index) => Medicine.fromJson({
        'id': 'boundary-test-$index',
        'brand_name': 'Boundary medicine $index',
        'brand_name_dari': 'دوای آزمایشی $index',
        'image_url': 'https://example.invalid/boundary-test-$index.jpg',
        'price': '100.00',
        'available_quantity': 10,
      }),
    ),
  );
}

void main() {
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });

  for (final language in ['en', 'fa']) {
    for (final reducedMotion in [false, true]) {
      testWidgets(
        'One accessible search stays in the toolbar during scrolling: $language/reducedMotion=$reducedMotion',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          // A compact phone leaves enough travel to test both sides of the
          // boundary even with the isolated feed's single featured row.
          await tester.binding.setSurfaceSize(const Size(390, 640));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final semantics = tester.ensureSemantics();
          try {
            final router = GoRouter(
              initialLocation: '/home',
              routes: [
                GoRoute(path: '/home', builder: (_, _) => const V2HomeScreen()),
                GoRoute(
                  path: '/search',
                  builder: (_, _) => const Scaffold(body: Text('Search route')),
                ),
              ],
            );
            addTearDown(router.dispose);
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  authProvider.overrideWith(_Guest.new),
                  cartProvider.overrideWith(_EmptyCart.new),
                  appSettingsProvider.overrideWith(() => _Settings(language)),
                  homeFeedProvider.overrideWith(_Feed.new),
                  homeRecentProductsProvider.overrideWith((ref) async => []),
                  homeOffersProvider.overrideWith((ref) async => []),
                  homeAdditionalShelvesProvider.overrideWith(
                    (ref) async => [
                      // Three real-sized category shelves keep the header boundary
                      // harness scrollable after removing all empty card height.
                      for (final slug in [
                        'antibiotic',
                        'pain-relief',
                        'vitamins',
                      ])
                        HomeCategoryShelf(
                          category: Category(
                            id: slug,
                            slug: slug,
                            name: slug,
                            nameDari: slug,
                          ),
                          products: [
                            Medicine.fromJson({
                              'id': 'category-$slug',
                              'brand_name': slug,
                              'image_url':
                                  'https://example.invalid/category-$slug.jpg',
                              'category': {'slug': slug},
                              'price': '100.00',
                              'available_quantity': 10,
                            }),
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
                  healthArticlesProvider.overrideWith(
                    (ref) => Stream.value([]),
                  ),
                  medicinesProvider.overrideWith(
                    (ref, query) => Stream.value([]),
                  ),
                ],
                child: MaterialApp.router(
                  routerConfig: router,
                  theme: buildV2Theme(),
                  locale: Locale(language),
                  supportedLocales: const [Locale('en'), Locale('fa')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      padding: const EdgeInsets.only(top: 24, bottom: 24),
                      disableAnimations: reducedMotion,
                    ),
                    child: child!,
                  ),
                ),
              ),
            );
            // Network thumbnails are isolated by the widget-test HTTP client;
            // their loading indicators need not settle for this geometry test.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            final scrollView = find.byKey(
              const PageStorageKey('v2-home-scroll'),
            );
            final search = find.byKey(const Key('home-search'));
            expect(search.hitTestable(), findsOneWidget);
            final top = tester.getTopLeft(search);
            await tester.drag(scrollView, const Offset(0, -470));
            await tester.pump(const Duration(milliseconds: 250));
            expect(tester.getTopLeft(search), top);
            expect(search.hitTestable(), findsOneWidget);
            expect(
              find.byKey(const Key('collapsed-home-search')),
              findsNothing,
            );
            await tester.tap(search);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(find.text('Search route'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  }
}
