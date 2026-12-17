import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';

class _Api extends Fake implements ApiClient {
  final calls = <Completer<Response<Map<String, dynamic>>>>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) {
    expect(skipAuthorization, isTrue);
    final c = Completer<Response<Map<String, dynamic>>>();
    calls.add(c);
    return c.future.then((r) => r as Response<T>);
  }

  void complete(int i, int count) => calls[i].complete(
    Response(
      requestOptions: RequestOptions(path: '/medicines/'),
      data: {'results': [], 'count': count, 'next': null},
    ),
  );
}

void main() {
  test(
    'concurrent equivalent filters fetch once, different pages and filters stay distinct, refresh reads fresh prices',
    () async {
      final api = _Api(), repo = ListingRepository(api);
      const query = CatalogueQuery(search: 'Agipcin', category: 'antibiotic');
      final a = repo.page(query, 1),
          b = repo.page(
            const CatalogueQuery(search: 'Agipcin', category: 'antibiotic'),
            1,
          );
      final c = repo.page(query, 2),
          d = repo.page(const CatalogueQuery(search: 'Agipcin'), 1);
      expect(api.calls.length, 3);
      expect(identical(a, b), isTrue);
      for (var i = 0; i < 3; i++) {
        api.complete(i, i + 1);
      }
      expect((await Future.wait([a, b, c, d])).map((p) => p.count), [
        1,
        1,
        2,
        3,
      ]);
      final fresh = repo.page(query, 1);
      expect(api.calls.length, 4);
      api.complete(3, 7);
      expect((await fresh).count, 7);
    },
  );
  test('a failed shared read leaves the same page retryable', () async {
    final api = _Api(), repo = ListingRepository(api);
    const q = CatalogueQuery();
    final a = repo.page(q, 1), b = repo.page(q, 1);
    final both = Future.wait([
      expectLater(a, throwsStateError),
      expectLater(b, throwsStateError),
    ]);
    api.calls.single.completeError(StateError('fixture failure'));
    await both;
    final next = repo.page(q, 1);
    expect(api.calls.length, 2);
    api.complete(1, 4);
    expect((await next).count, 4);
  });
}
