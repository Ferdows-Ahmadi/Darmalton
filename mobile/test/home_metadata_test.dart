import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Medicine sku(String form, String pack, [String strength = '']) =>
    Medicine.fromJson({
      'id': '$form-$pack',
      'brand_name': 'A medicine with a long complete English product name',
      'dosage_form': {'name': form},
      'pack_size': pack,
      'strength': strength,
    });

void main() {
  test(
    'Dari Home translates compound packs and concentration units without losing values',
    () {
      final cases = [
        (
          sku('Suspension', '1suspension', '156.25mg/5ml'),
          '۱۵۶.۲۵ میلی‌گرام/۵ میلی‌لیتر · ۱ سوسپانسیون',
        ),
        (sku('Capsule', '1 pack 30 tablet'), 'کپسول · ۳۰ قرص'),
        (sku('Powder', '1 pack 10 sachet'), 'پودر · ۱۰ ساشه'),
        (sku('Chewable tablet', '1 pack 30 tablet'), 'قرص جویدنی · ۳۰ قرص'),
        (
          sku('Drops', '1 drops', '62.5mg/ml drop'),
          '۶۲.۵ میلی‌گرام/میلی‌لیتر قطره · ۱ قطره',
        ),
        (
          sku('infusion', '100ml bottle / 500mg (0.5% w/v)'),
          'انفیوژن · ۱۰۰ میلی‌لیتر بوتل / ۵۰۰ میلی‌گرام (۰.۵% وزن/حجم)',
        ),
        (sku('Injection', '1 vial', '1  g'), '۱  گرام · آمپول · ۱ ویال'),
      ];
      for (final (medicine, expected) in cases) {
        final original = medicine.toJson();
        final displayed = homeVariantMetadata(medicine, 'fa');
        expect(displayed, expected);
        expect(RegExp(r'[A-Za-z]').hasMatch(displayed), isFalse);
        expect(medicine.toJson(), original);
      }
    },
  );

  test(
    'approved form aliases and singular/plural pack tokens cover the Home vocabulary',
    () {
      for (final form in [
        'Tablet',
        'Capsule',
        'Bottle',
        'Syrup',
        'Suspension',
        'Powder',
        'Pack',
        'Sachet',
      ]) {
        for (final suffix in ['', 's']) {
          final medicine = sku(form, '2 ${form.toLowerCase()}$suffix');
          final text = homeVariantMetadata(medicine, 'fa');
          expect(RegExp(r'[A-Za-z]').hasMatch(text), isFalse);
          expect(text, contains('۲'));
        }
      }
    },
  );

  test(
    'English metadata and supplied Dari form aliases retain their source values',
    () {
      final medicine = sku('Suspension', '1suspension', '156.25mg/5ml');
      expect(
        homeVariantMetadata(medicine, 'en'),
        '156.25 mg/5 ml · 1 suspension',
      );
      final injection = Medicine.fromJson({
        ...sku('Injection', '1 vial').toJson(),
        'dosage_form': {'name': 'Injection', 'name_dari': 'تزریق'},
      });
      expect(homeVariantMetadata(injection, 'fa'), 'تزریق · ۱ ویال');
    },
  );

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets(
        'English reference cards have equal controlled proportions at $width/$scale',
        (tester) async {
          DariStrings.configure('en');
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(width, 800));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final long = sku('Suspension', '1 suspension', '156.25mg/5ml');
          final short = Medicine.fromJson({
            ...long.toJson(),
            'id': 'short',
            'brand_name': 'Short name',
          });
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: buildV2Theme(),
                home: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(
                    body: V2ProductRail(items: [long, short, long]),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final cards = find.byType(V2ProductCard);
          final height = tester.getSize(cards.first).height;
          for (final card in cards.evaluate()) {
            final size = tester.getSize(find.byWidget(card.widget));
            expect(size.height, height);
            // System text enlargement needs more height than the normal
            // compact proportions; image size and row equality remain fixed.
            expect(size.width, closeTo((width - 48) / 3, .01));
          }
          final image = tester.getSize(
            find.byKey(ValueKey('card-image-stage-${short.id}')),
          );
          expect(image.height, closeTo((image.width - 4) * .78, .01));
          expect(image.width, lessThan(tester.getSize(cards.first).width));
          final name = tester.widget<Text>(find.text(long.brandName).first);
          expect(name.maxLines, scale <= 1.25 ? 2 : null);
          expect(name.overflow, scale <= 1.25 ? TextOverflow.ellipsis : null);
        },
      );
    }
  }
}
