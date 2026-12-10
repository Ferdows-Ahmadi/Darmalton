import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/review/completion_product_card.dart';
import 'package:flutter/material.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Favorites extends FavoritesController {
  @override
  Future<Set<String>> build() async => {};
}

Medicine _medicine(int index) => Medicine.fromJson({
  'id': 'sku-$index',
  'brand_name': 'Long authoritative medicine name $index',
  'brand_name_dari': 'نام کامل و اصلی دارو $index',
  'strength': '375mg',
  'pack_size': '6 tablets',
  'dosage_form': {'name': 'Tablet', 'name_dari': 'قرص'},
  'price': '112.00',
  'available_quantity': index == 2 ? 0 : 10,
  'prescription_required': index != 0,
});

void main() {
  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'exact SKU, independent 44dp action and 3 columns $language $scale',
        (tester) async {
          tester.view.physicalSize = const Size(411, 920);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          Medicine? opened, action;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [favoritesProvider.overrideWith(_Favorites.new)],
              child: MaterialApp(
                theme: buildV2Theme(),
                locale: Locale(language),
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                supportedLocales: const [Locale('en'), Locale('fa')],
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: CompletionProductGrid(
                        items: [for (var i = 0; i < 3; i++) _medicine(i)],
                        onOpen: (m) => opened = m,
                        onAction: (m) => action = m,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final cards = tester.widgetList<V2ProductCard>(
            find.byType(V2ProductCard),
          );
          expect(cards.length, 3);
          final bounds = cards
              .map((w) => tester.getRect(find.byWidget(w)))
              .toList();
          expect(bounds.map((rect) => rect.top).toSet().length, 1);
          expect(bounds.map((rect) => rect.height).toSet().length, 1);
          expect(bounds.first.width, closeTo((411 - 48) / 3, .01));
          final button = find.byTooltip('Add to cart');
          final rx = find.byTooltip(
            language == 'en' ? 'View prescription flow' : 'مشاهده روند نسخه',
          );
          expect(rx, findsOneWidget);
          expect(tester.getSize(rx).width, greaterThanOrEqualTo(44));
          await tester.tap(rx);
          await tester.pump();
          expect(action?.id, 'sku-1');
          expect(action?.prescriptionRequired, isTrue);
          expect(opened, isNull);
          final unavailable = find.byTooltip(
            language == 'en' ? 'View product details' : 'مشاهده جزئیات محصول',
          );
          await tester.ensureVisible(unavailable);
          await tester.tap(unavailable);
          await tester.pump();
          expect(opened?.id, 'sku-2');
          expect(action?.id, 'sku-1');
          final name = find.text(
            language == 'en'
                ? 'Long authoritative medicine name 0'
                : 'نام کامل و اصلی دارو 0',
          );
          await tester.tap(name);
          await tester.pump();
          expect(opened?.id, 'sku-0');
          expect(tester.takeException(), isNull);
          if (language == 'en') expect(button, findsOneWidget);
        },
      );
    }
  }
}
