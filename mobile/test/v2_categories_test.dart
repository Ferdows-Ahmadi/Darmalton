import 'package:darmalton_pharmacy/src/app.dart' as production;

import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_repository.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';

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
    categoriesProvider.overrideWith((_) => Stream.fromFuture(load())),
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
  for (final language in ['en', 'fa']) {
    for (final size in [360.0, 390.0, 430.0]) {
      testWidgets(
        'Photographic department filter and typed search stay scoped in $language at $size dp',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(size, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final router = routes();
          addTearDown(router.dispose);
          final queries = <CatalogueQuery>[];
          await tester.pumpWidget(
            app(
              router,
              () async => categories,
              language: language,
              scale: size == 360 ? 1.5 : 1,
              queries: queries,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(CategoriesScreen), findsOneWidget);
          await tester.tap(
            find.byKey(const ValueKey('department-vitamins-supplements')),
          );
          await tester.pumpAndSettle();
          expect(queries.last.shopperCategory, 'vitamins-supplements');
          await tester.enterText(
            find.byKey(const Key('listing-search')),
            'iron',
          );
          await tester.pump(const Duration(milliseconds: 310));
          await tester.pumpAndSettle();
          expect(queries.last.search, 'iron');
          expect(queries.last.shopperCategory, 'vitamins-supplements');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
