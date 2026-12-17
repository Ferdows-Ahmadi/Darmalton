import 'dart:async';
import 'package:dio/dio.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/medicine_detail_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/product_detail_repository.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_detail_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'v2_listing_test.dart' as fixture;

Map<String, dynamic> sku(String id, {bool rx = false, int stock = 70}) => {
  'id': id,
  'sku': 'SKU-$id',
  'brand_name': 'Amlodipin',
  'brand_name_dari': 'املودیپین',
  'family_code': 'family-one',
  'strength': id == 'a' ? '5mg' : '10mg',
  'pack_size': '30 tablets',
  'dosage_form': {'name': 'Tablet', 'name_dari': 'قرص'},
  'category': {'slug': 'real-category'},
  'manufacturer': {'name': 'Real manufacturer'},
  'price': id == 'a' ? '60.00' : '100.00',
  'available_quantity': stock,
  'prescription_required': rx,
  'storage_instructions': 'Original storage text',
};
Medicine family({bool rx = false, int stock = 70}) => Medicine.fromJson({
  ...sku('a', rx: rx, stock: stock),
  'family_variants': [
    sku('a', rx: rx, stock: stock),
    sku('b', rx: rx, stock: stock),
  ],
});

class Cache extends LocalCacheStore {
  List<Medicine> rows = [];
  @override
  Future<List<Medicine>> readMedicines({
    String search = '',
    String category = '',
  }) async => rows;
  @override
  Future<void> writeMedicines(
    List<Medicine> medicines, {
    String search = '',
    String category = '',
  }) async {
    rows = medicines.map((m) => Medicine.fromJson(m.toCacheJson())).toList();
  }

  @override
  Future<Set<String>> readFavoriteIds() async => {};
  @override
  Future<List<String>> readRecentlyViewedIds() async => [];
  @override
  Future<void> writeRecentlyViewedIds(List<String> ids) async {}
}

class Api implements ApiClient {
  ApiException? failure;
  bool embedFamily = false;
  final queries = <Map<String, dynamic>?>[];
  List<Map<String, dynamic>> members = [sku('a'), sku('b')];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    if (failure != null) throw failure!;
    queries.add(query);
    final page = query?['page'] as int? ?? 1;
    final start = (page - 1) * 60;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          (path != '/medicines/'
                  ? {
                      ...sku(path.split('/')[2]),
                      if (embedFamily) 'family_variants': members,
                    }
                  : {
                      'count': members.length,
                      'results': members.skip(start).take(60).toList(),
                      'next': members.length > start + 60
                          ? '/medicines/?page=${page + 1}'
                          : null,
                    })
              as T,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class CartSpy extends fixture.EmptyCart {
  final added = <(String, int)>[];
  @override
  Future<void> add(
    Medicine medicine, {
    int quantity = 1,
    String? prescriptionId,
  }) async {
    added.add((medicine.id, quantity));
  }
}

Widget harness(
  Future<ProductDetailData> Function() load,
  CartSpy cart, {
  String language = 'en',
  double scale = 1,
  GoRouter? router,
}) {
  final page = MaterialApp(
    theme: buildV2Theme(),
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const MedicineDetailScreen(id: 'a'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
  );
  return ProviderScope(
    overrides: [
      productDetailProvider('a').overrideWith((_) => load()),
      productRelatedProvider.overrideWith((_, _) async => []),
      appSettingsProvider.overrideWith(() => fixture.Settings(language)),
      cartProvider.overrideWith(() => cart),
      localCacheProvider.overrideWithValue(Cache()),
    ],
    child: router == null
        ? page
        : MaterialApp.router(theme: buildV2Theme(), routerConfig: router),
  );
}

void main() {
  testWidgets('Android sharing transmits only the displayed exact pack', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('darmalton/share');
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    for (final id in ['a', 'b']) {
      final m = Medicine.fromJson(sku(id));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SharePackButton(medicine: m)),
        ),
      );
      await tester.tap(find.byTooltip('Share pack'));
      await tester.pump();
      expect(calls.last.method, 'pack');
      expect(calls.last.arguments, contains(m.sku));
      expect(calls.last.arguments, contains(m.strength));
      expect(calls.last.arguments, contains(m.packSize));
      expect(calls.last.arguments, isNot(contains('http')));
    }
    expect(calls[0].arguments, isNot(equals(calls[1].arguments)));
  });
  for (final lang in ['en', 'fa']) {
    testWidgets('$lang shows the selected pack’s supplied use and storage', (
      tester,
    ) async {
      DariStrings.configure(lang);
      addTearDown(() => DariStrings.configure('fa'));
      final item = Medicine.fromJson({
        ...sku('a'),
        'retail': {
          'use': {'fa': 'متن تأییدشده روی برچسپ', 'en': 'Supplied label text'},
          'storage': {
            'fa': 'متن نگهداری روی برچسپ',
            'en': 'Supplied storage text',
          },
        },
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: V2ProductInformation(medicine: item),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const PageStorageKey('detail-info-a')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          lang == 'fa' ? 'متن تأییدشده روی برچسپ' : 'Supplied label text',
        ),
        findsOneWidget,
      );
      expect(find.byType(ExpansionTile), findsOneWidget);
      expect(
        find.text(
          lang == 'fa' ? 'متن نگهداری روی برچسپ' : 'Supplied storage text',
        ),
        findsOneWidget,
      );
      expect(find.text('Original storage text'), findsNothing);
    });
  }

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Vazirmatn')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
    await loader.load();
  });
  test(
    'complete backend family contract and metadata-only offline fallback; 404 never revives cache',
    () async {
      final api = Api(), cache = Cache();
      final repo = ProductDetailRepository(api, cache);
      final live = await repo.load('a');
      expect(live.family.variants.map((m) => m.id), ['a', 'b']);
      expect(api.queries.last, {
        'family_code': 'family-one',
        'page_size': 60,
        'page': 1,
      });
      api.failure = const ApiException('offline');
      final offline = await repo.load('a');
      expect(offline.live, false);
      expect(
        offline.family.variants.every(
          (m) => m.price == null && m.availableQuantity == 0,
        ),
        true,
      );
      expect(
        offline.family.variants.first.storageInstructions,
        'Original storage text',
      );
      api.failure = const ApiException('missing', statusCode: 404);
      await expectLater(repo.load('a'), throwsA(isA<ApiException>()));
    },
  );
  test(
    'details include later pages and keep the opened SKU selected',
    () async {
      final api = Api()
        ..members = [
          for (var index = 0; index < 64; index++) sku('sku-$index'),
          sku('opened', rx: true, stock: 0),
        ];
      final repo = ProductDetailRepository(api, Cache());
      final result = await repo.load('opened');
      expect(result.family.variants.length, 65);
      expect(result.family.id, 'opened');
      expect(result.family.prescriptionRequired, true);
      expect(result.family.inStock, false);
      expect(api.queries.last?['page'], 2);
      api.members.removeLast();
      await expectLater(repo.load('opened'), throwsA(isA<ApiException>()));
    },
  );
  test(
    'embedded family keeps the opened pack with one public request',
    () async {
      final api = Api()..embedFamily = true;
      final detail = await ProductDetailRepository(api, Cache()).load('b');
      expect(api.queries, [
        {'include_variants': true},
      ]);
      expect(detail.family.id, 'b');
      expect(detail.family.variants.map((m) => m.id), ['a', 'b']);
      expect(detail.family.price, '100.00');
    },
  );
  for (final language in ['fa', 'en']) {
    for (final width in [320.0, 390.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'Detail $language $width scale $scale selects exact SKU and keeps decisions before details',
          (tester) async {
            await tester.binding.setSurfaceSize(const Size(390, 844));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            DariStrings.configure(language);
            addTearDown(() => DariStrings.configure('fa'));
            await tester.binding.setSurfaceSize(Size(width, 844));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final cart = CartSpy();
            await tester.pumpWidget(
              harness(
                () async => ProductDetailData(family(), live: true),
                cart,
                language: language,
                scale: scale,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('nav-home')), findsNothing);
            expect(find.textContaining('70 available'), findsNothing);
            final strength = find.byKey(const ValueKey('variant-b'));
            await tester.ensureVisible(strength);
            await tester.tap(strength);
            await tester.pumpAndSettle();
            final price = tester.widget<Text>(
              find.byKey(const Key('detail-price')),
            );
            expect(
              price.data,
              language == 'en' ? '100\u00a0AFN' : '۱۰۰\u00a0افغانی',
            );
            final plus = find.byKey(const Key('quantity-plus'));
            await tester.ensureVisible(plus);
            await tester.tap(plus);
            await tester.pumpAndSettle();
            final buy = find.byKey(const Key('detail-purchase'));
            await tester.ensureVisible(buy);
            await tester.tap(buy);
            await tester.pumpAndSettle();
            expect(cart.added, [('b', 2)]);
            await tester.pump(const Duration(seconds: 4));
            await tester.pumpAndSettle();
            expect(find.byType(SnackBar), findsNothing);
            // Recycle disclosure widgets after the scroll offset is saved.
            // Without independent PageStorageKeys they read a double as bool.
            for (var i = 0; i < 4; i++) {
              await tester.drag(
                find.byKey(const PageStorageKey('detail-a')),
                const Offset(0, -420),
              );
              await tester.pumpAndSettle();
            }
            for (var i = 0; i < 4; i++) {
              await tester.drag(
                find.byKey(const PageStorageKey('detail-a')),
                const Offset(0, 420),
              );
              await tester.pumpAndSettle();
            }
            await tester.tap(find.byKey(const ValueKey('variant-a')));
            await tester.pumpAndSettle();
            for (var i = 0; i < 4; i++) {
              await tester.drag(
                find.byKey(const PageStorageKey('detail-a')),
                const Offset(0, -420),
              );
              await tester.pumpAndSettle();
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
  testWidgets(
    'form and pack choose exact SKU and reset quantity; real gallery URLs remain distinct',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final data = Medicine.fromJson({
        ...sku('a'),
        'family_variants': [
          {
            ...sku('a'),
            'images': [
              {
                'image_url':
                    'https://example.test/front/static/medicine-fallback.svg',
              },
              {
                'image_url':
                    'https://example.test/back/static/medicine-fallback.svg',
              },
            ],
          },
          sku('b'),
          {...sku('c', rx: true), 'pack_size': '60 tablets', 'price': '125.00'},
        ],
      });
      await tester.pumpWidget(
        harness(() async => ProductDetailData(data, live: true), CartSpy()),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PageView>(find.byType(PageView))
            .childrenDelegate
            .estimatedChildCount,
        2,
      );
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        1,
      );
      await tester.tap(find.byKey(const ValueKey('variant-b')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('quantity-plus')));
      await tester.tap(find.byKey(const Key('quantity-plus')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<V2QuantitySelector>(find.byType(V2QuantitySelector))
            .quantity,
        2,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('variant-c')));
      await tester.tap(find.byKey(const ValueKey('variant-c')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('detail-price'))).data,
        '125\u00a0AFN',
      );
      expect(find.byType(V2QuantitySelector), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a stocked pack with no price shows stock and disables purchase',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final medicine = Medicine.fromJson({...sku('a'), 'price': null});
      await tester.pumpWidget(
        harness(() async => ProductDetailData(medicine, live: true), CartSpy()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNothing);
      final buy = find.byKey(const Key('detail-purchase'));
      await tester.ensureVisible(buy);
      expect(tester.widget<FilledButton>(buy).onPressed, isNull);
      expect(find.text('Live price unavailable'), findsOneWidget);
      expect(find.text('In stock'), findsOneWidget);
    },
  );

  testWidgets(
    'cached metadata stays browsable, hides unverified money and disables purchase',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      await tester.pumpWidget(
        harness(
          () async => ProductDetailData(family(), live: false),
          CartSpy(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail-name')), findsOneWidget);
      expect(find.text('Connect for availability'), findsOneWidget);
      expect(find.text('In stock'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byKey(const Key('detail-purchase')), findsNothing);
      expect(find.textContaining('100\u00a0AFN'), findsNothing);
    },
  );
  testWidgets(
    'cached price is identified as historical with no subtotal or sale',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final cached = Medicine.fromJson(family().toCacheJson());
      await tester.pumpWidget(
        harness(() async => ProductDetailData(cached, live: false), CartSpy()),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Last price'), findsOneWidget);
      expect(find.textContaining('60\u00a0AFN'), findsOneWidget);
      expect(find.byKey(const Key('detail-subtotal')), findsNothing);
      expect(find.byKey(const Key('detail-purchase')), findsNothing);
      expect(find.byKey(const Key('detail-draft')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('variant-b')));
      await tester.pumpAndSettle();
      expect(find.textContaining('100\u00a0AFN'), findsOneWidget);
      expect(find.byKey(const Key('detail-subtotal')), findsNothing);
    },
  );
  testWidgets(
    'Rx routes selected SKU to prescription without cart; Back restores Detail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final router = GoRouter(
        initialLocation: '/medicines/a',
        routes: [
          GoRoute(
            path: '/medicines/:id',
            builder: (_, _) => const MedicineDetailScreen(id: 'a'),
          ),
          GoRoute(
            path: '/prescription',
            builder: (_, s) => Scaffold(
              body: Text('Rx SKU ${s.uri.queryParameters['medicineId']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      final cart = CartSpy();
      await tester.pumpWidget(
        harness(
          () async => ProductDetailData(family(rx: true), live: true),
          cart,
          router: router,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('variant-b')));
      await tester.pumpAndSettle();
      final buy = find.byKey(const Key('detail-purchase'));
      await tester.ensureVisible(buy);
      await tester.tap(buy);
      await tester.pumpAndSettle();
      expect(find.text('Rx SKU b'), findsOneWidget);
      expect(cart.added, isEmpty);
      router.pop();
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('detail-price'))).data,
        '100\u00a0AFN',
      );
    },
  );
  testWidgets(
    'zero stock disables purchase; loading and missing states do not fabricate product',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        harness(
          () async => ProductDetailData(family(stock: 0), live: true),
          CartSpy(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('detail-purchase')));
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('detail-purchase')))
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
      final pending = Completer<ProductDetailData>();
      await tester.pumpWidget(harness(() => pending.future, CartSpy()));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      pending.completeError(const ApiException('missing', statusCode: 404));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail-purchase')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
