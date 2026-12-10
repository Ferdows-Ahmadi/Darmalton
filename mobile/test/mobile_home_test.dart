import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/auth_gate.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_components.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_category_presentation.dart';
import 'package:flutter/material.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

const medicine = Medicine(
  id: 'exact-sku',
  brandName: 'Medicine',
  brandNameDari: 'دوای آزمایشی',
  genericName: '',
  strength: '10 mg',
  dosageForm: 'Tablet',
  dosageFormDari: 'قرص',
  packSize: '30 tablets',
  categoryName: '',
  categoryNameDari: '',
  manufacturer: '',
  description: '',
  descriptionDari: '',
  imageUrl: '',
  prescriptionRequired: true,
  availableQuantity: 2,
  price: '60.00',
);

class GuestAuth extends AuthController {
  @override
  Future<User?> build() async => null;
}

class EnglishSettings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

void main() {
  test(
    'Home category aliases preserve supplied Dari and unknown backend names',
    () {
      const known = Category(
        id: 'one',
        name: 'Antibiotic',
        nameDari: '',
        slug: 'antibiotic',
      );
      const translated = Category(
        id: 'two',
        name: 'Antibiotic',
        nameDari: 'نام دری',
        slug: 'antibiotic',
      );
      const unknown = Category(
        id: 'three',
        name: 'Unmapped category',
        nameDari: '',
        slug: 'unmapped',
      );
      DariStrings.configure('fa');
      addTearDown(() => DariStrings.configure('fa'));
      expect(homeCategoryLabel(known), 'آنتی‌بیوتیک');
      expect(homeCategoryLabel(translated), 'نام دری');
      expect(homeCategoryLabel(unknown), unknown.name);
      DariStrings.configure('en');
      expect(homeCategoryLabel(known), 'Antibiotics');
    },
  );

  testWidgets('constant Home copy refreshes on an in-place locale change', (
    tester,
  ) async {
    addTearDown(() => DariStrings.configure('fa'));
    for (final language in ['fa', 'en', 'fa']) {
      DariStrings.configure(language);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('fa'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(
            body: Column(
              children: [
                HomePrescriptionBanner(),
                HomeLoadMessage(empty: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'en' ? 'Send your prescription' : 'نسخهٔ خود را بفرستید',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          language == 'en'
              ? 'No products to show yet.'
              : 'هنوز محصولی برای نمایش نیست.',
        ),
        findsOneWidget,
      );
    }
  });

  test('shared destinations map descendants to their intended parent', () {
    expect(CustomerDestination.primary.map((d) => d.route), [
      '/catalogue',
      '/categories',
      '/favorites',
      '/orders',
      '/profile',
    ]);
    expect(
      CustomerDestination.forPath('/orders/one'),
      CustomerDestination.orders,
    );
    expect(
      CustomerDestination.forPath('/notifications'),
      CustomerDestination.account,
    );
    expect(
      CustomerDestination.forPath('/settings/profile'),
      CustomerDestination.account,
    );
    expect(
      CustomerDestination.forPath('/medicines/one'),
      CustomerDestination.categories,
    );
    expect(
      CustomerDestination.forPath('/favorites'),
      CustomerDestination.favorites,
    );
    expect(
      CustomerDestination.forPath('/prescription?medicineId=one'),
      CustomerDestination.prescriptions,
    );
    expect(CustomerDestination.forPath('/checkout'), CustomerDestination.cart);
  });

  testWidgets(
    'all primary destinations navigate with one bar and correct selection',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/catalogue',
        routes: [
          for (final d in CustomerDestination.primary)
            GoRoute(
              path: d.route,
              builder: (_, _) =>
                  MainScaffold(destination: d, child: Text('BODY ${d.name}')),
            ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appSettingsProvider.overrideWith(EnglishSettings.new)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      for (final d in CustomerDestination.primary) {
        await tester.tap(find.byKey(ValueKey('nav-${d.name}')));
        await tester.pumpAndSettle();
        expect(find.text('BODY ${d.name}'), findsOneWidget);
        expect(find.byType(V2Navigation), findsOneWidget);
        expect(
          tester.widget<V2Navigation>(find.byType(V2Navigation)).destination,
          d,
        );
      }
    },
  );

  for (final direction in TextDirection.values) {
    testWidgets('Home components fit 320dp at 160 percent in $direction', (
      tester,
    ) async {
      DariStrings.configure(direction == TextDirection.ltr ? 'en' : 'fa');
      addTearDown(() => DariStrings.configure('fa'));
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: Directionality(
                textDirection: direction,
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: Column(
                      children: [
                        const HomeCollectionBanner(medicine: null),
                        const HomePrescriptionBanner(),
                        const HomeCategoryStrip(
                          categories: [
                            Category(
                              id: 'one',
                              name: 'Supplements',
                              nameDari: 'مکمل‌ها',
                              slug: 'supplements',
                            ),
                          ],
                        ),
                        const V2ProductRail(
                          items: [medicine],
                          presentation: ProductCardPresentation.homeDiscovery,
                        ),
                        const HomeLoadMessage(empty: true),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView && w.scrollDirection == Axis.vertical,
        ),
        const Offset(0, -550),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('home-add-exact-sku')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-rx-badge-exact-sku')),
        findsOneWidget,
      );
    });
  }

  testWidgets(
    'Home card opens its exact SKU; campaign and Rx actions have real destinations',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/catalogue',
        routes: [
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    HomeCollectionBanner(medicine: null),
                    HomePrescriptionBanner(),
                    V2ProductRail(
                      items: [medicine],
                      presentation: ProductCardPresentation.homeDiscovery,
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (final path in [
            '/search',
            '/prescription',
            '/medicines/exact-sku',
          ])
            GoRoute(
              path: path,
              builder: (_, _) => Scaffold(body: Text(path)),
            ),
        ],
      );
      addTearDown(router.dispose);
      for (final entry in [
        (find.byKey(const Key('home-collection-banner')), '/search'),
        (find.byKey(const Key('home-prescription-banner')), '/prescription'),
        (find.byType(V2ProductCard), '/medicines/exact-sku'),
      ]) {
        router.go('/catalogue');
        await tester.pumpWidget(
          ProviderScope(child: MaterialApp.router(routerConfig: router)),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(entry.$1);
        await tester.tap(entry.$1);
        await tester.pumpAndSettle();
        expect(find.text(entry.$2), findsOneWidget);
      }
    },
  );

  testWidgets('guest prescription gate retains exact query through sign-in', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final router = GoRouter(
      initialLocation: '/prescription?medicineId=exact-sku',
      routes: [
        GoRoute(
          path: '/prescription',
          builder: (_, state) => ProtectedRoute(
            destination: state.uri.toString(),
            child: const Text('PRIVATE'),
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, state) => Text(state.uri.queryParameters['returnTo']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(GuestAuth.new),
          appSettingsProvider.overrideWith(EnglishSettings.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE'), findsNothing);
    expect(find.byType(V2Navigation), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('/prescription?medicineId=exact-sku'), findsOneWidget);
  });
}
