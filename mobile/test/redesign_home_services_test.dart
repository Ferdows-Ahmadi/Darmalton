import 'dart:io';
import 'dart:ui' as ui;
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/healthcare_home.dart';
import 'package:darmalton_pharmacy/src/features/home/home_composition.dart';
import 'package:darmalton_pharmacy/src/features/home/home_discovery.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });
  for (final language in ['en', 'fa']) {
    testWidgets(
      'Hero, search, three pharmacy services and seasonal navigation work in $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(370, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final capture = GlobalKey();
        const targets = [
          '/prescription',
          '/settings/help',
          '/orders',
          '/categories',
          '/search',
        ];
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: RepaintBoundary(
                  key: capture,
                  child: ColoredBox(
                    color: const Color(0xfff1f7f9),
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: HealthcareHero(),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: HomeDiscoverySearch(),
                        ),
                        const HealthcareServices(),
                        HomeDiscoveryHeading(
                          DariStrings.t(
                            'خرید بر اساس دسته',
                            'Shop by category',
                          ),
                          onAll: () {},
                        ),
                        const V2CategoryShortcuts(
                          categories: [
                            Category(
                              id: 'a',
                              name: 'Antibiotic',
                              nameDari: 'آنتی‌بیوتیک',
                              slug: 'antibiotic',
                            ),
                            Category(
                              id: 'b',
                              name: 'Dietary Supplement',
                              nameDari: 'مکمل‌های غذایی',
                              slug: 'dietary-supplement',
                            ),
                            Category(
                              id: 'c',
                              name: 'Pain relief',
                              nameDari: 'تسکین درد',
                              slug: 'pain-relief',
                            ),
                            Category(
                              id: 'd',
                              name: 'Heart health',
                              nameDari: 'صحت قلب',
                              slug: 'calcium-channel-blockers-ccbs',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const SeasonalHealthcare(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            for (final target in targets)
              GoRoute(
                path: target,
                builder: (_, _) => Scaffold(body: Text('destination $target')),
              ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('fa')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildV2Theme(),
          ),
        );
        await tester.pumpAndSettle();
        final look = Platform.environment['DARMALTON_WIDGET_PREVIEW_DIR'];
        if (look != null) {
          await tester.runAsync(() async {
            final context = capture.currentContext!;
            await Future.wait([
              for (final art in [
                'fidelity-capsule',
                'rx',
                'track',
                'support',
                'category-medicine',
                'category-vitamins',
                'category-pain',
                'category-heart',
                'fidelity-winter',
              ])
                precacheImage(AssetImage('assets/redesign/$art.webp'), context),
            ]);
          });
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            final boundary =
                capture.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(look).create(recursive: true);
            await File(
              '$look/$language-home-module.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        for (final target in targets) {
          final control = switch (target) {
            '/search' => find.byType(HomeDiscoverySearch),
            '/categories' => find.byType(SeasonalHealthcare),
            _ => find.byKey(ValueKey('service-$target')),
          };
          await tester.ensureVisible(control);
          await tester.tap(control);
          await tester.pumpAndSettle();
          expect(find.text('destination $target'), findsOneWidget);
          router.pop();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
