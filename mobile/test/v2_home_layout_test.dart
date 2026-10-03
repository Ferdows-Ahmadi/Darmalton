import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/campaign.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/section.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/bidi.dart';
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
        'six complete category shortcuts with readable labels $language $width',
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
          final rail = find.byType(ListView);
          final viewport = tester.getRect(rail);
          final cells = find.descendant(
            of: rail,
            matching: find.byType(InkWell),
          );
          expect(cells, findsNWidgets(6));
          expect(viewport.height, 74);
          for (final cell in cells.evaluate()) {
            final rect = tester.getRect(find.byWidget(cell.widget));
            expect(rect.left, greaterThanOrEqualTo(viewport.left - 0.01));
            expect(rect.right, lessThanOrEqualTo(viewport.right + 0.01));
            expect(rect.width, closeTo((width - 52) / 6, 0.01));
            final labelFinder = find.descendant(
              of: find.byWidget(cell.widget),
              matching: find.byType(Text),
            );
            final text = tester.widget<Text>(labelFinder);
            final labelContext = tester.element(labelFinder);
            final effectiveStyle = DefaultTextStyle.of(
              labelContext,
            ).style.merge(text.style);
            final painter = TextPainter(
              text: TextSpan(text: text.data, style: effectiveStyle),
              textDirection: language == 'fa'
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              maxLines: 2,
              ellipsis: '…',
            )..layout(maxWidth: rect.width);
            final word = TextPainter(
              text: TextSpan(text: 'Supplement', style: effectiveStyle),
              textDirection: TextDirection.ltr,
            )..layout();
            expect(
              painter.didExceedMaxLines,
              isFalse,
              reason:
                  '${text.data} exceeds two lines in ${rect.width}dp; Supplement needs ${word.width}dp',
            );
            word.dispose();
            painter.dispose();
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final rtl in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Home rests on three complete cards $rtl $width', (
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
          }),
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildV2Theme(),
              home: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: Scaffold(
                  body: V2ProductRail(items: items, referenceCompact: true),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final viewport = tester.getRect(find.byType(ListView));
        final visibleCards = find
            .byType(V2ProductCard)
            .evaluate()
            .map((element) => tester.getRect(find.byWidget(element.widget)))
            .where((rect) => rect.overlaps(viewport))
            .toList();
        expect(visibleCards, hasLength(3));
        for (final card in visibleCards) {
          expect(card.left, greaterThanOrEqualTo(viewport.left - 0.01));
          expect(card.right, lessThanOrEqualTo(viewport.right + 0.01));
          expect(card.width, closeTo((width - 48) / 3, 0.01));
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
                    body: V2ProductRail(
                      items: [medicine, medicine, medicine],
                      referenceCompact: true,
                    ),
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
                          artwork:
                              'assets/home/v2/campaign-prescription-demo.jpg',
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

  test('Home base price uses only an approved exact SKU', () {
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
    expect(chosen?.sku, 'MED-0008');
    expect(chosen?.price, '80.00');
    final unapproved = Medicine.fromJson({
      ...family.toJson(),
      'family_code': 'unapproved-family',
    });
    expect(homeCatalogueBaseVariant(unapproved), isNull);
  });

  testWidgets('Home display SKU does not preselect the detail variant', (
    tester,
  ) async {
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
          builder: (_, _) => Scaffold(
            body: SizedBox(
              width: 130,
              height: 156,
              child: V2ProductCard(medicine: family, referenceCompact: true),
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
    await tester.tap(find.byKey(const ValueKey('home-add-representative')));
    await tester.pumpAndSettle();
    expect(find.text('detail representative'), findsOneWidget);
    expect(find.text('detail approved'), findsNothing);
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
                        artwork: 'assets/home/v2/catalogue.webp',
                        title: 'Campaign',
                        cta: 'Explore',
                      ),
                      onTap: () {},
                    ),
                    V2ProductRail(items: [m], compact: false),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(find.byType(V2ProductCard));
      expect(card.width, 174);
      expect(rtl ? card.right : card.left, rtl ? 374 : 16);
      final title = tester.getRect(find.text('Campaign'));
      expect(rtl ? title.right : title.left, rtl ? 374 : 16);
      final metadata = tester.widget<Text>(
        find.text(productMetadata('5mg', '20 tablets')),
      );
      expect(metadata.textAlign, TextAlign.start);
      expect(metadata.textDirection, isNull);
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
      inInclusiveRange(180, 280),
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
                                    artwork: 'assets/home/v2/catalogue.webp',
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
