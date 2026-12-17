import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/features/catalog/promotion_carousel.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';

PromotionalBanner banner(int index, {String actionUrl = ''}) =>
    PromotionalBanner(
      id: 'banner-$index',
      title: 'Banner $index',
      titleDari: 'بنر $index',
      imageUrl: 'https://example.test/banner-$index.png',
      altText: 'Promotion $index',
      altTextDari: 'تخفیف $index',
      actionUrl: actionUrl,
      displayOrder: index,
    );

void main() {
  test('banner links accept only routes implemented by the app', () {
    expect(bannerAppLocation('/search?category=vitamins'), isNotNull);
    expect(bannerAppLocation('/medicines/medicine-id'), isNotNull);
    expect(bannerAppLocation('/staff'), isNull);
    expect(bannerAppLocation('//attacker.test/path'), isNull);
    expect(bannerAppLocation('https://attacker.test/path'), isNull);
  });

  test('banner JSON cache round-trip preserves client fields', () {
    final original = banner(1, actionUrl: '/catalogue');
    final cached = PromotionalBanner.fromJson(original.toJson());
    expect(cached.id, original.id);
    expect(cached.imageUrl, original.imageUrl);
    expect(cached.actionUrl, '/catalogue');
    expect(cached.displayOrder, 1);
  });

  test(
    'banner normalization removes unusable images, orders, and caps at ten',
    () {
      final items = [
        ...List.generate(11, (index) => banner(11 - index)),
        const PromotionalBanner(
          id: 'missing-image',
          title: '',
          titleDari: '',
          imageUrl: '',
          altText: '',
          altTextDari: '',
          actionUrl: '',
          displayOrder: 0,
        ),
      ];

      final normalized = normalizePromotionalBanners(items);
      expect(normalized, hasLength(10));
      expect(
        normalized.map((item) => item.displayOrder),
        orderedEquals(List.generate(10, (index) => index + 1)),
      );
    },
  );

  testWidgets('zero banners hides the promotion section', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PromotionCarousel(banners: [])),
    );
    expect(find.byKey(const Key('cms-promotion-carousel')), findsNothing);
  });

  testWidgets('one banner is stable and has no page indicators', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: PromotionCarousel(banners: [banner(1)])),
    );
    await tester.pump();

    expect(find.byKey(const Key('cms-promotion-carousel')), findsOneWidget);
    expect(find.byKey(const Key('banner-dot-0')), findsNothing);
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as CachedNetworkImageProvider;
    expect(provider.url, 'https://example.test/banner-1.png');
    expect(provider.cacheKey, 'cms-banner-banner-1');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('replacing a banner invalidates the previous image', (
    tester,
  ) async {
    for (final revision in ['123', '456']) {
      final item = banner(
        1,
      ).copyWith(imageUrl: 'https://example.test/mobile-image/?v=$revision');
      await tester.pumpWidget(
        MaterialApp(home: PromotionCarousel(banners: [item])),
      );
      await tester.pump();
      final image = tester.widget<Image>(find.byType(Image));
      final provider = image.image as CachedNetworkImageProvider;
      expect(provider.cacheKey, 'cms-banner-banner-1-$revision');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('broken banner reaches a stable retry fallback', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PromotionCarousel(banners: [banner(404)])),
    );
    await tester.pump(const Duration(seconds: 6));

    expect(
      find.byKey(const Key('banner-image-fallback-banner-404')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('banner-image-retry-banner-404')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('banner-image-loading')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('multiple banners are capped at ten and show indicators', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PromotionCarousel(
          banners: List.generate(12, (index) => banner(index)),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('banner-dot-0')), findsOneWidget);
    expect(find.byKey(const Key('banner-dot-9')), findsOneWidget);
    expect(find.byKey(const Key('banner-dot-10')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('four banners can be swiped and update the indicator', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          child: PromotionCarousel(
            banners: List.generate(4, (index) => banner(index)),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel(DariStrings.t('بنر 1 از 4', 'Banner 1 of 4')),
      findsOneWidget,
    );

    await tester.fling(
      find.byKey(const Key('cms-promotion-carousel')),
      const Offset(-600, 0),
      1200,
    );
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.bySemanticsLabel(DariStrings.t('بنر 2 از 4', 'Banner 2 of 4')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
