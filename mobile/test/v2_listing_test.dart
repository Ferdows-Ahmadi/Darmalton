import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/api_endpoint_manager.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_filters.dart';
import 'package:darmalton_pharmacy/src/features/catalog/search_results_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/curated_collection_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/bidi.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/money.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/offline_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Medicine item(String id) => Medicine.fromJson({
  'id': id,
  'brand_name': id,
  'brand_name_dari': 'دوای آزمایشی $id',
  'strength': '500mg',
  'pack_size': '30 tablets',
  'price': '1250.00',
  'available_quantity': 8,
  'prescription_required': id == 'rx',
});

class Pages implements ListingRepository {
  Pages(this.fetch);
  final Future<ListingPage> Function(CatalogueQuery, int) fetch;
  @override
  Future<ListingPage> page(CatalogueQuery q, int n) => fetch(q, n);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class LocalEndpoint extends ApiEndpointManager {
  @override
  Future<String> retryAndDiscover() async => ApiEndpointManager.usbEndpoint;
}

class EmptyCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'guest', items: [], subtotal: '0');
}

class Settings extends AppSettingsController {
  Settings(this.language);
  final String language;
  @override
  Future<AppSettings> build() async => AppSettings(languageCode: language);
}

Widget harness(
  ListingRepository repo, {
  String language = 'en',
  double scale = 1,
  bool offers = false,
  String collection = '',
  String category = '',
  String shopper = '',
}) => ProviderScope(
  overrides: [
    listingRepositoryProvider.overrideWithValue(repo),
    cartProvider.overrideWith(EmptyCart.new),
    appSettingsProvider.overrideWith(() => Settings(language)),
    categoriesProvider.overrideWith((_) => Stream.value([])),
    manufacturersProvider.overrideWith((_) async => []),
  ],
  child: MaterialApp(
    theme: buildV2Theme(),
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: collection.isEmpty
        ? SearchResultsScreen(
            initialOffers: offers,
            initialCategory: category,
            initialShopperCategory: shopper,
          )
        : CuratedCollectionScreen(slug: collection),
  ),
);

void main() {
  for (final language in ['en', 'fa']) {
    for (final route in ['category', 'shopper', 'search', 'offer']) {
      testWidgets(
        'Only an individual category uses full-width exact pack rows: $language/$route',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(const Size(360, 820));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final source = Pages(
            (q, n) async =>
                ListingPage([item('a'), item('b'), item('c')], 3, null),
          );
          await tester.pumpWidget(
            harness(
              source,
              language: language,
              category: route == 'category' ? 'pain-relief' : '',
              shopper: route == 'shopper' ? 'medicines' : '',
              offers: route == 'offer',
            ),
          );
          await tester.pumpAndSettle();
          final layout = (route == 'category' || route == 'shopper')
              ? ProductCardPresentation.categoryRow
              : ProductCardPresentation.catalogue;
          final cards = tester.widgetList<V2ProductCard>(
            find.byType(V2ProductCard),
          );
          expect(cards, hasLength(3));
          expect(cards.every((c) => c.presentation == layout), isTrue);
          final one = tester.getRect(
            find.byKey(const ValueKey('product-card-open-a')),
          );
          final two = tester.getRect(
            find.byKey(const ValueKey('product-card-open-b')),
          );
          if (layout == ProductCardPresentation.categoryRow) {
            expect(one.width, greaterThan(300));
            expect(two.top, greaterThan(one.top));
          } else {
            expect(one.width, lessThan(120));
            expect(one.top, two.top);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final locale in ['en', 'fa']) {
    for (final slug in [
      'daily-supplements',
      'iron-supplements',
      'everyday-care',
    ]) {
      testWidgets(
        'collection $slug keeps structured membership and localizes its title in $locale',
        (tester) async {
          DariStrings.configure(locale);
          addTearDown(() => DariStrings.configure('fa'));
          final calls = <CatalogueQuery>[];
          await tester.pumpWidget(
            harness(
              Pages((q, n) async {
                calls.add(q);
                return ListingPage([], 0, null);
              }),
              language: locale,
              collection: slug,
            ),
          );
          await tester.pumpAndSettle();
          final titles = {
            'daily-supplements': ('Daily supplements', 'مکمل‌های روزانه'),
            'iron-supplements': ('Iron supplements', 'مکمل‌های آهن'),
            'everyday-care': ('Everyday care', 'مراقبت روزانه'),
          };
          expect(
            find.text(locale == 'en' ? titles[slug]!.$1 : titles[slug]!.$2),
            findsOneWidget,
          );
          expect(calls.single.collection, slug);
          expect(calls.single.search, isEmpty);
          expect(find.byKey(const Key('listing-search')), findsNothing);
          expect(find.byKey(const Key('listing-filter')), findsNothing);
          await tester.tap(find.byKey(const Key('listing-sort')));
          await tester.pumpAndSettle();
          await tester.tap(find.text(listingSortLabels['price']!));
          await tester.pumpAndSettle();
          expect(calls.last.ordering, 'price');
          expect(calls.last.collection, slug);
        },
      );
    }
  }
  test('AFN decimal formatting is exact and keeps meaningful fractions', () {
    expect(formatV2Afn('100.00', 'en'), '100\u00a0AFN');
    expect(formatV2Afn('100.00', 'fa'), '۱۰۰\u00a0افغانی');
    expect(formatV2Afn('100.50', 'fa'), '۱۰۰٫۵۰\u00a0افغانی');
    expect(formatV2Afn('0.05', 'en'), '0.05\u00a0AFN');
    expect(
      formatV2Afn('12345678901234567890.0100', 'en'),
      '12345678901234567890.01\u00a0AFN',
    );
  });
  test(
    'first strong script controls queries, neutral input inherits locale',
    () {
      for (final text in [
        'amlo',
        'panadol',
        'vitamin d',
        'paracetamol',
        '500 vitamin د',
      ]) {
        expect(searchTextDirection(text, TextDirection.rtl), TextDirection.ltr);
      }
      for (final text in ['دوا', 'ویټامین', '۵۰۰ دوا amlo']) {
        expect(searchTextDirection(text, TextDirection.ltr), TextDirection.rtl);
      }
      expect(
        searchTextDirection('123 +', TextDirection.rtl),
        TextDirection.rtl,
      );
    },
  );
  testWidgets(
    'Dari field keeps selection, composing range and keyboard across script changes',
    (tester) async {
      DariStrings.configure('fa');
      await tester.pumpWidget(
        harness(
          Pages((q, n) async => ListingPage([], 0, null)),
          language: 'fa',
        ),
      );
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('listing-search'));
      for (final entry in [
        ('panadol', TextDirection.ltr),
        ('ویتامین', TextDirection.rtl),
        ('vitamin د', TextDirection.ltr),
      ]) {
        await tester.tap(field);
        final value = TextEditingValue(
          text: entry.$1,
          selection: const TextSelection.collapsed(offset: 2),
          composing: const TextRange(start: 0, end: 2),
        );
        tester.testTextInput.updateEditingValue(value);
        await tester.pump(const Duration(milliseconds: 350));
        final widget = tester.widget<TextField>(field);
        expect(widget.textDirection, entry.$2);
        expect(widget.controller!.value, value);
        expect(widget.focusNode!.hasFocus, isTrue);
        expect(Directionality.of(tester.element(field)), TextDirection.rtl);
        expect(tester.testTextInput.isVisible, isTrue);
      }
      await tester.pumpWidget(const SizedBox());
      DariStrings.configure('en');
    },
  );
  testWidgets(
    '300ms debounce bounds requests and ignores results during newer typing',
    (tester) async {
      final calls = <String>[];
      final old = Completer<ListingPage>();
      final c = ListingController(
        Pages((q, n) {
          calls.add(q.search);
          return q.search == 'old'
              ? old.future
              : Future.value(ListingPage([item(q.search)], 1, null));
        }),
      );
      addTearDown(c.dispose);
      c.search(const CatalogueQuery(search: 'old'));
      c.search(const CatalogueQuery(search: 'n'), debounce: true);
      await tester.pump(const Duration(milliseconds: 100));
      c.search(const CatalogueQuery(search: 'new'), debounce: true);
      old.complete(ListingPage([item('stale')], 1, null));
      await tester.pump();
      expect(c.items, isEmpty);
      expect(c.loading, isTrue);
      await tester.pump(const Duration(milliseconds: 299));
      expect(calls, ['old']);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, ['old', 'new']);
      expect(c.items.single.id, 'new');
    },
  );
  testWidgets(
    'late response and late pagination cannot overwrite newest query',
    (tester) async {
      final old = Completer<ListingPage>(), more = Completer<ListingPage>();
      final c = ListingController(
        Pages((q, n) {
          if (q.search == 'old') return old.future;
          if (n == 2) return more.future;
          return Future.value(ListingPage([item(q.search)], 2, 2));
        }),
      );
      addTearDown(c.dispose);
      c.search(const CatalogueQuery(search: 'old'));
      c.search(const CatalogueQuery(search: 'new'));
      await tester.pump();
      old.complete(ListingPage([item('old')], 1, null));
      await tester.pump();
      expect(c.items.single.id, 'new');
      c.loadMore();
      c.search(const CatalogueQuery(search: 'latest'));
      await tester.pump();
      more.complete(ListingPage([item('stale-page')], 2, null));
      await tester.pump();
      expect(c.items.single.id, 'latest');
    },
  );
  testWidgets(
    'pagination locks, retries same active filters, deduplicates and stops',
    (tester) async {
      final calls = <(CatalogueQuery, int)>[];
      var attempts = 0;
      final c = ListingController(
        Pages((q, n) async {
          calls.add((q, n));
          if (n == 1) return ListingPage([item('one')], 2, 2);
          if (++attempts == 1) throw const ApiException('Offline');
          return ListingPage([item('one'), item('two')], 2, null);
        }),
      );
      addTearDown(c.dispose);
      const q = CatalogueQuery(
        search: 'vitamin',
        category: 'supplement',
        manufacturer: 'brand',
        inStock: true,
        prescriptionRequired: false,
        minPrice: 2,
        maxPrice: 500,
        ordering: '-price',
      );
      c.search(q);
      await tester.pump();
      c.loadMore();
      c.loadMore();
      await tester.pump();
      expect(c.items.length, 1);
      expect(c.moreFailed, isTrue);
      expect(c.offline, isTrue);
      c.loadMore();
      await tester.pump();
      c.loadMore();
      expect(calls.map((e) => e.$2), [1, 2, 2]);
      expect(calls.every((e) => e.$1 == q), isTrue);
      expect(c.items.length, 2);
      expect(c.offline, isFalse);
    },
  );
  testWidgets(
    'Enter flushes debounce and dispose prevents subsequent requests',
    (tester) async {
      var calls = 0;
      final c = ListingController(
        Pages((q, n) async {
          calls++;
          return const ListingPage([], 0, null);
        }),
      );
      c.search(const CatalogueQuery(search: 'typed'), debounce: true);
      c.search(const CatalogueQuery(search: 'typed'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(calls, 1);
      c.search(const CatalogueQuery(search: 'later'), debounce: true);
      c.dispose();
      await tester.pump(const Duration(milliseconds: 350));
      expect(calls, 1);
    },
  );
  test('price filters accept Dari digits without changing backend values', () {
    expect(listingPrice('۱۲۵٫۵'), 125.5);
    expect(listingPrice('١٢٠'), 120);
    expect(listingPrice('bad'), isNull);
  });
  for (final language in ['fa', 'en']) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'listing $language $width dp scale $scale fits cards and keeps keyboard',
          (tester) async {
            DariStrings.configure(language);
            addTearDown(() => DariStrings.configure('fa'));
            await tester.binding.setSurfaceSize(Size(width, 844));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final queries = <String>[];
            await tester.pumpWidget(
              harness(
                Pages((q, n) async {
                  queries.add(q.search);
                  return ListingPage([item('rx'), item('otc')], 2, null);
                }),
                language: language,
                scale: scale,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Rx'), findsNothing);
            expect(
              find.byKey(const ValueKey('home-rx-badge-rx')),
              findsOneWidget,
            );

            expect(
              find.byType(V2ProductCard),
              scale == 1 ? findsNWidgets(2) : findsWidgets,
            );
            await tester.enterText(
              find.byKey(const Key('listing-search')),
              'vitamin',
            );
            await tester.pump(const Duration(milliseconds: 299));
            expect(queries, ['']);
            await tester.pump(const Duration(milliseconds: 1));
            await tester.pump();
            expect(queries, ['', 'vitamin']);
            expect(tester.testTextInput.isVisible, isTrue);
            await tester.testTextInput.receiveAction(TextInputAction.search);
            await tester.pump();
            expect(tester.testTextInput.isVisible, isTrue);
            expect(tester.takeException(), isNull);
            await tester.tap(find.byKey(const Key('listing-filter')));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
  testWidgets(
    'price sheet validates bounds and submits normalized active filters',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final queries = <CatalogueQuery>[];
      await tester.pumpWidget(
        harness(
          Pages((q, n) async {
            queries.add(q);
            return const ListingPage([], 0, null);
          }),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('listing-filter')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('listing-min-price')), '۲۰۰');
      await tester.enterText(find.byKey(const Key('listing-max-price')), '۱۰۰');
      await tester.ensureVisible(find.byKey(const Key('listing-apply')));
      await tester.tap(find.byKey(const Key('listing-apply')));
      await tester.pumpAndSettle();
      expect(find.text('Maximum must be at least the minimum'), findsOneWidget);
      expect(queries.length, 1);
      await tester.enterText(find.byKey(const Key('listing-max-price')), '۳۰۰');
      await tester.ensureVisible(find.byKey(const Key('listing-apply')));
      await tester.tap(find.byKey(const Key('listing-apply')));
      await tester.pumpAndSettle();
      expect(queries.last.minPrice, 200);
      expect(queries.last.maxPrice, 300);
      expect(find.text('Price range'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('inline Retry belongs to the visible route', (tester) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    var homeRetries = 0, listingRetries = 0;
    final endpoint = LocalEndpoint();
    addTearDown(endpoint.dispose);
    final container = ProviderContainer(
      overrides: [
        apiEndpointManagerProvider.overrideWithValue(endpoint),
        cartProvider.overrideWith(EmptyCart.new),
        appSettingsProvider.overrideWith(() => Settings('en')),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: MainScaffold(
            destination: CustomerDestination.home,
            child: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    child: const Text('Open listing'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => MainScaffold(
                          destination: CustomerDestination.categories,
                          child: V2OfflineState(
                            onRetry: () => listingRetries++,
                          ),
                        ),
                      ),
                    ),
                  ),
                  V2OfflineState(onRetry: () => homeRetries++),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open listing'));
    await tester.pumpAndSettle();
    container.read(offlineProvider.notifier).markOffline();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(listingRetries, 1);
    expect(homeRetries, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('in-place locale switch updates persistent search controls', (
    tester,
  ) async {
    final repo = Pages((q, n) async => ListingPage([item('one')], 1, null));
    addTearDown(() => DariStrings.configure('fa'));
    for (final language in ['en', 'fa', 'en']) {
      DariStrings.configure(language);
      await tester.pumpWidget(harness(repo, language: language));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip(language == 'en' ? 'Filter' : 'فیلتر'),
        findsOneWidget,
      );
      expect(
        find.byTooltip(language == 'en' ? 'فیلتر' : 'Filter'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });
  for (final state in ['loading', 'empty', 'error', 'offline']) {
    testWidgets('honest $state state retains editable query', (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final pending = Completer<ListingPage>();
      await tester.pumpWidget(
        harness(
          Pages((q, n) {
            if (state == 'loading') return pending.future;
            if (state == 'error') {
              throw const ApiException('Private raw error', statusCode: 500);
            }
            if (state == 'offline') {
              throw const ApiException('Private network error');
            }
            return Future.value(const ListingPage([], 0, null));
          }),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('listing-search')), findsOneWidget);
      expect(find.textContaining('Private'), findsNothing);
      expect(
        find.text(switch (state) {
          'loading' => 'Searching…',
          'empty' => 'No products found',
          'error' => 'Unable to load products',
          _ => 'You’re not connected',
        }),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      pending.complete(const ListingPage([], 0, null));
      await tester.pump();
    });
  }
}
