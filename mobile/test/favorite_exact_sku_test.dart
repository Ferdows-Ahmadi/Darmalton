import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/catalog/exact_medicines.dart';
import 'package:darmalton_pharmacy/src/features/catalog/favorites_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'v2_product_detail_test.dart' as fixture;
import 'v2_product_system_test.dart' as saved;

class _FavoriteApi extends fixture.Api {
  final paths = <String>[];
  final requested = <String>[];
  final batches = <int>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    paths.add(path);
    if (path == '/auth/me/') throw const ApiException('Guest', statusCode: 401);
    final ids = (query!['ids'] as String).split(',');
    requested.addAll(ids);
    batches.add(ids.length);
    if (failure != null) throw failure!;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {'results': ids.reversed.map(fixture.sku).toList()} as T,
    );
  }
}

class _LegacyCache extends saved.FavoriteCache {
  @override
  Future<List<Medicine>> readFavoriteMetadata() async => [
    Medicine.fromJson(fixture.family().toCacheJson()),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'two saved strengths retain separate cards and removing one retains its sibling',
    () async {
      final cache = _LegacyCache()..ids = {'b', 'a'};
      final scope = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(_FavoriteApi()),
          localCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(scope.dispose);
      final packs = (await scope.read(favoriteProductsProvider.future)).items;
      expect(packs.map((m) => m.id).toSet(), {'a', 'b'});
      final first = packs.singleWhere((m) => m.id == 'a');
      expect(first.id, 'a');
      expect(first.currentPrice, '60.00');
      await scope.read(favoritesProvider.notifier).toggleSku(first);
      expect(cache.ids, {'b'});
      final next = (await scope.read(
        favoriteProductsProvider.future,
      )).items.single;
      expect(next.id, 'b');
      expect(next.strength, '10mg');
      expect(next.currentPrice, '100.00');
    },
  );
  test(
    'exact pack lookup respects its request limit and keeps the saved order',
    () async {
      final api = _FavoriteApi();
      final ids = List.generate(61, (index) => 'pack-$index');
      final matches = await fetchExactMedicines(api, [...ids, ids.first]);
      expect(api.batches, [60, 1]);
      expect(matches.map((medicine) => medicine.id), ids);
    },
  );
  for (final offline in [false, true]) {
    test(
      'saved strength survives family grouping when offline=$offline',
      () async {
        final api = _FavoriteApi();
        if (offline) api.failure = const ApiException('offline');
        final scope = ProviderContainer(
          overrides: [
            apiClientProvider.overrideWithValue(api),
            localCacheProvider.overrideWithValue(_LegacyCache()),
          ],
        );
        addTearDown(scope.dispose);
        final result = await scope.read(favoriteProductsProvider.future);
        expect(api.paths.where((p) => p != '/auth/me/'), ['/medicines/']);
        expect(api.requested, ['b']);
        expect(result.items.single.id, 'b');
        expect(result.items.single.strength, '10mg');
        expect(result.live, !offline);
        expect(result.items.single.currentPrice, offline ? null : '100.00');
      },
    );
  }
}
