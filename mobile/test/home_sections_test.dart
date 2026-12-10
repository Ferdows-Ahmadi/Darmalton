import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_category_presentation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Medicine product(String id, String category, String image) =>
    Medicine.fromJson({
      'id': id,
      'brand_name': 'Dietary supplement in name only',
      'category': {'slug': category},
      'image_url': image,
    });

void main() {
  test(
    'concise aliases keep real catalogue classifications distinguishable',
    () {
      Category category(String slug) =>
          Category(id: 'id-$slug', name: 'Raw $slug', nameDari: '', slug: slug);
      final slugs = [
        'antibacterial',
        'antibiotic',
        'iron-supplement',
        'iron-supplements',
        'herbal-and-nutracatical-dietary-suppelments',
        'nutrition-and-dietary-supplements',
        'netritional-and-mineral-suppelment-tonics',
      ];
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      expect(slugs.map((s) => homeCategoryLabel(category(s))), [
        'Antibacterial',
        'Antibiotics',
        'Iron supplement',
        'Iron supplements',
        'Herbal supplements',
        'Nutritional supplements',
        'Nutritional and mineral tonics',
      ]);
      DariStrings.configure('fa');
      final labels = slugs.map((s) => homeCategoryLabel(category(s))).toList();
      expect(labels.toSet().length, slugs.length);
      expect(labels[4], 'مکمل‌های گیاهی');
      expect(labels[5], 'مکمل‌های تغذیه‌ای');
      expect(homeCategoryLabel(category('unknown')), 'Raw unknown');
    },
  );
  test('Home discovery uses backend categories and genuine image paths', () {
    final rows = [
      product('dietary', 'dietary-supplement', 'https://api.test/photo.webp'),
      product('nutrition', 'nutrition-and-dietary-supplements', '/photo.webp'),
      product('unknown', '', '/photo.webp'),
      product('missing', 'dietary-supplement', ''),
      product(
        'fallback',
        'dietary-supplement',
        '/static/medicine-fallback.svg',
      ),
    ];
    expect(
      homeCategoryProducts(rows, homeSupplementCategories).map((m) => m.id),
      ['dietary', 'nutrition'],
    );
    expect(homeCategoryProducts(rows, homeIronCategories), isEmpty);
  });

  test('Home image eligibility follows only the exact displayed SKU', () {
    final family = Medicine.fromJson({
      'id': '625',
      'brand_name': 'Amoxicillin + clavulanate',
      'family_code': 'family-05e68a3a90659efb',
      'image_url': '/625mg.webp',
      'family_variants': [
        {
          'id': '625',
          'brand_name': 'Amoxicillin',
          'sku': 'MED-0009',
          'image_url': '/625mg.webp',
        },
        {
          'id': '375',
          'brand_name': 'Amoxicillin',
          'sku': 'MED-0008',
          'image_url': '/static/medicine-fallback.svg',
        },
      ],
    });
    expect(homeHasCataloguePhoto(family), isTrue);
    final fallback = Medicine.fromJson({...family.toJson(), 'id': '375'});
    expect(homeHasCataloguePhoto(fallback), isFalse);
  });

  for (final direction in TextDirection.values) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets('Editorial fits $direction $width at $scale', (
          tester,
        ) async {
          DariStrings.configure(direction == TextDirection.ltr ? 'en' : 'fa');
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(width, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Directionality(
                  textDirection: direction,
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: HomeEditorialBanner(
                        artwork: 'assets/home/reset/family_health.png',
                        title: DariStrings.t('سلامت خانواده', 'Family health'),
                        subtitle: DariStrings.t(
                          'مراقبت با راهنمایی فارمسست',
                          'Explore products with pharmacist guidance.',
                        ),
                        onTap: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final image = tester.widget<Image>(find.byType(Image));
          expect(image.alignment, Alignment.centerLeft);
          final banner = tester.getRect(find.byType(InkWell));
          final title = tester.getRect(
            find.text(DariStrings.t('سلامت خانواده', 'Family health')),
          );
          final cta = tester.getRect(
            find.text(DariStrings.t('مشاهده همه', 'Explore')),
          );
          final completeCopy = Rect.fromLTRB(
            title.left,
            title.top,
            title.right,
            cta.bottom + 11,
          );
          expect(completeCopy.center.dy, closeTo(banner.center.dy, 4));
          // Both the bounded text group and its action occupy locale start,
          // not merely glyphs aligned inside the opposite physical half.
          if (direction == TextDirection.ltr) {
            expect(title.center.dx, lessThan(banner.center.dx));
            expect(cta.center.dx, lessThan(banner.center.dx));
          } else {
            expect(title.center.dx, greaterThan(banner.center.dx));
            expect(cta.center.dx, greaterThan(banner.center.dx));
          }
        });
      }
    }
  }
}
