import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';
import 'package:darmalton_pharmacy/src/features/catalog/search_results_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'promotion_pricing_test.dart' as pricing;
import 'v2_listing_test.dart' as support;

class SavedHistory extends RecentSearchesController {
  @override
  Future<List<String>> build() async => ['MED-0003', 'magnesium'];
}

Medicine offer({bool development = true, bool expired = false}) =>
    Medicine.fromJson({
      'id': 'offer',
      'sku': 'MED-0058',
      'brand_name': 'Amlodipin',
      'brand_name_dari': 'املو',
      'price': '54.00',
      'available_quantity': 8,
      'pricing': {
        ...pricing.priceData(skuId: 'offer', expired: expired),
        'is_development_test': development,
      },
    });

Widget listing(
  Medicine medicine, {
  String language = 'en',
  bool offers = true,
}) => ProviderScope(
  overrides: [recentSearchesProvider.overrideWith(SavedHistory.new)],
  child: support.harness(
    support.Pages((query, page) async {
      expect(query.offers, offers);
      return ListingPage([medicine], 1, null);
    }),
    language: language,
    offers: offers,
  ),
);

void main() {
  for (final language in ['en', 'fa']) {
    testWidgets('Offers recent history appears only on focus $language', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(listing(offer(), language: language));
      await tester.pumpAndSettle();
      expect(find.text('MED-0003'), findsNothing);
      expect(
        find.text(language == 'en' ? 'Offers' : 'تخفیف‌ها'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('offers-development-label')), findsNothing);

      final field = find.byType(TextField).first;
      await tester.tap(field);
      await tester.pumpAndSettle();
      expect(find.text('MED-0003'), findsOneWidget);
      tester.widget<TextField>(field).focusNode!.unfocus();
      await tester.pumpAndSettle();
      expect(find.text('MED-0003'), findsNothing);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SearchResultsScreen)),
      );
      expect(container.read(recentSearchesProvider).value, [
        'MED-0003',
        'magnesium',
      ]);
    });
  }

  testWidgets('Development label requires a live verified test offer', (
    tester,
  ) async {
    for (final medicine in [offer(development: false), offer(expired: true)]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(listing(medicine));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('offers-development-label')), findsNothing);
    }
  });

  testWidgets('Ordinary Search keeps its existing history presentation', (
    tester,
  ) async {
    await tester.pumpWidget(listing(support.item('ordinary'), offers: false));
    await tester.pumpAndSettle();
    expect(find.text('MED-0003'), findsOneWidget);
    expect(find.byKey(const Key('offers-development-label')), findsNothing);
  });
}
