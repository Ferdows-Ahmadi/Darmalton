import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/campaign.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/section.dart';
import 'package:darmalton_pharmacy/src/features/home/home_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final language in ['fa', 'en']) {
    for (final width in [390.0]) {
      testWidgets(
        'consumer shortcuts show five readable touch targets $language $width',
        (tester) async {
          final font = FontLoader('Vazirmatn')
            ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
          await font.load();
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(width, 800));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final categories = [
            Category(
              id: '1',
              slug: 'antibacterial',
              name: 'Antibacterial',
              nameDari: '',
            ),
            Category(
              id: '2',
              slug: 'antibiotic',
              name: 'Antibiotic',
              nameDari: '',
            ),
            Category(
              id: '3',
              slug: 'dietary-supplement',
              name: 'Dietary Supplement',
              nameDari: '',
            ),
            Category(
              id: '4',
              slug: 'iron-supplement',
              name: 'Iron  Supplement',
              nameDari: '',
            ),
            Category(
              id: '5',
              slug: 'kidney-stones',
              name: 'Kidney stones',
              nameDari: '',
            ),
            Category(id: '6', slug: 'vitamins', name: 'Vitamins', nameDari: ''),
          ];
          await tester.pumpWidget(
            MaterialApp(
              theme: buildV2Theme(),
              home: Directionality(
                textDirection: language == 'fa'
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                child: Scaffold(
                  body: V2CategoryShortcuts(categories: categories),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final shortcuts = find.byType(V2CategoryShortcuts);
          final cells = find.descendant(
            of: shortcuts,
            matching: find.byType(InkWell),
          );
          expect(cells, findsNWidgets(2));
          final labels = [
            DariStrings.t('دواها', 'Medicines'),
            DariStrings.t('ویتامین‌ها', 'Vitamins'),
          ];
          for (final label in labels) {
            final cell = tester.getRect(
              find
                  .ancestor(
                    of: find.text(label),
                    matching: find.byType(InkWell),
                  )
                  .first,
            );
            expect(cell.left, greaterThanOrEqualTo(14));
            expect(cell.right, lessThanOrEqualTo(width - 13.9));
            expect(cell.height, greaterThanOrEqualTo(48));
            expect(cell.width, greaterThanOrEqualTo(48));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final rtl in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Home grids wrap after exactly three cards $rtl $width', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final items = List.generate(
          5,
          (i) => Medicine.fromJson({
            'id': 'medicine-$i',
            'brand_name': 'Medicine $i',
            'strength': '5 mg',
            'pack_size': '20 tablets',
            'price': '60.00',
            'available_quantity': 10,
          }),
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildV2Theme(),
              home: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: V2MedicineGrid(items: items),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final rects = [
          for (final item in items)
            tester.getRect(find.byKey(ValueKey(item.id))),
        ];
        for (final rect in rects) {
          expect(rect.width, closeTo((width - 44) / 3, .01));
          expect(rect.left, greaterThanOrEqualTo(13.99));
          expect(rect.right, lessThanOrEqualTo(width - 13.99));
        }
        expect(rects.take(3).map((r) => r.top).toSet(), {rects.first.top});
        expect(
          rects[3].top,
          closeTo(rects.first.bottom + V2MedicineGrid.gap, .01),
        );
        expect(rects[3].left, closeTo(rects.first.left, .01));
        expect(
          rtl ? rects.first.right : rects.first.left,
          closeTo(rtl ? width - 14 : 14, .01),
        );
        for (final item in items) {
          final action = tester.getSize(
            find.byKey(ValueKey('product-card-open-${item.id}')),
          );
          expect(action.shortestSide, greaterThanOrEqualTo(44));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('Home SKU metadata uses localized strength and pack units', () {
    final tablet = Medicine.fromJson({
      'id': 'med-0058',
      'brand_name': 'Amlodipin',
      'strength': '5 mg',
      'dosage_form': {'name': 'Tablet', 'name_dari': 'قرص'},
      'pack_size': '20 tablets',
    });
    expect(homeVariantMetadata(tablet, 'fa'), '۵ میلی‌گرام · ۲۰ قرص');
    expect(homeVariantMetadata(tablet, 'en'), '5 mg · 20 tablets');
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('first Home rail fits real text at $width and $scale', (
        tester,
      ) async {
        DariStrings.configure('fa');
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final medicine = Medicine.fromJson({
          'id': 'one',
          'brand_name': 'Amlodipin',
          'brand_name_dari': 'املو',
          'strength': '5mg',
          'dosage_form': {'name': 'Tablet', 'name_dari': 'قرص'},
          'pack_size': '20 tablets',
          'price': '60.00',
          'available_quantity': 10,
        });
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildV2Theme(),
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 800),
                  textScaler: TextScaler.linear(scale),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Scaffold(
                    body: V2ProductRail(items: [medicine, medicine, medicine]),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final language in ['fa', 'en']) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'prescription banner keeps copy bounded $language $width $scale',
          (tester) async {
            DariStrings.configure(language);
            addTearDown(() => DariStrings.configure('fa'));
            await tester.binding.setSurfaceSize(Size(width, 800));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            await tester.pumpWidget(
              MaterialApp(
                theme: buildV2Theme(),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 800),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Directionality(
                    textDirection: language == 'fa'
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: Scaffold(
                      body: V2Campaign(
                        homePrescription: true,
                        data: V2CampaignData(
                          artwork: 'assets/stitch/home-prescription.webp',
                          title: DariStrings.t(
                            'نسخه دارید؟',
                            'Have a prescription?',
                          ),
                          subtitle: DariStrings.t(
                            'نسخهٔ خود را برای بررسی فارمسست بفرستید.',
                            'Send your prescription for pharmacist review.',
                          ),
                          cta: DariStrings.t(
                            'ارسال نسخه',
                            'Upload prescription',
                          ),
                        ),
                        onTap: () {},
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final banner = tester.getRect(find.byType(V2Campaign));
            final title = tester.getRect(
              find.text(DariStrings.t('نسخه دارید؟', 'Have a prescription?')),
            );
            final cta = tester.getRect(
              find.text(DariStrings.t('ارسال نسخه', 'Upload prescription')),
            );
            if (language == 'en') {
              expect(title.center.dx, lessThan(banner.center.dx));
              expect(cta.center.dx, lessThan(banner.center.dx));
            } else {
              expect(title.center.dx, greaterThan(banner.center.dx));
              expect(cta.center.dx, greaterThan(banner.center.dx));
            }
          },
        );
      }
    }
  }

  test(
    'Home base price follows the server representative id or a known member',
    () {
      final family = Medicine.fromJson({
        'id': 'representative',
        'brand_name': 'Amoxicillin + clavulanate',
        'family_code': 'family-05e68a3a90659efb',
        'family_variants': [
          {
            'id': 'higher',
            'sku': 'MED-0009',
            'brand_name': 'Amoxicillin + clavulanate',
            'strength': '625 mg',
            'pack_size': '6 tablets',
            'price': '100.00',
          },
          {
            'id': 'approved',
            'sku': 'MED-0008',
            'brand_name': 'Amoxicillin + clavulanate',
            'strength': '375 mg',
            'pack_size': '6 tablets',
            'price': '80.00',
          },
        ],
      });
      final chosen = homeCatalogueBaseVariant(family);
      expect(chosen.sku, 'MED-0008');
      expect(chosen.price, '80.00');
      final unapproved = Medicine.fromJson({
        ...family.toJson(),
        'id': 'approved',
        'family_code': 'unapproved-family',
      });
      expect(homeCatalogueBaseVariant(unapproved).sku, 'MED-0008');
    },
  );

  testWidgets('Home display SKU opens the same detail variant', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final family = Medicine.fromJson({
      'id': 'representative',
      'brand_name': 'Amoxicillin + clavulanate',
      'family_code': 'family-05e68a3a90659efb',
      'family_variants': [
        {
          'id': 'higher',
          'sku': 'MED-0009',
          'brand_name': 'Amoxicillin + clavulanate',
          'strength': '625 mg',
          'pack_size': '6 tablets',
          'price': '100.00',
        },
        {
          'id': 'approved',
          'sku': 'MED-0008',
          'brand_name': 'Amoxicillin + clavulanate',
          'strength': '375 mg',
          'pack_size': '6 tablets',
          'price': '80.00',
        },
      ],
    });
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: SizedBox(
              width: 130,
              height: 400,
              child: V2ProductCard(medicine: family),
            ),
          ),
        ),
        GoRoute(
          path: '/medicines/:id',
          builder: (_, state) =>
              Scaffold(body: Text('detail ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(theme: buildV2Theme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-add-approved')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('card-image-stage-approved')));
    await tester.pumpAndSettle();
    expect(find.text('detail approved'), findsOneWidget);
    expect(find.text('detail higher'), findsNothing);
  });

  for (final rtl in [false, true]) {
    testWidgets('single recent card and campaign stay at locale start: $rtl', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final m = Medicine.fromJson({
        'id': 'one',
        'brand_name': 'Amlodipin',
        'strength': '5mg',
        'pack_size': '20 tablets',
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildV2Theme(),
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Scaffold(
                body: Column(
                  children: [
                    V2Campaign(
                      data: const V2CampaignData(
                        artwork: 'assets/stitch/home-care.webp',
                        title: 'Campaign',
                        cta: 'Explore',
                      ),
                      onTap: () {},
                    ),
                    V2ProductRail(items: [m]),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(find.byType(V2ProductCard));
      expect(card.width, closeTo((390 - 44) / 3, .01));
      expect(rtl ? card.right : card.left, rtl ? 376 : 14);
      final title = tester.getRect(find.text('Campaign'));
      expect(rtl ? title.right : title.left, rtl ? 374 : 16);
      final metadata = tester.widget<Text>(
        find.text(homeVariantMetadata(m, 'en')),
      );
      expect(metadata.textAlign ?? TextAlign.start, TextAlign.start);
      // English quantities must read left to right in either physical layout.
      expect(metadata.textDirection, TextDirection.ltr);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('product loading has card geometry and no per-card spinner', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildV2Theme(),
        home: const Scaffold(body: V2ProductSkeleton()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester.getSize(find.byType(V2ProductSkeleton)).height,
      greaterThan(155),
    );
    expect(tester.takeException(), isNull);
  });
  for (final language in ['fa', 'en']) {
    for (final width in [320.0, 390.0, 427.0]) {
      for (final scale in [1.0, 1.6]) {
        for (final live in [true, false]) {
          testWidgets(
            'V2 cards campaign header $language ${width}dp text $scale live $live',
            (tester) async {
              DariStrings.configure(language);
              addTearDown(() => DariStrings.configure('fa'));
              await tester.binding.setSurfaceSize(Size(width, 1000));
              addTearDown(() => tester.binding.setSurfaceSize(null));
              final m = Medicine.fromJson({
                'id': 'long',
                'brand_name':
                    'Long medicine name with a specific pack and strength',
                'brand_name_dari':
                    'نام بسیار طولانی محصول صحی و بسته انتخاب شده برای بررسی',
                'strength': '1000 mg',
                'pack_size': '60 tablets',
                'price': '12345.00',
                'available_quantity': 2,
              });
              await tester.pumpWidget(
                ProviderScope(
                  child: MaterialApp(
                    theme: buildV2Theme(),
                    home: MediaQuery(
                      data: MediaQueryData(
                        size: Size(width, 1000),
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: Directionality(
                        textDirection: language == 'fa'
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: Scaffold(
                          appBar: const V2CustomerTopBar(),
                          body: SingleChildScrollView(
                            child: Column(
                              children: [
                                V2Campaign(
                                  data: V2CampaignData(
                                    artwork: 'assets/stitch/home-care.webp',
                                    title: DariStrings.t(
                                      'دوا و مراقبت، در یک‌جا',
                                      'Medicine & care, in one place',
                                    ),
                                    subtitle: 'Explore the catalogue',
                                    cta: DariStrings.t('خرید کنید', 'Shop now'),
                                  ),
                                  onTap: () {},
                                ),
                                V2ProductRail(items: [m, m, m], live: live),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  }
}
