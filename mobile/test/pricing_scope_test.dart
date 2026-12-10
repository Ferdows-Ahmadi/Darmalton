import 'dart:convert';
import 'dart:typed_data';

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/api_endpoint_manager.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/pricing_session.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScopeAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  String branch = 'authoritative';

  int get cartGets => requests
      .where((request) => request.method == 'GET' && request.path == '/cart/')
      .length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode({
        'id': 'cart',
        'branch_id': branch,
        'items': [],
        'subtotal': '0.00',
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _CustomerAuth extends AuthController {
  @override
  Future<User?> build() async => const User(
    id: 'customer',
    email: 'customer@example.test',
    firstName: '',
    lastName: '',
    role: 'CUSTOMER',
  );
}

class _EmptyGuestStore implements GuestSessionStore {
  @override
  Future<List<GuestCartEntry>> loadCart() async => [];
  @override
  Future<void> saveCart(List<GuestCartEntry> entries) async {}
  @override
  Future<bool> hasSeenAccountPrompt() async => true;
  @override
  Future<void> markAccountPromptSeen() async {}
}

ApiClient _client(_ScopeAdapter adapter) {
  FlutterSecureStorage.setMockInitialValues({});
  final endpoint = ApiEndpointManager(
    developmentMode: false,
    configuredEndpoint: 'http://127.0.0.1:8003/api/v1',
    probe: (_) async => true,
  );
  addTearDown(endpoint.dispose);
  final dio = Dio()..httpClientAdapter = adapter;
  addTearDown(dio.close);
  return ApiClient(dio: dio, endpointManager: endpoint);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Cart GET discovers scope while quote reads and mutations retain it',
    () async {
      final adapter = _ScopeAdapter();
      final api = _client(adapter)..pricingBranchId = 'previous-branch';
      await api.get<Map<String, dynamic>>('/cart/');
      await api.get<Map<String, dynamic>>(
        '/medicines/sku/',
        skipAuthorization: true,
      );
      await api.post<Map<String, dynamic>>('/cart/items/', data: const {});
      await api.patch<Map<String, dynamic>>(
        '/cart/items/line/',
        data: const {},
      );
      await api.post<Map<String, dynamic>>('/orders/', data: const {});
      expect(
        adapter.requests.first.headers.containsKey('X-Darmalton-Branch'),
        isFalse,
      );
      for (final request in adapter.requests.skip(1)) {
        expect(request.headers['X-Darmalton-Branch'], 'previous-branch');
        expect(request.headers['X-Darmalton-Channel'], 'mobile');
      }
    },
  );

  for (final previous in <String?>[null, 'previous-branch']) {
    test(
      '${previous == null ? 'first' : 'changed'} authoritative branch invalidates public quotes once without a Cart loop',
      () async {
        final adapter = _ScopeAdapter();
        final api = _client(adapter)..pricingBranchId = previous;
        final container = ProviderContainer(
          overrides: [
            apiClientProvider.overrideWithValue(api),
            authProvider.overrideWith(_CustomerAuth.new),
            guestSessionStoreProvider.overrideWithValue(_EmptyGuestStore()),
          ],
        );
        addTearDown(container.dispose);
        expect(container.read(pricingRevisionProvider), 0);
        await container.read(cartProvider.future);
        await Future<void>.delayed(Duration.zero);
        expect(api.pricingBranchId, 'authoritative');
        expect(container.read(pricingRevisionProvider), 1);
        expect(adapter.cartGets, 1);
        expect(
          adapter.requests.single.headers.containsKey('X-Darmalton-Branch'),
          isFalse,
        );

        await container.read(cartProvider.notifier).refresh();
        await Future<void>.delayed(Duration.zero);
        expect(container.read(pricingRevisionProvider), 1);
        expect(adapter.cartGets, 2);

        adapter.branch = 'changed-authority';
        await container.read(cartProvider.notifier).refresh();
        await Future<void>.delayed(Duration.zero);
        expect(api.pricingBranchId, 'changed-authority');
        expect(container.read(pricingRevisionProvider), 2);
        expect(adapter.cartGets, 3);
      },
    );
  }
}
