import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/api_endpoint_manager.dart';

class _Adapter implements HttpClientAdapter {
  final entered = Completer<void>();
  final release = Completer<void>();
  int refreshes = 0;
  int retries = 0;
  int refreshStatus = 200;
  bool unavailable = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    var status = 200;
    Object body = {'ok': true};
    if (request.path == '/auth/refresh/') {
      refreshes++;
      if (!entered.isCompleted) entered.complete();
      await release.future;
      if (unavailable) {
        throw DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        );
      }
      status = refreshStatus;
      body = {'access': 'fresh', 'refresh': 'rotated'};
    } else if (request.headers['Authorization'] == 'Bearer fresh') {
      retries++;
    } else {
      status = 401;
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Adapter adapter;
  late ApiClient api;
  const storage = FlutterSecureStorage();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'expired',
      'refresh_token': 'original',
    });
    adapter = _Adapter();
    api = ApiClient(
      dio: Dio()..httpClientAdapter = adapter,
      storage: storage,
      endpointManager: ApiEndpointManager(
        developmentMode: false,
        configuredEndpoint: 'http://127.0.0.1:8003/api/v1',
        probe: (_) async => true,
      ),
    );
  });

  test(
    'concurrent inbox/count/registration share one rotating refresh',
    () async {
      final calls = Future.wait([
        api.get<Object>('/notifications/'),
        api.get<Object>('/notifications/unread-count/'),
        api.post<Object>('/push/installations/', data: {}),
      ]);
      await adapter.entered.future;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      adapter.release.complete();
      await calls;
      expect(adapter.refreshes, 1);
      expect(adapter.retries, 3);
      expect(await storage.read(key: 'refresh_token'), 'rotated');
    },
  );

  test('logout wins over a delayed refresh response', () async {
    final request = api.get<Object>('/notifications/');
    final rejected = expectLater(request, throwsA(isA<ApiException>()));
    await adapter.entered.future;
    await api.clearTokens();
    adapter.release.complete();
    await rejected;
    expect(await storage.read(key: 'access_token'), isNull);
    expect(await storage.read(key: 'refresh_token'), isNull);
    expect(adapter.retries, 0);
  });

  test(
    'account switch cannot replay old requests as the new account',
    () async {
      final request = api.get<Object>('/notifications/');
      final rejected = expectLater(request, throwsA(isA<ApiException>()));
      await adapter.entered.future;
      await api.saveTokens({
        'access': 'account-b',
        'refresh': 'account-b-refresh',
      });
      adapter.release.complete();
      await rejected;
      expect(await storage.read(key: 'access_token'), 'account-b');
      expect(await storage.read(key: 'refresh_token'), 'account-b-refresh');
      expect(adapter.retries, 0);
    },
  );

  test('temporary refresh transport failure preserves the session', () async {
    adapter.unavailable = true;
    adapter.release.complete();
    await expectLater(
      api.get<Object>('/notifications/'),
      throwsA(isA<ApiException>()),
    );
    expect(await storage.read(key: 'refresh_token'), 'original');
  });

  test('backend rejection of the refresh token clears the session', () async {
    adapter.refreshStatus = 401;
    adapter.release.complete();
    await expectLater(
      api.get<Object>('/notifications/'),
      throwsA(isA<ApiException>()),
    );
    expect(await storage.read(key: 'access_token'), isNull);
    expect(await storage.read(key: 'refresh_token'), isNull);
  });
}
