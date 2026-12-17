import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/published_content.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/features/home/stitch_discovery.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'v2_home_screen_test.dart' as harness;

const capture = String.fromEnvironment('STITCH_HOME_CAPTURE');
const boundary = ValueKey('stitch-home-golden');

class _Settings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'fa');
}

// Visual-only data. Never compiled into the app or written to Django.
List<Medicine> fixture(String section, List<(String, String, bool)> rows) =>
    rows.indexed
        .map(
          (r) => Medicine.fromJson({
            'id': 'fixture-$section-${r.$1}',
            'brand_name': 'Visual fixture',
            'brand_name_dari': r.$2.$1,
            'price': r.$2.$2,
            'available_quantity': 6,
            'prescription_required': r.$2.$3,
            'dispensing_status': r.$2.$3 ? 'prescription' : 'non_prescription',
          }),
        )
        .toList();

final featured = fixture('featured', [
  ('ویتامین D3 ۱۰۰۰', '360', false), ('مرطوب‌کننده پوست', '580', false),
  ('دستگاه قند خون', '1750', false),
  ('امگا ۳ پلاس', '590', false),
  ('فشارسنج دیجیتال', '2420', false),
  // The old Home assigns six items to the first shelf. The sixth item helps
  // expose that discrepancy while keeping the first eleven products identical.
]);
final popular = fixture('popular', [
  ('پراستامول ۵۰۰', '85', false),
  ('اموکسی‌سیلین ۵۰۰', '140', true),
  ('ست مراقبت طفل', '540', false),
  ('کیف کمک اولیه', '780', false),
  ('شربت سرفه گیاهی', '190', false),
  ('ست بهداشت دهان', '220', false),
]);
final wellness = fixture('wellness', [
  ('مولتی‌ویتامین کامل', '640', false),
  ('سرم آبرسان پوست', '580', false),
  ('کپسول امگا ۳ پلاس', '590', false),
  ('ویتامین D3 ۱۰۰۰', '420', false),
]);

void main() {
  setUpAll(() async {
    final font = FontLoader('Vazirmatn');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader(
      'StitchSymbols',
    )..addFont(rootBundle.load('assets/fonts/StitchSymbols.ttf'))).load();
  });
  for (final (width, height) in [
    (390, 884),
    (390, 1800),
    if (capture.isNotEmpty) ...[(360, 884), (430, 884)],
  ]) {
    testWidgets('Stitch homepage at $width × $height', (tester) async {
      DariStrings.configure('fa');
      await tester.binding.setSurfaceSize(
        Size(width.toDouble(), height.toDouble()),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(harness.Guest.new),
            cartProvider.overrideWith(harness.EmptyCart.new),
            appSettingsProvider.overrideWith(_Settings.new),
            homeFeedProvider.overrideWith(
              () => harness.Feed(
                HomeFeedState(
                  items: [
                    ...featured,
                    ...popular,
                    ...fixture('budget', [('تست قند خون', '350', false)]),
                  ],
                ),
              ),
            ),
            homeWellnessPreviewProvider.overrideWith((_, _) async => wellness),
            homeRecentProductsProvider.overrideWith((_) async => []),
            homeOffersProvider.overrideWith((_) async => []),
            promotionalBannersProvider.overrideWith((_) => Stream.value([])),
            featuredPacksProvider.overrideWith((_) async => {}),
            publishedNoticesProvider.overrideWith((_) async => []),
          ],
          child: MaterialApp(
            theme: buildV2Theme(),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (_, child) =>
                RepaintBoundary(key: boundary, child: child!),
            home: const V2HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final context = tester.element(find.byType(V2HomeScreen));
        await Future.wait([
          for (final asset in [
            'wordmark',
            'home-care-board',
            'family-banner',
            ...stitchDepartments.map((d) => d.$2),
            'cat-first-aid',
            'cat-oral',
          ])
            precacheImage(AssetImage('assets/stitch/$asset.webp'), context),
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final search = tester.getRect(
        find.byKey(const Key('stitch-home-search')),
      );
      final wordmark = tester.getRect(find.byKey(const Key('home-wordmark')));
      expect(search.width, (width > 390 ? 390 : width) - 28);
      expect(search.center.dx, width / 2);
      expect(wordmark.width, greaterThan(50));
      final name = height == 884 ? '${width}x$height' : 'full';
      if (capture.isEmpty) {
        await expectLater(
          find.byKey(boundary),
          matchesGoldenFile('goldens/stitch-home-$name.png'),
        );
      } else {
        final metrics = <String, Object>{};
        for (final (key, finder) in <(String, Finder)>[
          ('header', find.byType(AppBar)),
          (
            'search',
            find.byKey(const Key('stitch-home-search')).evaluate().isNotEmpty
                ? find.byKey(const Key('stitch-home-search'))
                : find.byKey(const Key('home-search')),
          ),
          (
            'hero',
            find.byKey(const Key('stitch-hero-stage')).evaluate().isNotEmpty
                ? find.byKey(const Key('stitch-hero-stage'))
                : find.byType(EditorialHero),
          ),
          ('categories', find.byType(DepartmentPhotos)),
          ('shortcuts', find.byKey(const Key('stitch-home-shortcuts'))),
          (
            'featured',
            find.byKey(const PageStorageKey('home-collection-featured')),
          ),
          ('popular', find.byKey(const Key('stitch-home-popular'))),
          ('prescription', find.byKey(const Key('stitch-home-prescription'))),
          (
            'wellness',
            find.byKey(const PageStorageKey('home-collection-supplements')),
          ),
          ('family', find.byKey(const Key('stitch-home-family'))),
          (
            'economy',
            find.byKey(const PageStorageKey('home-collection-offers')),
          ),
          ('trust', find.byKey(const Key('stitch-home-trust'))),
          ('navigation', find.byType(V2Navigation)),
          (
            'featured-stage',
            find.byKey(const ValueKey('card-image-stage-fixture-featured-0')),
          ),
          (
            'popular-stage',
            find.byKey(const ValueKey('card-image-stage-fixture-popular-1')),
          ),
        ]) {
          if (finder.evaluate().length == 1) {
            final r = tester.getRect(finder);
            metrics[key] = {
              'x': r.left,
              'y': r.top,
              'w': r.width,
              'h': r.height,
            };
          }
        }
        await tester.runAsync(() async {
          final render = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(boundary),
          );
          final image = await render.toImage(pixelRatio: 3);
          try {
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            final dir = await Directory(
              '../tmp/stitch-home',
            ).create(recursive: true);
            await File(
              '${dir.path}/$capture-$name.png',
            ).writeAsBytes(data.buffer.asUint8List());
            await File(
              '${dir.path}/$capture-$name.json',
            ).writeAsString(jsonEncode(metrics));
          } finally {
            image.dispose();
          }
        });
      }
    });
  }
}
