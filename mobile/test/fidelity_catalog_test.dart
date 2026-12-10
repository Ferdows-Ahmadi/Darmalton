import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/categories_repository.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_detail_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'v2_categories_test.dart' as directory;

Medicine pack(String id, {bool zinc = false, bool known = true}) =>
    Medicine.fromJson({
      'id': id,
      'sku': id,
      'brand_name': zinc ? 'Zinc Picolinate' : 'Nexum IV',
      'strength': zinc
          ? 'Vitamin C 100 mg / 1 Capsule(s)'
          : known
          ? '40mg'
          : '',
      'pack_size': zinc ? '60 Capsule(s)' : '1 vial',
      'retail': {
        'name': {'en': zinc ? 'Zinc Picolinate' : 'Nexum IV'},
        'strength': {
          'en': zinc
              ? 'Zinc 15 mg / 1 capsule'
              : known
              ? '40 mg'
              : '',
          'fa': zinc
              ? 'زینک ۱۵ ملی‌گرام / ۱ کپسول'
              : known
              ? '۴۰ ملی‌گرام'
              : '',
        },
        'pack': {
          'en': zinc ? '60 capsules' : '1 vial',
          'fa': zinc ? '۶۰ کپسول' : '۱ ویال',
        },
        'form': {'en': zinc ? 'Capsule' : 'Injection'},
        'variant_label': {
          'en': known
              ? '40 mg · Injection · 1 vial'
              : 'Strength unverified · Injection · 1 vial',
          'fa': known
              ? '۴۰ ملی‌گرام · تزریق · ۱ ویال'
              : 'مقدار دوا تأیید نشده · تزریق · ۱ ویال',
        },
        'image_kind': 'fallback',
      },
    });
void main() {
  test(
    'retail zinc identity is preferred to imported first component in both scripts',
    () {
      final row = pack('TEST-DSLD-23720', zinc: true);
      expect(
        homeVariantMetadata(row, 'en'),
        'Zinc 15 mg / 1 capsule · 60 capsules',
      );
      expect(
        homeVariantMetadata(row, 'fa'),
        'زینک ۱۵ ملی‌گرام / ۱ کپسول · ۶۰ کپسول',
      );
      expect(row.strength, contains('Vitamin C 100 mg'));
    },
  );
  for (final lang in ['en', 'fa']) {
    testWidgets('unknown Nexum vial retains explicit review in $lang', (
      tester,
    ) async {
      DariStrings.configure(lang);
      addTearDown(() => DariStrings.configure('fa'));
      final first = pack('MED-0037'), second = pack('MED-0038', known: false);
      final family = Medicine.fromJson({
        ...first.toJson(),
        'family_variants': [first.toJson(), second.toJson()],
      });
      String? chosen;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: V2VariantSelector(
              family: family,
              selected: first,
              onSelected: (x) => chosen = x.sku,
            ),
          ),
        ),
      );
      expect(
        find.textContaining(
          lang == 'en' ? 'Strength unverified' : 'مقدار دوا تأیید نشده',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('variant-MED-0038')));
      expect(chosen, 'MED-0038');
    });
  }
  testWidgets(
    'directory exposes only available prescription departments and preserves taxonomy search',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final router = directory.routes();
      addTearDown(router.dispose);
      const cats = [
        Category(
          id: 'antibiotic',
          slug: 'antibiotic',
          name: 'Antibiotics',
          nameDari: 'آنتی‌بیوتیک‌ها',
        ),
        Category(
          id: 'diet',
          slug: 'dietary-supplement',
          name: 'Dietary supplements',
          nameDari: 'مکمل‌ها',
        ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directoryDispensingAvailability.overrideWith(
              (ref, needRx) async => needRx,
            ),
          ],
          child: directory.app(router, () async => cats),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('directory-rx-department')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('directory-otc-department')),
        findsNothing,
      );
      await tester.enterText(
        find.byKey(const Key('categories-search')),
        'Antibiotics',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('category-antibiotic')), findsOneWidget);
    },
  );
}
