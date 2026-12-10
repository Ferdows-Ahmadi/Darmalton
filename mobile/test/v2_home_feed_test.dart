import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Medicine product(String id) => Medicine.fromJson({'id': id, 'brand_name': id});

class MemoryCache extends LocalCacheStore {
  List<Medicine> rows = [];
  @override
  Future<void> writeMedicines(
    List<Medicine> medicines, {
    String search = '',
    String category = '',
  }) async {
    rows = medicines.map((m) => Medicine.fromJson(m.toCacheJson())).toList();
  }

  @override
  Future<List<Medicine>> readMedicines({
    String search = '',
    String category = '',
  }) async => rows;
}

class Pages implements HomeRepository {
  Pages(this.fetch);
  final Future<HomePage> Function(int) fetch;
  @override
  ApiClient get api => throw UnimplementedError();
  @override
  Future<HomePage> page(int number) => fetch(number);
}

ProviderContainer container(Pages pages, [MemoryCache? cache]) {
  final result = ProviderContainer(
    overrides: [
      homeRepositoryProvider.overrideWithValue(pages),
      localCacheProvider.overrideWithValue(cache ?? MemoryCache()),
    ],
  );
  addTearDown(result.dispose);
  return result;
}

void main() {
  Medicine photoProduct(String id, {String category = ''}) =>
      Medicine.fromJson({
        'id': id,
        'brand_name': id,
        'image_url': '/catalogue/$id.jpg',
        'category': {'slug': category},
      });

  test(
    'first Home page is available before any continuation is requested',
    () async {
      final calls = <int>[];
      final continuation = Completer<HomePage>();
      final c = container(
        Pages((number) {
          calls.add(number);
          return number == 1
              ? Future.value(
                  HomePage(
                    List.generate(12, (i) => photoProduct('product-$i')),
                    39,
                    2,
                  ),
                )
              : continuation.future;
        }),
      );
      final initial = c.read(homeFeedProvider.future);
      await Future<void>.delayed(Duration.zero);
      expect((await initial).items.length, 12);
      expect(calls, [1]);
      final more = c.read(homeFeedProvider.notifier).loadMore();
      continuation.complete(
        HomePage(
          [
            photoProduct('product-11'),
            ...List.generate(12, (i) => photoProduct('product-${i + 12}')),
          ],
          39,
          3,
        ),
      );
      await more;
      final state = c.read(homeFeedProvider).requireValue;
      expect(state.items.length, 24);
      expect(
        state.items.map((m) => m.id).take(12),
        List.generate(12, (i) => 'product-$i'),
      );
      expect(state.nextPage, 3);
      await c.read(homeFeedProvider.future);
      expect(calls, [1, 2]);
    },
  );

  test('sparse photography does not add round trips to startup', () async {
    final calls = <int>[];
    final c = container(
      Pages((number) async {
        calls.add(number);
        return HomePage([product('missing-$number')], 100, number + 1);
      }),
    );
    final state = await c.read(homeFeedProvider.future);
    expect(calls, [1]);
    expect(state.items.map((m) => m.id), ['missing-1']);
    expect(state.nextPage, 2);
  });

  test(
    'preview continuation failure preserves real initial products for retry',
    () async {
      final calls = <int>[];
      var failed = false;
      final c = container(
        Pages((number) async {
          calls.add(number);
          if (number == 2 && !failed) {
            failed = true;
            throw const ApiException('Unavailable', statusCode: 503);
          }
          return HomePage(
            List.generate(
              12,
              (i) => photoProduct('product-${(number - 1) * 12 + i}'),
            ),
            39,
            number + 1,
          );
        }),
      );
      final initial = await c.read(homeFeedProvider.future);
      expect(initial.items.length, 12);
      expect(initial.cached, isFalse);
      expect(initial.moreFailed, isFalse);
      await c.read(homeFeedProvider.notifier).loadMore();
      expect(c.read(homeFeedProvider).requireValue.moreFailed, isTrue);
      expect(initial.nextPage, 2);
      await c.read(homeFeedProvider.notifier).loadMore();
      expect(calls, [1, 2, 2]);
      expect(c.read(homeFeedProvider).requireValue.items.length, 24);
      expect(c.read(homeFeedProvider).requireValue.moreFailed, isFalse);
    },
  );

  test(
    'paging deduplicates SKUs, locks concurrent loads and stops at real end',
    () async {
      final calls = <int>[];
      final next = Completer<HomePage>();
      final c = container(
        Pages((n) {
          calls.add(n);
          return n == 1
              ? Future.value(HomePage([product('a')], 2, 2))
              : next.future;
        }),
      );
      await c.read(homeFeedProvider.future);
      final first = c.read(homeFeedProvider.notifier).loadMore();
      await c.read(homeFeedProvider.notifier).loadMore();
      expect(calls, [1, 2]);
      expect(c.read(homeFeedProvider).requireValue.loadingMore, true);
      next.complete(HomePage([product('a'), product('b')], 2, null));
      await first;
      await c.read(homeFeedProvider.notifier).loadMore();
      expect(c.read(homeFeedProvider).requireValue.items.map((m) => m.id), [
        'a',
        'b',
      ]);
      expect(calls, [1, 2]);
      // Scope retention is independent of screen listeners.
      final subscription = c.listen(homeFeedProvider, (_, _) {});
      subscription.close();
      c.read(homeScrollProvider).offset = 1400;
      await Future<void>.delayed(Duration.zero);
      expect(c.read(homeFeedProvider).requireValue.items.length, 2);
      expect(c.read(homeScrollProvider).offset, 1400);
    },
  );
  test(
    'failed continuation preserves visible products and retries same page',
    () async {
      var attempts = 0;
      final c = container(
        Pages((n) async {
          if (n == 1) return HomePage([product('a')], 2, 2);
          if (attempts++ == 0) {
            throw const ApiException('private server detail');
          }
          return HomePage([product('b')], 2, null);
        }),
      );
      await c.read(homeFeedProvider.future);
      final controller = c.read(homeFeedProvider.notifier);
      await controller.loadMore();
      expect(c.read(homeFeedProvider).requireValue.moreFailed, true);
      expect(c.read(homeFeedProvider).requireValue.items.length, 1);
      await controller.loadMore();
      expect(c.read(homeFeedProvider).requireValue.moreFailed, false);
      expect(c.read(homeFeedProvider).requireValue.items.length, 2);
    },
  );
  test('refresh discards a late continuation response', () async {
    final late = Completer<HomePage>();
    var initial = 0;
    final c = container(
      Pages((n) async {
        if (n == 1) return HomePage([product('first-${initial++}')], 2, 2);
        return late.future;
      }),
    );
    await c.read(homeFeedProvider.future);
    final controller = c.read(homeFeedProvider.notifier);
    final pending = controller.loadMore();
    await controller.refresh();
    late.complete(HomePage([product('stale')], 2, null));
    await pending;
    expect(c.read(homeFeedProvider).requireValue.items.single.id, 'first-1');
  });
  test('offline cached feed has no live sale values or continuation', () async {
    final cache = MemoryCache();
    await cache.writeMedicines([
      Medicine.fromJson({
        'id': 'one',
        'brand_name': 'One',
        'price': '25.00',
        'available_quantity': 10,
      }),
    ]);
    final c = container(
      Pages((_) async => throw const ApiException('offline')),
      cache,
    );
    final state = await c.read(homeFeedProvider.future);
    expect(state.cached, true);
    expect(state.nextPage, isNull);
    expect(state.items.single.price, isNull);
    expect(state.items.single.availableQuantity, 0);
  });
}
