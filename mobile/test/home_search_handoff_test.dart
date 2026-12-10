import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_composition.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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
        'Home search hands off only after painted departure and hides on first '
        're-entry frame: $language/reducedMotion=$reducedMotion',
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
            final controller = tester
                .widget<CustomScrollView>(scrollView)
                .controller!;
            final paintedKey = tester
                .widget<HomeDiscoverySearch>(find.byType(HomeDiscoverySearch))
                .controlKey!;
            final paintedControl = find.byKey(paintedKey);
            final mainTarget = find.byKey(const Key('home-search'));
            final headerTarget = find.byKey(const Key('collapsed-home-search'));
            final viewportTop = tester.getRect(scrollView).top;
            final initialPaintedRect = tester.getRect(paintedControl);
            final departureOffset = initialPaintedRect.bottom - viewportTop;
            expect(initialPaintedRect.height, 50);
            expect(tester.getRect(mainTarget).height, 54);
            expect(
              departureOffset,
              lessThan(controller.position.maxScrollExtent),
            );

            final headerLabel = DariStrings.t('جستجو', 'Search');
            final mainLabel = DariStrings.t(
              'جستجوی دوا و محصولات صحی',
              'Search medicines and health products',
            );
            final headerSemantics = find.semantics.byPredicate(
              (node) => node.getSemanticsData().tooltip == headerLabel,
            );
            Opacity headerOpacity() => tester.widget<Opacity>(
              find
                  .ancestor(of: headerTarget, matching: find.byType(Opacity))
                  .first,
            );
            IgnorePointer pointerGuard(Finder target) =>
                tester.widget<IgnorePointer>(
                  find
                      .ancestor(
                        of: target,
                        matching: find.byType(IgnorePointer),
                      )
                      .first,
                );
            ExcludeSemantics semanticsGuard(Finder target) =>
                tester.widget<ExcludeSemantics>(
                  find
                      .ancestor(
                        of: target,
                        matching: find.byType(ExcludeSemantics),
                      )
                      .first,
                );

            void expectMainOnly() {
              expect(headerOpacity().opacity, 0);
              expect(pointerGuard(headerTarget).ignoring, isTrue);
              expect(semanticsGuard(headerTarget).excluding, isTrue);
              expect(headerSemantics, findsNothing);
              expect(pointerGuard(mainTarget).ignoring, isFalse);
              expect(semanticsGuard(mainTarget).excluding, isFalse);
              expect(find.bySemanticsLabel(mainLabel), findsOneWidget);
            }

            expectMainOnly();
            // Leave just 0.1 dp of the decorated lower outline visible. The
            // larger 54 dp hit padding is deliberately not the handoff boundary.
            controller.jumpTo(departureOffset - .1);
            await tester.pump();
            expect(
              tester.getRect(paintedControl).bottom,
              closeTo(viewportTop + .1, .001),
            );
            expectMainOnly();
            await tester.tap(headerTarget, warnIfMissed: false);
            await tester.pump();
            expect(find.text('Search route'), findsNothing);

            // The surviving bottom touch padding remains a real search action.
            await tester.tapAt(Offset(195, viewportTop + 2));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(find.text('Search route'), findsOneWidget);
            router.pop();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expectMainOnly();

            controller.jumpTo(departureOffset);
            await tester.pump();
            expect(
              tester.getRect(paintedControl).bottom,
              closeTo(viewportTop, .001),
            );
            expect(pointerGuard(headerTarget).ignoring, isFalse);
            expect(semanticsGuard(headerTarget).excluding, isFalse);
            expect(headerOpacity().opacity, reducedMotion ? 1 : 0);
            await tester.pump(const Duration(milliseconds: 80));
            expect(
              tester.getRect(paintedControl).bottom,
              lessThanOrEqualTo(viewportTop),
            );
            if (reducedMotion) {
              expect(headerOpacity().opacity, 1);
            } else {
              expect(headerOpacity().opacity, greaterThan(0));
              expect(headerOpacity().opacity, lessThan(1));
            }
            await tester.pump(const Duration(milliseconds: 80));
            expect(headerOpacity().opacity, 1);
            expect(pointerGuard(headerTarget).ignoring, isFalse);
            expect(semanticsGuard(headerTarget).excluding, isFalse);
            expect(headerSemantics, findsOne);
            expect(
              headerSemantics.evaluate().single.getSemanticsData().hasAction(
                SemanticsAction.tap,
              ),
              isTrue,
            );
            expect(pointerGuard(mainTarget).ignoring, isTrue);
            expect(semanticsGuard(mainTarget).excluding, isTrue);
            expect(find.bySemanticsLabel(mainLabel), findsNothing);

            // A settled reverse fade could hide a duplicate-icon frame. Assert
            // the very first rendered re-entry frame before any settling pumps.
            controller.jumpTo(departureOffset - .1);
            await tester.pump();
            expect(
              tester.getRect(paintedControl).bottom,
              closeTo(viewportTop + .1, .001),
            );
            expectMainOnly();
            await tester.pump(const Duration(milliseconds: 80));
            expectMainOnly();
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
