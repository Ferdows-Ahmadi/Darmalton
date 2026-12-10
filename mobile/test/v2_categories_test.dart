import 'package:darmalton_pharmacy/src/app.dart' as production;
import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_repository.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';
import 'package:darmalton_pharmacy/src/features/catalog/search_results_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/healthcare_home.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'v2_listing_test.dart' as fixture;

final categories = List.generate(
  15,
  (i) => Category(
    id: 'id-$i',
    name: i == 14
        ? 'A deliberately long category name with mixed 500mg metadata'
        : 'Category $i',
    nameDari: 'دسته‌بندی $i',
    slug: 'category-$i',
  ),
);
GoRouter routes() {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  final router = container.read(production.routerProvider);
  router.go('/categories');
  return router;
}

Widget app(
  GoRouter router,
  Future<List<Category>> Function() load, {
  String language = 'en',
  double scale = 1,
  List<CatalogueQuery>? queries,
}) => ProviderScope(
  overrides: [
    v2CategoriesProvider.overrideWith((_) => load()),
    categoriesProvider.overrideWith((_) => Stream.value(categories)),
    manufacturersProvider.overrideWith((_) async => []),
    cartProvider.overrideWith(fixture.EmptyCart.new),
    appSettingsProvider.overrideWith(() => fixture.Settings(language)),
    listingRepositoryProvider.overrideWithValue(
      fixture.Pages((q, n) async {
        queries?.add(q);
        return ListingPage([fixture.item('one')], 1, null);
      }),
    ),
  ],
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
);
void main() {
  testWidgets('Seasonal care opens the populated category directory', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: SeasonalHealthcare()),
        ),
        GoRoute(
          path: '/categories',
          builder: (_, _) => const CategoriesScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      app(router, () async => categories.take(1).toList()),
    );
    await tester.tap(find.byType(SeasonalHealthcare));
    await tester.pumpAndSettle();
    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('category-category-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test(
    'category search matches real names, Dari aliases and Arabic letter variants',
    () {
      DariStrings.configure('fa');
      const c = Category(
        id: 'id',
        name: 'Pain Relief',
        nameDari: 'تسکین درد',
        slug: 'pain-relief',
      );
      expect(categoryMatches(c, ' PAIN '), true);
      expect(categoryMatches(c, 'تسكين'), true);
      expect(categoryMatches(c, 'antibiotic'), false);
    },
  );
  for (final language in ['fa', 'en']) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'Categories $language $width scale $scale wraps all names; local search does not refetch',
          (tester) async {
            DariStrings.configure(language);
            addTearDown(() => DariStrings.configure('fa'));
            await tester.binding.setSurfaceSize(Size(width, 844));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final router = routes();
            addTearDown(router.dispose);
            var calls = 0;
            await tester.pumpWidget(
              app(
                router,
                () async {
                  calls++;
                  return categories;
                },
                language: language,
                scale: scale,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final field = find.byKey(const Key('categories-search'));
            await tester.enterText(field, 'Category 14');
            await tester.pump();
            expect(calls, 1);
            // This query does not match the deliberate long name; no-result state is real filtering.
            expect(
              find.text(
                language == 'en'
                    ? 'No matching categories'
                    : 'دسته‌بندی پیدا نشد',
              ),
              findsOneWidget,
            );
            await tester.enterText(field, 'Category 2');
            await tester.pump();
            expect(
              find.byKey(const ValueKey('category-category-2')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('category-category-3')),
              findsNothing,
            );
            expect(
              tester.widget<TextField>(field).textDirection,
              TextDirection.ltr,
            );
            await tester.enterText(field, 'دسته‌بندی');
            await tester.pump();
            expect(
              tester.widget<TextField>(field).textDirection,
              TextDirection.rtl,
            );
            await tester.enterText(field, '');
            await tester.pump();
            await tester.drag(
              find.byType(ListView).first,
              const Offset(0, -2200),
            );
            await tester.pumpAndSettle();
            expect(
              find.byKey(const ValueKey('category-category-14')),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
            expect(calls, 1);
          },
        );
      }
    }
  }
  testWidgets(
    'category push keeps real slug and Back restores exact discovery scroll',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = routes();
      addTearDown(router.dispose);
      final queries = <CatalogueQuery>[];
      await tester.pumpWidget(
        app(router, () async => categories, queries: queries),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(find.byType(ListView).first);
      final before = list.controller!.offset;
      final target = find.byKey(const ValueKey('category-category-9'));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final offset = list.controller!.offset;
      expect(before, greaterThan(0));
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SearchResultsScreen>(find.byType(SearchResultsScreen))
            .initialCategory,
        'category-9',
      );
      expect(queries.single.category, 'category-9');
      expect(find.text('Category 9'), findsWidgets);
      await tester.tap(find.byKey(const Key('listing-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Price: low to high'));
      await tester.pumpAndSettle();
      expect(queries.last.category, 'category-9');
      expect(queries.last.ordering, 'price');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<ListView>(find.byType(ListView).first).controller!.offset,
        offset,
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final mode in ['loading', 'empty', 'service', 'offline']) {
    testWidgets('Categories $mode is honest and retry recovers', (
      tester,
    ) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final router = routes();
      addTearDown(router.dispose);
      var count = 0;
      final pending = Completer<List<Category>>();
      await tester.pumpWidget(
        app(router, () {
          count++;
          if (count > 1) return Future.value(categories);
          return switch (mode) {
            'loading' => pending.future,
            'empty' => Future.value([]),
            'service' => Future.error(
              const ApiException('private diagnostic', statusCode: 503),
            ),
            _ => Future.error(const ApiException('private diagnostic')),
          };
        }),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('private diagnostic'), findsNothing);
      if (mode == 'loading') {
        expect(find.byKey(const Key('categories-loading')), findsOneWidget);
        pending.complete(categories);
      } else {
        expect(
          find.text(switch (mode) {
            'empty' => 'No categories yet',
            'service' => 'Categories could not be loaded',
            _ => 'You’re offline',
          }),
          findsOneWidget,
        );
        await tester.tap(find.text(mode == 'empty' ? 'Refresh' : 'Retry'));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('category-category-0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
