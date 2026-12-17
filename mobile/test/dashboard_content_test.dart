import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/published_content.dart';
import 'package:darmalton_pharmacy/src/features/settings/settings_info_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class PublicContent implements ApiClient {
  String title = 'New hours';
  bool published = true;
  final paths = <String>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    expect(skipAuthorization, isTrue);
    paths.add(path);
    final results = <Map<String, dynamic>>[];
    if (path == '/cms/banners/') {
      expect(query?['channel'], 'app');
      expect(query?['placement'], 'HOME_HERO');
      if (published) {
        results.add({
          'id': 'banner',
          'title': title,
          'image_url': 'https://public.test/api/v1/cms/banners/banner/image/',
          'mobile_image_url':
              '/api/v1/cms/banners/banner/mobile-image/?v=${paths.length}',
        });
      }
    }
    if (published) {
      switch (path) {
        case '/cms/pages/':
          results.addAll([
            {
              'id': 'about',
              'slug': 'about',
              'title': 'About this pharmacy',
              'body': title,
            },
            {
              'id': 'delivery',
              'slug': 'delivery-policy',
              'title': 'Local delivery policy',
              'body': 'Ask about coverage',
            },
          ]);
        case '/cms/health-articles/':
          results.addAll([
            {
              'id': 'care',
              'slug': 'care',
              'title': 'Community update',
              'body': 'Open on Friday',
              'body_pashto': 'د جمعې په ورځ خلاص دی',
              'author_source': 'Pharmacy team',
            },
            {
              'id': 'hidden',
              'slug': 'hidden',
              'title': 'Draft health post',
              'body': 'Unapproved',
              'status': 'DRAFT',
            },
          ]);
        case '/cms/announcements/':
          results.addAll([
            {
              'id': 'hours',
              'placement': 'HOME',
              'title': title,
              'title_dari': 'ساعات کار',
              'body': 'Open daily',
              'action_label': 'Details',
              'action_url': 'https://external.invalid',
            },
            {
              'id': 'payment',
              'placement': 'CHECKOUT',
              'title': 'Payment',
              'body': 'Check your total',
            },
            {
              'id': 'news',
              'placement': 'GLOBAL',
              'title': 'Global news',
              'body': 'Published',
            },
            {
              'id': 'draft',
              'placement': 'HOME',
              'title': 'Hidden draft',
              'status': 'DRAFT',
            },
          ]);
        case '/cms/featured-medicines/':
          results.addAll([
            {'placement': 'HOME_FEATURED', 'medicine_id': 'b'},
            {'placement': 'HOME_FEATURED', 'medicine_id': 'withdrawn'},
            {'placement': 'HOME_FEATURED', 'medicine_id': 'a'},
            {'placement': 'CATALOGUE_FEATURED', 'medicine_id': 'a'},
          ]);
        case '/medicines/':
          expect(query?['ids'], 'b,withdrawn,a');
          results.addAll([
            {'id': 'a', 'brand_name': 'Pack A', 'price': '41.50'},
            {'id': 'b', 'brand_name': 'Pack B', 'prescription_required': true},
          ]);
      }
    }
    return Response(
      requestOptions: RequestOptions(
        path: path,
        baseUrl: 'https://public.test/api/v1',
      ),
      data: {'results': results} as T,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'About displays public pages and approved health articles only until removed',
    (tester) async {
      final api = PublicContent();
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final scope = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(scope.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: const MaterialApp(
            home: SettingsInfoScreen(kind: SettingsInfoKind.about),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('New hours'), findsOneWidget);
      expect(find.text('Local delivery policy'), findsOneWidget);
      expect(find.text('Draft health post'), findsNothing);
      await tester.tap(find.text('Community update'));
      await tester.pumpAndSettle();
      expect(find.text('Open on Friday'), findsOneWidget);
      expect(find.text('Pharmacy team'), findsOneWidget);
      DariStrings.configure('ps');
      expect(
        scope.read(publishedArticlesProvider).requireValue.single.displayBody,
        'د جمعې په ورځ خلاص دی',
      );
      DariStrings.configure('en');
      api.published = false;
      scope.invalidate(publishedPagesProvider);
      scope.invalidate(publishedArticlesProvider);
      await scope.read(publishedPagesProvider.future);
      await scope.read(publishedArticlesProvider.future);
      await tester.pumpAndSettle();
      expect(find.text('New hours'), findsNothing);
      expect(find.text('Local delivery policy'), findsNothing);
      expect(find.text('Community update'), findsNothing);
    },
  );

  test(
    'app banners reflect edits and clear the cache after unpublishing',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = PublicContent();
      final scope = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(scope.dispose);
      final cache = scope.read(localCacheProvider);
      scope.listen(promotionalBannersProvider, (_, _) {});
      Future<List<PromotionalBanner>> refresh() async {
        if (api.paths.isNotEmpty) scope.invalidate(promotionalBannersProvider);
        await scope.read(promotionalBannersProvider.future);
        await scope.pump();
        return scope.read(promotionalBannersProvider).requireValue;
      }

      final first = (await refresh()).single;
      expect(first.title, 'New hours');
      expect(first.imageUrl, endsWith('/mobile-image/?v=1'));
      api.title = 'Weekend hours';
      final revision = (await refresh()).single;
      expect(revision.title, 'Weekend hours');
      expect(revision.imageUrl, endsWith('/mobile-image/?v=2'));
      expect(
        (await cache.readPromotionalBanners()).single.title,
        'Weekend hours',
      );
      api.published = false;
      expect(await refresh(), isEmpty);
      expect(await cache.readPromotionalBanners(), isEmpty);
    },
  );

  testWidgets(
    'anonymous notices respect placement, edits, unpublished state and safe links',
    (tester) async {
      final api = PublicContent();
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final scope = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(scope.dispose);
      Future<void> show(String place) async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
              home: Scaffold(body: PublishedNotices(placement: place)),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show('HOME');
      expect(find.text('New hours'), findsOneWidget);
      expect(find.text('Details'), findsNothing);
      expect(find.text('Hidden draft'), findsNothing);
      expect(find.text('Payment'), findsNothing);
      expect(find.text('Global news'), findsOneWidget);
      api.title = 'Updated hours';
      scope.invalidate(publishedNoticesProvider);
      await scope.read(publishedNoticesProvider.future);
      await tester.pumpAndSettle();
      expect(find.text('New hours'), findsNothing);
      expect(find.text('Updated hours'), findsOneWidget);
      await show('CHECKOUT');
      expect(find.text('Updated hours'), findsNothing);
      expect(find.text('Payment'), findsOneWidget);
      api.published = false;
      scope.invalidate(publishedNoticesProvider);
      await scope.read(publishedNoticesProvider.future);
      await tester.pumpAndSettle();
      expect(find.text('Payment'), findsNothing);
      expect(find.text('Global news'), findsNothing);
    },
  );

  test(
    'CMS orders exact active packs without duplicating or restoring withdrawn products',
    () async {
      final api = PublicContent();
      final scope = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(scope.dispose);
      final groups = await scope.read(featuredPacksProvider.future);
      final packs = groups['HOME_FEATURED']!;
      expect(packs.map((m) => m.id), ['b', 'a']);
      expect(groups['CATALOGUE_FEATURED']!.single.id, 'a');
      expect(packs.last.currentPrice, '41.50');
      expect(
        withFeaturedPacks(packs, [
          packs.last,
          Medicine.fromJson({'id': 'c', 'brand_name': 'Pack C'}),
        ]).map((m) => m.id),
        ['b', 'a', 'c'],
      );
      expect(api.paths, ['/cms/featured-medicines/', '/medicines/']);
      api.published = false;
      scope.invalidate(featuredPacksProvider);
      expect(await scope.read(featuredPacksProvider.future), isEmpty);
    },
  );
}
