import 'package:darmalton_pharmacy/src/presentation/v2/campaign.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/hero_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('long press on small indicators pauses and resumes rotation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final campaigns = List.generate(
      3,
      (i) => (
        V2CampaignData(
          artwork: 'assets/home/v2/catalogue.webp',
          title: 'Campaign ${i + 1}',
          cta: 'Explore',
        ),
        null as VoidCallback?,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: V2HeroCarousel(campaigns: campaigns)),
      ),
    );
    expect(find.byKey(const Key('home-hero-pause')), findsNothing);
    await tester.longPress(find.byKey(const Key('home-hero-indicators')));
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Campaign 1'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('home-hero-indicators')));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Campaign 2'), findsOneWidget);
  });

  testWidgets('physical left indicator selects first slide in RTL', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final campaigns = List.generate(
      3,
      (i) => (
        V2CampaignData(
          artwork: 'assets/home/v2/catalogue.webp',
          title: 'Campaign ${i + 1}',
          cta: 'Explore',
        ),
        null as VoidCallback?,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: V2HeroCarousel(campaigns: campaigns)),
        ),
      ),
    );
    await tester.drag(
      find.byKey(const Key('home-hero-pages')),
      const Offset(300, 0),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Campaign 2'), findsOneWidget);
    final firstIndicator = find.bySemanticsLabel('1 / 3');
    await tester.tap(firstIndicator);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Campaign 1'), findsOneWidget);
  });

  testWidgets('offscreen hero pauses and resumes a full interval', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final campaigns = List.generate(
      3,
      (i) => (
        V2CampaignData(
          artwork: 'assets/home/v2/catalogue.webp',
          title: 'Campaign ${i + 1}',
          cta: 'Explore',
        ),
        null as VoidCallback?,
      ),
    );
    Widget app(bool visible) => MaterialApp(
      home: Scaffold(
        body: V2HeroCarousel(campaigns: campaigns, visible: visible),
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Campaign 1'), findsOneWidget);
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Campaign 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Campaign 2'), findsOneWidget);
  });

  testWidgets('three-slide Home hero advances, swipes and pauses off route', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final campaigns = List.generate(
      3,
      (i) => (
        V2CampaignData(
          artwork: 'assets/home/v2/catalogue.webp',
          title: 'Campaign ${i + 1}',
          cta: 'Explore',
        ),
        null as VoidCallback?,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: V2HeroCarousel(campaigns: campaigns)),
      ),
    );
    expect(find.text('Campaign 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Campaign 2'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('home-hero-pages')),
      const Offset(-320, 0),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Campaign 3'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 7));
    expect(tester.takeException(), isNull);
  });
}
