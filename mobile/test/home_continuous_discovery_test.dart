import 'dart:async';

import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/pricing_session.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_category_presentation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/hero_preload.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/features/home/stitch_discovery.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'v2_home_feed_test.dart' as feed;
import 'v2_home_screen_test.dart' as home;
import 'v2_product_detail_test.dart' as detail;

class _RecentCache extends feed.MemoryCache {
  List<String> history = ['prior'];
  @override
  Future<Medicine?> readProduct(String id) async => feed.product(id);
  @override
  Future<List<String>> readRecentlyViewedIds() async => history;
  @override
  Future<void> writeRecentlyViewedIds(List<String> ids) async {
    history = ids;
  }
}

void main() {
  test(
    'one global pricing revision performs exactly one catalogue retry',
    () async {
      var requests = 0;
      final cache = feed.MemoryCache();
      await cache.writeMedicines([feed.product('stored')]);
      final scope = feed.container(
        feed.Pages((_) async {
          if (requests++ == 0) throw const ApiException('offline');
          return HomePage([feed.product('current')], 1, null);
        }),
        cache,
      );
      final sub = scope.listen(homeFeedProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      expect(scope.read(offlineProvider), isTrue);
      expect(scope.read(homeFeedProvider).requireValue.cached, isTrue);
      scope.read(offlineProvider.notifier).markOnline();
      scope.read(pricingRevisionProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);
      expect(requests, 2);
      expect(
        scope.read(homeFeedProvider).requireValue.items.single.id,
        'current',
      );
    },
  );
  test(
    'Pashto category and pack preserve exact units, numbers and unknown metadata',
    () {
      DariStrings.configure('ps');
      addTearDown(() => DariStrings.configure('fa'));
      expect(
        homeCategoryLabel(
          const Category(
            id: 'test',
            slug: 'skin-care',
            name: 'Skin care',
            nameDari: 'مراقبت پوست',
          ),
        ),
        'د پوستکي پاملرنه',
      );
      expect(
        pashtoPackMetadata('BrandX 12.5mg/5ml · 20 tablets'),
        'BrandX ۱۲.۵ ملي ګرامه/۵ ملي لیتره · ۲۰ ګولۍ',
      );
    },
  );
  test(
    'recent rail follows exact offline visits and restores previous history',
    () async {
      final cache = _RecentCache();
      final scope = ProviderContainer(
        overrides: [localCacheProvider.overrideWithValue(cache)],
      );
      addTearDown(scope.dispose);
      scope.read(offlineProvider.notifier).markOffline();
      final controller = scope.read(recentlyViewedProvider.notifier);
      await controller.remember('new');
      expect(
        (await scope.read(homeRecentProductsProvider.future)).map((m) => m.id),
        ['new', 'prior'],
      );
      await controller.remember('prior');
      expect(
        (await scope.read(homeRecentProductsProvider.future)).map((m) => m.id),
        ['prior', 'new'],
      );
      expect(cache.history, ['prior', 'new']);
    },
  );
  testWidgets('only previously eligible OTC cards can save an offline draft', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final spy = detail.CartSpy();
    final scope = ProviderContainer(
      overrides: [
        localCacheProvider.overrideWithValue(detail.Cache()),
        cartProvider.overrideWith(() => spy),
      ],
    );
    addTearDown(scope.dispose);
    scope.read(offlineProvider.notifier).markOffline();
    final items = [
      for (final (id, status, quantity) in [
        ('otc', 'non_prescription', 4),
        ('rx', 'prescription', 6),
        ('review', 'pending_review', 1),
        ('none', 'non_prescription', 0),
      ])
        Medicine.fromJson(
          Medicine.fromJson({
            ...detail.sku(id, rx: status == 'prescription', stock: quantity),
            'dispensing_status': status,
          }).toCacheJson(),
        ),
    ];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(
          theme: buildV2Theme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                child: V2MedicineGrid(items: items, live: false),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to cart'), findsNothing);
    expect(find.byTooltip('Save to cart'), findsNothing);
    expect(find.textContaining('Last price'), findsWidgets);
    expect(find.byKey(const ValueKey('product-card-open-otc')), findsOneWidget);
    expect(spy.added, isEmpty);
  });
  testWidgets('first home frame paints the decoded local hero, before settle', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final first = warmHomeHero();
      expect(identical(first, warmHomeHero()), isTrue);
      await first;
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EditorialHero())));
    final rendered = tester.widget<RawImage>(
      find
          .descendant(
            of: find.byKey(const Key('editorial-hero')),
            matching: find.byType(RawImage),
          )
          .first,
    );
    expect(rendered.image?.width, 960);
  });

  test(
    'stored pages precede a pending refresh without an offline transition',
    () async {
      final cache = feed.MemoryCache();
      await cache.writeMedicines([feed.product('stored')]);
      final first = Completer<HomePage>();
      final scope = feed.container(feed.Pages((_) => first.future), cache);
      final subscription = scope.listen(homeFeedProvider, (_, _) {});
      addTearDown(subscription.close);
      await Future<void>.delayed(Duration.zero);
      final preview = scope.read(homeFeedProvider).requireValue;
      expect(preview.items.single.id, 'stored');
      expect(preview.checking, isTrue);
      expect(preview.cached, isTrue);
      expect(scope.read(offlineProvider), isFalse);
      first.complete(HomePage([feed.product('verified')], 1, null));
      await Future<void>.delayed(Duration.zero);
      expect(
        scope.read(homeFeedProvider).requireValue.items.single.id,
        'verified',
      );
      expect(scope.read(homeFeedProvider).requireValue.cached, isFalse);
    },
  );

  testWidgets(
    'scroll loads 62 unique products once, persists pages and returns to exact row',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final calls = <int>[];
      final rows = List.generate(62, (i) => feed.product('p$i'));
      final cache = feed.MemoryCache();
      final scope = ProviderContainer(
        overrides: [
          homeRepositoryProvider.overrideWithValue(
            feed.Pages((page) async {
              calls.add(page);
              return HomePage(
                rows.skip((page - 1) * 18).take(18).toList(),
                62,
                page < 4 ? page + 1 : null,
              );
            }),
          ),
          localCacheProvider.overrideWithValue(cache),
          authProvider.overrideWith(home.Guest.new),
          cartProvider.overrideWith(home.EmptyCart.new),
          appSettingsProvider.overrideWith(home.Settings.new),
          homeWellnessPreviewProvider.overrideWith((_, _) async => []),
          homeRecentProductsProvider.overrideWith((_) async => []),
          homeOffersProvider.overrideWith((_) async => []),
          promotionalBannersProvider.overrideWith((_) => Stream.value([])),
        ],
      );
      addTearDown(scope.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const V2HomeScreen()),
          GoRoute(
            path: '/medicines/:id',
            builder: (_, state) =>
                Scaffold(body: Text(state.pathParameters['id']!)),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp.router(
            theme: buildV2Theme(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, [1]);
      final scroll = find
          .descendant(
            of: find.byKey(const PageStorageKey('v2-home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('home-discovery-end')),
        380,
        scrollable: scroll,
      );
      await tester.pumpAndSettle();
      expect(calls, [1, 2, 3, 4]);
      expect(cache.rows.map((m) => m.id), rows.map((m) => m.id));
      final last = find.byKey(const ValueKey('product-card-open-p61'));
      expect(last, findsOneWidget);
      final before = tester.getTopLeft(last);
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(router.canPop(), isTrue);
      router.pop();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(last), before);
      expect(calls, [1, 2, 3, 4]);
      expect(tester.takeException(), isNull);
    },
  );
}
