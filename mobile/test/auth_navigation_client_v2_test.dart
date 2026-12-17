import 'dart:async';
import 'dart:convert';

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/api_endpoint_manager.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/auth_gate.dart';
import 'package:darmalton_pharmacy/src/core/google_identity_service.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/auth/login_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

class _HeldLoginApi implements ApiClient {
  final response = Completer<Map<String, dynamic>>();
  final posts = <String>[];
  int savedSessions = 0;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async => throw const ApiException('Guest', statusCode: 401);

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    posts.add(path);
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: await response.future as T,
    );
  }

  @override
  Future<void> saveTokens(Map<String, dynamic> payload) async =>
      savedSessions++;

  @override
  Future<void> clearTokens() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EnglishSettings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

class _RequestAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Duration latency = Duration.zero;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (latency != Duration.zero) await Future<void>.delayed(latency);
    return ResponseBody.fromString(
      jsonEncode({'detail': 'Invalid credentials'}),
      401,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _GoogleDelegate extends GoogleSignInPlatform {
  InitParameters? initializedWith;
  int authentications = 0;

  @override
  Future<void> init(InitParameters params) async => initializedWith = params;

  @override
  Future<AuthenticationResults> authenticate(
    AuthenticateParameters params,
  ) async {
    authentications++;
    return AuthenticationResults(
      user: const GoogleSignInUserData(
        email: 'customer@example.test',
        id: 'google-subject',
      ),
      authenticationTokens: AuthenticationTokenData(
        idToken: 'token-bound-to-${initializedWith!.nonce}',
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android system Back cancels a held login and preserves its checkout context',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _HeldLoginApi();
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          appSettingsProvider.overrideWith(_EnglishSettings.new),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      final note = TextEditingController(
        text: 'Keep this unsaved delivery note',
      );
      addTearDown(note.dispose);
      Object? authResult = 'not-returned';
      var completedActions = 0;
      final router = GoRouter(
        initialLocation: '/checkout?address=selected-only',
        routes: [
          GoRoute(
            path: '/checkout',
            builder: (context, _) => Scaffold(
              body: Column(
                children: [
                  TextField(
                    key: const Key('checkout-unsaved-note'),
                    controller: note,
                  ),
                  TextButton(
                    key: const Key('context-sign-in'),
                    onPressed: () async {
                      authResult = await context.push<Object?>(
                        authenticationLocation(
                          'login',
                          '/checkout?address=selected-only',
                        ),
                      );
                      if (container.read(authProvider).value != null) {
                        completedActions++;
                      }
                    },
                    child: const Text('Sign in for checkout'),
                  ),
                ],
              ),
            ),
          ),
          GoRoute(
            path: '/login',
            builder: (_, state) => AuthenticationBackScope(
              child: LoginScreen(
                returnTo: state.uri.queryParameters['returnTo'],
              ),
            ),
          ),
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const Scaffold(body: Text('Home fallback')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildV2Theme(),
            locale: const Locale('en'),
            supportedLocales: const [Locale('en'), Locale('fa')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('context-sign-in')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        'customer@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        'TestPassword123!',
      );
      await tester.ensureVisible(find.byKey(const Key('auth-submit')));
      await tester.tap(find.byKey(const Key('auth-submit')));
      await tester.pump();
      expect(container.read(authProvider).isLoading, isTrue);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), '/checkout?address=selected-only');
      expect(authResult, isNull);
      expect(note.text, 'Keep this unsaved delivery note');
      api.response.complete({
        'access': 'obsolete-access',
        'refresh': 'obsolete-refresh',
        'user': {
          'id': 'obsolete-user',
          'email': 'customer@example.test',
          'preferred_language': 'en',
        },
      });
      await tester.pumpAndSettle();
      expect(container.read(authProvider).value, isNull);
      expect(api.savedSessions, 0);
      expect(completedActions, 0);
      expect(api.posts, ['/auth/login/']);
      expect(router.state.uri.toString(), '/checkout?address=selected-only');
      expect(find.text('Home fallback'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('signed-out session restoration avoids the account request', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final adapter = _RequestAdapter()
      ..latency = const Duration(milliseconds: 120);
    final endpoint = ApiEndpointManager(
      developmentMode: false,
      configuredEndpoint: 'http://127.0.0.1:8003/api/v1',
      probe: (_) async => true,
    );
    addTearDown(endpoint.dispose);
    final dio = Dio()..httpClientAdapter = adapter;
    addTearDown(dio.close);
    final client = ApiClient(dio: dio, endpointManager: endpoint);
    final clock = Stopwatch()..start();
    for (var i = 0; i < 5; i++) {
      await expectLater(
        client.get<Map<String, dynamic>>('/auth/me/'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
      );
    }
    clock.stop();
    debugPrint(
      'Session restore: 5 attempts, ${adapter.requests.length} HTTP requests, ${clock.elapsedMilliseconds}ms total (120ms simulated RTT).',
    );
    expect(adapter.requests.length, 0);
  });
  test(
    'a refresh-only session still requests account verification and token renewal',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'refresh_token': 'existing-refresh',
      });
      final adapter = _RequestAdapter();
      final endpoint = ApiEndpointManager(
        developmentMode: false,
        configuredEndpoint: 'http://127.0.0.1:8003/api/v1',
        probe: (_) async => true,
      );
      addTearDown(endpoint.dispose);
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(dio.close);
      final client = ApiClient(dio: dio, endpointManager: endpoint);
      await expectLater(
        client.get<Map<String, dynamic>>('/auth/me/'),
        throwsA(isA<ApiException>()),
      );
      expect(adapter.requests.map((r) => r.path), [
        '/auth/me/',
        '/auth/refresh/',
      ]);
    },
  );

  test(
    'a public catalogue rejection never refreshes or clears a private session',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'access_token': 'access',
        'refresh_token': 'refresh',
      });
      final adapter = _RequestAdapter();
      final endpoint = ApiEndpointManager(
        developmentMode: false,
        configuredEndpoint: 'http://127.0.0.1:8003/api/v1',
        probe: (_) async => true,
      );
      addTearDown(endpoint.dispose);
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(dio.close);
      final client = ApiClient(dio: dio, endpointManager: endpoint);
      await expectLater(
        client.get<Map<String, dynamic>>(
          '/medicines/',
          skipAuthorization: true,
        ),
        throwsA(isA<ApiException>()),
      );
      expect(adapter.requests.map((r) => r.path), ['/medicines/']);
      expect(adapter.requests.single.headers['Authorization'], isNull);
      expect(
        await const FlutterSecureStorage().read(key: 'refresh_token'),
        'refresh',
      );
    },
  );
  for (final path in [
    '/auth/login/',
    '/auth/register/',
    '/auth/google/',
    '/auth/google/challenge/',
  ]) {
    test(
      'public $path omits stored expired authorization and never refreshes its 401',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'access_token': 'expired-access',
          'refresh_token': 'existing-refresh',
        });
        const storage = FlutterSecureStorage();
        final adapter = _RequestAdapter();
        final endpoint = ApiEndpointManager(
          developmentMode: false,
          configuredEndpoint: 'http://127.0.0.1:8003/api/v1',
          probe: (_) async => true,
        );
        addTearDown(endpoint.dispose);
        final dio = Dio()..httpClientAdapter = adapter;
        addTearDown(dio.close);
        final api = ApiClient(
          dio: dio,
          storage: storage,
          endpointManager: endpoint,
        );
        await expectLater(
          api.post<Map<String, dynamic>>(
            path,
            data: {'test': 'public-auth-request'},
          ),
          throwsA(
            isA<ApiException>().having(
              (error) => error.statusCode,
              'statusCode',
              401,
            ),
          ),
        );
        expect(adapter.requests.map((request) => request.path), [path]);
        expect(
          adapter.requests.single.headers.containsKey('Authorization'),
          isFalse,
        );
        expect(await storage.read(key: 'access_token'), 'expired-access');
        expect(await storage.read(key: 'refresh_token'), 'existing-refresh');
      },
    );
  }

  test(
    'Android Google attempts use separate delegates and fresh server nonce',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final delegates = <_GoogleDelegate>[];
      final identity = PlatformGoogleIdentityService(
        clientId: 'approved-server-client',
        androidFactory: () {
          final delegate = _GoogleDelegate();
          delegates.add(delegate);
          return delegate;
        },
      );
      expect(identity.supportsNonce, isTrue);
      expect(
        await identity.authenticateWithNonce('first-server-nonce'),
        'token-bound-to-first-server-nonce',
      );
      expect(
        await identity.authenticateWithNonce('second-server-nonce'),
        'token-bound-to-second-server-nonce',
      );
      expect(delegates, hasLength(2));
      expect(identical(delegates.first, delegates.last), isFalse);
      expect(
        delegates.map((delegate) => delegate.initializedWith!.serverClientId),
        ['approved-server-client', 'approved-server-client'],
      );
      expect(delegates.map((delegate) => delegate.initializedWith!.nonce), [
        'first-server-nonce',
        'second-server-nonce',
      ]);
      expect(delegates.map((delegate) => delegate.authentications), [1, 1]);
    },
  );
}
