import 'dart:async';
import 'dart:convert';

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/api_endpoint_manager.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/features/catalog/product_detail_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> pack(
  String id, {
  String status = 'non_prescription',
  int count = 3,
}) => {
  'id': id,
  'sku': 'pack-$id',
  'dispensing_status': status,
  'brand_name': 'Sample $id',
  'generic_name': 'item $id',
  'prescription_required': status == 'prescription',
  'category': {'id': 'category-1', 'slug': 'pain'},
  'price': '120.50',
  'available_quantity': count,
  'pharmacy_in_stock': true,
  'image_url': 'https://example.test/pack-$id.webp',
};

class _Down implements ApiClient {
  int? code;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async => throw ApiException('down', statusCode: code);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'fresh store restores paginated prices without turning snapshots into live packs',
    () async {
      final rows = List.generate(62, (i) => Medicine.fromJson(pack('$i')));
      final first = LocalCacheStore();
      await Future.wait([
        first.writeMedicines(rows, category: '__home_v2'),
        first.rememberProducts([Medicine.fromJson(pack('detail'))]),
      ]);
      final restored = LocalCacheStore();
      final feed = await restored.readMedicines(category: '__home_v2');
      expect(feed, hasLength(62));
      expect(await restored.browseSaved(category: 'category-1'), hasLength(63));
      expect(
        (await restored.browseSaved(
          search: '  ITEM Detail ',
          category: 'pain',
        )).single.id,
        'detail',
      );
      expect(
        await restored.browseSaved(search: 'pack-61', category: 'other'),
        isEmpty,
      );
      final saved = feed.last;
      expect(saved.retailImage, endsWith('pack-61.webp'));
      expect(saved.lastKnownPrice, '120.50');
      expect(saved.lastKnownAt?.isUtc, isTrue);
      expect(saved.price, isNull);
      expect(saved.currentPrice, isNull);
      expect(saved.pricing, isNull);
      expect(saved.pharmacyInStock, isFalse);
      expect(saved.availableQuantity, 0);
      expect(saved.inStock, isFalse);
      expect(saved.canDraftOffline, isTrue);
      expect(
        Medicine.fromJson(saved.toCacheJson()).lastKnownAt,
        saved.lastKnownAt,
      );
      await restored.clearPublicCache();
      expect(await restored.readProduct('detail'), isNull);
      expect(await LocalCacheStore().browseSaved(), isEmpty);
    },
  );

  test(
    'each variant loses live authority, and Rx, unclassified and unavailable packs cannot be drafted',
    () async {
      final store = LocalCacheStore();
      final family = Medicine.fromJson({
        ...pack('otc'),
        'family_variants': [
          pack('otc'),
          pack('rx', status: 'prescription'),
          pack('unclassified', status: 'pending'),
          pack('sold', count: 0),
        ],
      });
      await store.rememberProducts([family]);
      final read = LocalCacheStore();
      final parent = (await read.readProduct('otc'))!;
      expect(parent.variants, hasLength(4));
      expect(
        parent.variants.every((v) => !v.inStock && v.currentPrice == null),
        isTrue,
      );
      for (final id in ['rx', 'unclassified', 'sold']) {
        final m = (await read.readProduct(id))!;
        expect(m.canDraftOffline, isFalse);
        expect(m.lastKnownPrice, '120.50');
      }
    },
  );

  test(
    'connection loss can use saved detail but authoritative removal wins across restart',
    () async {
      final store = LocalCacheStore();
      await store.writeMedicines([
        Medicine.fromJson(pack('one')),
      ], category: '__home_v2');
      final api = _Down();
      final repo = ProductDetailRepository(api, store);
      final detail = await repo.load('one');
      expect(detail.live, isFalse);
      expect(detail.family.lastKnownPrice, '120.50');
      api.code = 404;
      await expectLater(repo.load('one'), throwsA(isA<ApiException>()));
      final next = LocalCacheStore();
      expect(await next.readMedicines(category: '__home_v2'), isEmpty);
      expect(await next.readProduct('one'), isNull);
      api.code = null;
      await expectLater(
        ProductDetailRepository(api, next).load('one'),
        throwsA(isA<ApiException>()),
      );
    },
  );

  test(
    'no owner namespace from missing, mismatched or expired credentials',
    () async {
      final store = LocalCacheStore();
      const storage = FlutterSecureStorage();
      await store.rememberOwner('one');
      expect(await store.previousOwner(), isNull);
      Future<void> token(String id, int exp) async {
        final payload = base64Url.encode(
          utf8.encode(jsonEncode({'user_id': id, 'exp': exp})),
        );
        await storage.write(key: 'refresh_token', value: 'qa.$payload.sample');
      }

      final expires = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      await token('two', expires);
      expect(await store.previousOwner(), isNull);
      await token('one', 1);
      expect(await store.previousOwner(), isNull);
      await token('one', expires);
      expect(await store.previousOwner(), 'one');
      await store.rememberOwner(null);
      expect(await store.previousOwner(), isNull);
    },
  );

  test(
    'concurrent identical public requests coalesce only inside one branch and auth scope',
    () async {
      final dio = Dio();
      final client = ApiClient(
        dio: dio,
        endpointManager: ApiEndpointManager(
          configuredEndpoint: 'https://example.test/api/v1',
          developmentMode: false,
        ),
      );
      final gate = Completer<void>();
      var requests = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            requests++;
            await gate.future;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {},
              ),
            );
          },
        ),
      );
      Future<Response<Map<String, dynamic>>> get({
        bool reverse = false,
        bool public = true,
      }) => client.get(
        '/medicines/',
        skipAuthorization: public,
        query: reverse
            ? {'page': 1, 'search': 'test'}
            : {'search': 'test', 'page': 1},
      );
      final a = get(), b = get(reverse: true);
      expect(identical(a, b), isTrue);
      final c = get(public: false), d = get(public: false);
      client.pricingBranchId = 'two';
      final e = get();
      gate.complete();
      await Future.wait([a, b, c, d, e]);
      expect(requests, 4);
      await get();
      expect(requests, 5);
    },
  );

  test('malformed cache cannot supply a price or crash browsing', () async {
    FlutterSecureStorage.setMockInitialValues({
      'cache_public_pack_index_v2': '[null]',
    });
    expect(await LocalCacheStore().browseSaved(), isEmpty);
    for (final v in ['-1.00', '0.00', 'free']) {
      final m = Medicine.fromJson({
        ...pack('one'),
        '_last_price': v,
        '_price_seen_at': '2025-01-01T00:00:00Z',
      });
      expect(m.lastKnownPrice, isNull);
    }
  });
}
