import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/campaign.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/section.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/bidi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    await tester.pumpAndSettle();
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
                          appBar: V2TopBar(
                            onMenu: () {},
                            onAddress: () {},
                            onNotifications: () {},
                            addressLabel: 'Choose address',
                          ),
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
