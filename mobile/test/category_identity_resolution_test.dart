import 'dart:async';

import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/category_identity_resolution.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';
import 'package:darmalton_pharmacy/src/features/catalog/search_results_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _iron = Category(
  id: 'cb9f4407-c87c-49ed-9ed4-84bd748f011b',
  name: 'Iron supplements',
  nameDari: 'مکمل‌های آهن',
  slug: 'iron-supplements',
);
const _pain = Category(
  id: 'd75d6215-d530-44c6-b357-593e0526fcc2',
  name: 'Pain relief',
  nameDari: 'تسکین درد',
  slug: 'pain-relief',
);
const _categories = [_iron, _pain];
const _unknown = '11111111-1111-4111-8111-111111111111';

class _Pages implements ListingRepository {
  final queries = <CatalogueQuery>[];

  @override
  Future<ListingPage> page(CatalogueQuery query, int number) async {
    queries.add(query);
    return const ListingPage([], 0, null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'guest', items: [], subtotal: '0');
}

class _Settings extends AppSettingsController {
  _Settings(this.language);
  final String language;

  @override
  Future<AppSettings> build() async => AppSettings(languageCode: language);
}

Widget _harness(
  _Pages pages,
  String identity,
  String language, {
  Stream<List<Category>>? categoryStream,
  bool? departmentPrescription,
}) => ProviderScope(
  overrides: [
    listingRepositoryProvider.overrideWithValue(pages),
    cartProvider.overrideWith(_EmptyCart.new),
    appSettingsProvider.overrideWith(() => _Settings(language)),
    categoriesProvider.overrideWith(
      (_) => categoryStream ?? Stream.value(_categories),
    ),
    manufacturersProvider.overrideWith((_) async => []),
  ],
  child: MaterialApp(
    theme: buildV2Theme(),
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: SearchResultsScreen(
      initialCategory: identity,
      initialShopperCategory: departmentPrescription == null ? '' : 'medicines',
      initialPrescriptionRequired: departmentPrescription,
    ),
  ),
);

void main() {
  test('UUID and slug routes resolve the same exact category', () {
    for (final identity in [
      _iron.id,
      _iron.slug,
      _iron.id.toUpperCase(),
      _iron.id.replaceAll('-', ''),
      ' ${_iron.id} ',
    ]) {
      expect(resolveCategoryIdentity(_categories, identity), same(_iron));
    }
    expect(resolveCategoryIdentity(_categories, _unknown), isNull);
    expect(resolveCategoryIdentity(_categories, ''), isNull);
    expect(resolveCategoryIdentity(const [], _iron.id), isNull);
  });

  for (final rx in [true, false]) {
    testWidgets(
      'stock and reset preserve the exact dispensing department $rx',
      (tester) async {
        DariStrings.configure('en');
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(420, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final pages = _Pages();
        await tester.pumpWidget(
          _harness(pages, '', 'en', departmentPrescription: rx),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            rx ? 'Prescription medicines' : 'Non-prescription medicines',
          ),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(ChoiceChip, 'Non-prescription'),
          findsNothing,
        );
        await tester.tap(find.widgetWithText(ChoiceChip, 'In stock'));
        await tester.pumpAndSettle();
        expect(pages.queries.last.inStock, isTrue);
        await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
        await tester.pumpAndSettle();
        expect(pages.queries.last.inStock, isNull);
        expect(
          pages.queries.every(
            (q) =>
                q.prescriptionRequired == rx &&
                q.shopperCategory == 'medicines',
          ),
          isTrue,
        );
      },
    );
  }
  for (final language in ['en', 'fa']) {
    final ironLabel = language == 'en' ? 'Iron supplements' : 'مکمل‌های آهن';
    final painLabel = language == 'en' ? 'Pain relief' : 'تسکین درد';

    for (final identity in [_iron.id, _iron.slug]) {
      testWidgets(
        '$language single category heading and filter resolve $identity without changing the query',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(const Size(420, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final pages = _Pages();
          await tester.pumpWidget(_harness(pages, identity, language));
          await tester.pumpAndSettle();
          expect(find.text(ironLabel), findsOneWidget);
          expect(find.text(_iron.id), findsNothing);
          expect(pages.queries.single.category, identity);

          await tester.tap(find.byKey(const Key('listing-filter')));
          await tester.pumpAndSettle();
          final categoryField = find
              .byType(DropdownButtonFormField<String>)
              .first;
          expect(
            tester
                .widget<DropdownButtonFormField<String>>(categoryField)
                .initialValue,
            _iron.slug,
          );
          await tester.ensureVisible(find.byKey(const Key('listing-apply')));
          await tester.tap(find.byKey(const Key('listing-apply')));
          await tester.pumpAndSettle();
          expect(pages.queries.last.category, identity);

          await tester.tap(find.byKey(const Key('listing-filter')));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(DropdownButtonFormField<String>).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text(painLabel).last);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.byKey(const Key('listing-apply')));
          await tester.tap(find.byKey(const Key('listing-apply')));
          await tester.pumpAndSettle();
          expect(pages.queries.last.category, _pain.slug);
          expect(find.text(painLabel), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('$language unavailable category never exposes its UUID', (
      tester,
    ) async {
      DariStrings.configure(language);
      addTearDown(() => DariStrings.configure('fa'));
      final pages = _Pages();
      await tester.pumpWidget(_harness(pages, _unknown, language));
      await tester.pumpAndSettle();
      final label = unresolvedCategoryLabel(language);
      expect(find.text(label), findsOneWidget);
      expect(find.text(_unknown), findsNothing);
      await tester.tap(find.byKey(const Key('listing-filter')));
      await tester.pumpAndSettle();
      expect(find.text(label), findsWidgets);
      expect(find.text(_unknown), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('listing-apply')));
      await tester.tap(find.byKey(const Key('listing-apply')));
      await tester.pumpAndSettle();
      expect(pages.queries.last.category, _unknown);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '$language delayed category data resolves the existing UUID selection',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        final categories = StreamController<List<Category>>();
        addTearDown(categories.close);
        final pages = _Pages();
        await tester.pumpWidget(
          _harness(
            pages,
            _iron.id,
            language,
            categoryStream: categories.stream,
          ),
        );
        await tester.pump();
        expect(
          find.text(unresolvedCategoryLabel(language, loading: true)),
          findsOneWidget,
        );
        expect(find.text(_iron.id), findsNothing);
        await tester.tap(find.byKey(const Key('listing-filter')));
        await tester.pump();
        categories.add(_categories);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DropdownButtonFormField<String>>(
                find.byType(DropdownButtonFormField<String>).first,
              )
              .initialValue,
          _iron.slug,
        );
        await tester.ensureVisible(find.byKey(const Key('listing-apply')));
        await tester.tap(find.byKey(const Key('listing-apply')));
        await tester.pumpAndSettle();
        expect(find.text(ironLabel), findsOneWidget);
        expect(pages.queries.last.category, _iron.id);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
