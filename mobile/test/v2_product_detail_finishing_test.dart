import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/product_detail_repository.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_detail_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'v2_product_detail_test.dart' as fixture;

void main() {
  testWidgets(
    'detail keeps the header and action dock inside changing system insets',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(top: 42, bottom: 34);
      addTearDown(tester.view.reset);
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      await tester.pumpWidget(
        fixture.harness(
          () async => ProductDetailData(fixture.family(), live: true),
          fixture.CartSpy(),
        ),
      );
      await tester.pumpAndSettle();
      final scroll = find.byKey(const PageStorageKey('detail-a'));
      final header = find.byType(V2DetailBackButton);
      expect(tester.getRect(header).top, greaterThanOrEqualTo(42));
      expect(
        tester.getRect(scroll).top,
        greaterThanOrEqualTo(tester.getRect(header).bottom),
      );
      expect(tester.widget<ListView>(scroll).clipBehavior, Clip.hardEdge);
      final dock = find.byKey(const Key('detail-action-dock'));
      expect(tester.getRect(scroll).bottom, tester.getRect(dock).top);
      expect(tester.getRect(dock).bottom, 844 - 34);
      expect(
        tester.getRect(find.byType(V2ProductGallery)).top,
        tester.getRect(scroll).top + 8,
      );
      tester.view.padding = const FakeViewPadding(top: 42, bottom: 58);
      await tester.pumpAndSettle();
      expect(tester.getRect(scroll).bottom, tester.getRect(dock).top);
      expect(tester.getRect(dock).bottom, 844 - 58);
      await tester.drag(scroll, const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(tester.getRect(header).top, greaterThanOrEqualTo(42));
      expect(tester.getRect(scroll).bottom, tester.getRect(dock).top);
      expect(tester.getRect(dock).bottom, 786);
      expect(
        find.byKey(const Key('detail-purchase')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'absent Dari clinical translation requires explicit original reveal',
    (tester) async {
      DariStrings.configure('fa');
      final medicine = Medicine.fromJson({
        ...fixture.sku('a'),
        'description': 'Backend original description, unchanged.',
      });
      Widget page(Medicine m) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: V2ProductInformation(medicine: m)),
        ),
      );
      await tester.pumpWidget(page(medicine));
      await tester.pumpAndSettle();
      final description = find.byKey(const ValueKey('detail-info-0'));
      expect(find.text('محتوای دری برای این بخش موجود نیست.'), findsNothing);
      await tester.tap(description);
      await tester.pumpAndSettle();
      expect(find.text('محتوای دری برای این بخش موجود نیست.'), findsOneWidget);
      expect(find.text(medicine.description), findsNothing);
      await tester.tap(find.byKey(const Key('detail-show-original')));
      await tester.pumpAndSettle();
      expect(find.text(medicine.description), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('detail-info-2')));
      await tester.pumpAndSettle();
      expect(find.text('محتوای دری برای این بخش موجود نیست.'), findsOneWidget);
      expect(find.text(medicine.storageInstructions), findsNothing);
      await tester.tap(find.byKey(const Key('detail-show-original')));
      await tester.pumpAndSettle();
      expect(find.text(medicine.storageInstructions), findsOneWidget);
      await tester.pumpWidget(page(Medicine.fromJson(fixture.sku('b'))));
      await tester.pumpAndSettle();
      expect(find.text(medicine.storageInstructions), findsNothing);
      expect(find.byKey(const Key('detail-show-original')), findsNothing);
      await tester.tap(description);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'معلومات اختصاصی این بسته در کاتالوگ موجود نیست. برچسپ بسته را ببینید.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('detail-show-original')), findsNothing);

      await tester.pumpWidget(page(medicine));
      await tester.pumpAndSettle();
      expect(find.text('محتوای دری برای این بخش موجود نیست.'), findsNothing);
      await tester.tap(description);
      await tester.pumpAndSettle();
      expect(find.text('محتوای دری برای این بخش موجود نیست.'), findsOneWidget);
      expect(find.text(medicine.description), findsNothing);
    },
  );

  testWidgets(
    'English original and supplied Dari description remain authoritative',
    (tester) async {
      final medicine = Medicine.fromJson({
        ...fixture.sku('a'),
        'description': 'Exact backend English text.',
        'description_dari': 'متن موجود در منبع',
      });
      for (final language in ['en', 'fa']) {
        DariStrings.configure(language);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: V2ProductInformation(
                key: ValueKey(language),
                medicine: medicine,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('detail-info-0')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            language == 'en' ? medicine.description : medicine.descriptionDari,
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('detail-show-original')), findsNothing);
      }
      DariStrings.configure('fa');
    },
  );
}
