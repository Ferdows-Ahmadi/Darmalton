import 'package:darmalton_pharmacy/src/app.dart' as production;
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_repository.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/healthcare_home.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Guest extends AuthController {
  @override
  Future<User?> build() async => null;
}

class EmptyCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'guest', items: [], subtotal: '0');
}

class Settings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

class Feed extends HomeFeedController {
  Feed(this.result);
  final HomeFeedState result;
  @override
  Future<HomeFeedState> build() async => result;
}

void main() {
  testWidgets('Home seasonal directory returns in one Home tab tap', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const categories = [
      Category(
        id: 'pain',
        slug: 'pain-relief',
        name: 'Pain relief',
        nameDari: 'تسکین درد',
      ),
    ];
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(Guest.new),
        cartProvider.overrideWith(EmptyCart.new),
        appSettingsProvider.overrideWith(Settings.new),
        homeFeedProvider.overrideWith(
          () => Feed(const HomeFeedState(items: [])),
        ),
        homeRecentProductsProvider.overrideWith((_) async => []),
        homeOffersProvider.overrideWith((_) async => []),
        homeAdditionalShelvesProvider.overrideWith((_) async => []),
        homeCollectionsProvider.overrideWith((_) async => []),
        categoriesProvider.overrideWith((_) => Stream.value(categories)),
        v2CategoriesProvider.overrideWith((_) async => categories),
        manufacturersProvider.overrideWith((_) async => []),
        promotionalBannersProvider.overrideWith((_) => Stream.value([])),
        healthArticlesProvider.overrideWith((_) => Stream.value([])),
        medicinesProvider.overrideWith((_, _) => Stream.value([])),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(production.routerProvider)..go('/catalogue');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router, theme: buildV2Theme()),
      ),
    );
    await tester.pumpAndSettle();
    final scroll = find.byKey(const PageStorageKey('v2-home-scroll'));
    final controller = tester.widget<CustomScrollView>(scroll).controller!;
    final seasonal = find.byType(SeasonalHealthcare);
    await tester.scrollUntilVisible(
      seasonal,
      100,
      scrollable: find
          .descendant(of: scroll, matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    final offset = controller.offset;
    await tester.tap(seasonal);
    await tester.pumpAndSettle();
    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('category-pain-relief')), findsOneWidget);
    final categorySearch = find.byKey(const Key('categories-search'));
    await tester.enterText(categorySearch, 'pain');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-home')));
    await tester.pumpAndSettle();
    expect(find.byType(V2HomeScreen), findsOneWidget);
    expect(find.byType(CategoriesScreen), findsNothing);
    expect(
      tester.widget<CustomScrollView>(scroll).controller,
      same(controller),
    );
    expect(controller.offset, offset);
    // Switching back restores the directory's search, and Android Back from
    // that root returns to the previously scrolled Home screen.
    await tester.tap(seasonal);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(categorySearch).controller!.text, 'pain');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(V2HomeScreen), findsOneWidget);
    expect(controller.offset, offset);
  });
  for (final cached in [false, true]) {
    testWidgets(
      'whole Home with ${cached ? 'cached' : 'empty'} data stays honest and renderable',
      (tester) async {
        DariStrings.configure('en');
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final state = HomeFeedState(
          items: cached
              ? [
                  Medicine.fromJson({
                    'id': 'cached',
                    'brand_name': 'Cached medicine',
                  }),
                ]
              : [],
          cached: cached,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(Guest.new),
              cartProvider.overrideWith(EmptyCart.new),
              appSettingsProvider.overrideWith(Settings.new),
              homeFeedProvider.overrideWith(() => Feed(state)),
              homeRecentProductsProvider.overrideWith((ref) async => []),
              homeOffersProvider.overrideWith((ref) async => []),
              homeAdditionalShelvesProvider.overrideWith((ref) async => []),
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
              home: const V2HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (cached) {
          expect(find.text('Refresh live price and stock'), findsOneWidget);
          expect(find.byTooltip('Add to cart'), findsNothing);
        } else {
          final message = find.text('No products to show yet.');
          await tester.scrollUntilVisible(
            message,
            250,
            scrollable: find
                .descendant(
                  of: find.byKey(const PageStorageKey('v2-home-scroll')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(message, findsOneWidget);
        }
      },
    );
  }
}
