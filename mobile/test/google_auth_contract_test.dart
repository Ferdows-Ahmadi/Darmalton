import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/google_identity_service.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Identity implements GoogleIdentityService {
  final events = <String>[];
  @override
  bool get isConfigured => true;
  @override
  Future<String> authenticate() async {
    events.add('google');
    return 'test-token';
  }

  @override
  Future<void> signOut() async {
    events.add('sign-out');
  }
}

class TestApi implements ApiClient {
  final events = <String>[];
  Object? posted;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async => throw const ApiException('Guest', statusCode: 401);
  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    expect(path, '/auth/google/');
    posted = data;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          {
                'access': 'test-access',
                'refresh': 'test-refresh',
                'user': {
                  'id': 'test-user',
                  'email': 'qa@example.test',
                  'role': 'CUSTOMER',
                  'preferred_language': 'fa',
                },
              }
              as T,
    );
  }

  @override
  Future<void> saveTokens(Map<String, dynamic> payload) async {
    events.add('saved');
  }

  @override
  Future<void> revokeRefreshToken() async => events.add('revoked');

  @override
  Future<void> clearTokens() async {
    events.add('cleared');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Cache extends LocalCacheStore {
  String? clearedUser;
  @override
  Future<void> clearPrivateCache(String userId) async {
    clearedUser = userId;
  }
}

class Settings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'Google exchange authenticates server response and logout clears local identity',
    () async {
      final api = TestApi(), identity = Identity(), cache = Cache();
      final c = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          googleIdentityProvider.overrideWithValue(identity),
          localCacheProvider.overrideWithValue(cache),
          appSettingsProvider.overrideWith(Settings.new),
        ],
      );
      addTearDown(c.dispose);
      expect(await c.read(authProvider.future), isNull);
      await c.read(authProvider.notifier).loginWithGoogle();
      expect(api.posted, {'id_token': 'test-token'});
      expect(api.events, ['saved']);
      expect(c.read(authProvider).value?.id, 'test-user');
      await c.read(authProvider.notifier).logout();
      expect(cache.clearedUser, 'test-user');
      expect(api.events, ['saved', 'revoked', 'cleared']);
      expect(identity.events, ['google', 'sign-out']);
      expect(c.read(authProvider).value, isNull);
    },
  );
  test(
    'absent client configuration is rejected before platform authentication',
    () async {
      final identity = PlatformGoogleIdentityService(clientId: '');
      expect(identity.isConfigured, isFalse);
      await expectLater(
        identity.authenticate(),
        throwsA(isA<GoogleIdentityException>()),
      );
      await identity.signOut();
    },
  );
}
