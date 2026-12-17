import 'dart:async';

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/google_identity_service.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/push_session.dart';
import 'package:darmalton_pharmacy/src/features/notifications/push_runtime.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _session(String owner) => {
  'access': '$owner-access',
  'refresh': '$owner-refresh',
  'user': {
    'id': owner,
    'email': '$owner@example.test',
    'role': 'CUSTOMER',
    'preferred_language': 'en',
  },
};

class _Api implements ApiClient {
  final calls = <({String path, Object? data})>[];
  final savedOwners = <String>[];
  Map<String, dynamic>? tokens;
  Future<Map<String, dynamic>> Function(String, Object?)? respond;
  String? restoredOwner;
  Future<Map<String, dynamic>>? restoreResponse;
  Future<Map<String, dynamic>>? profileResponse;
  Future<Map<String, dynamic>> Function(String path)? privateResponse;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    if (path == '/auth/me/' && restoreResponse != null) {
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        data: await restoreResponse! as T,
      );
    }
    if (path == '/auth/me/' && restoredOwner != null) {
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        data: _session(restoredOwner!)['user'] as T,
      );
    }
    if (path != '/auth/me/' && privateResponse != null) {
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        data: await privateResponse!(path) as T,
      );
    }
    throw const ApiException('Authentication required', statusCode: 401);
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    calls.add((path: path, data: data));
    final payload = await respond?.call(path, data) ?? _session('customer-a');
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: payload as T,
    );
  }

  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) async =>
      Response<T>(
        requestOptions: RequestOptions(path: path),
        data: await profileResponse! as T,
      );

  @override
  Future<void> saveTokens(Map<String, dynamic> payload) async {
    tokens = Map.of(payload);
    savedOwners.add((payload['user'] as Map<String, dynamic>)['id'] as String);
  }

  @override
  Future<void> clearTokens() async => tokens = null;

  @override
  Future<void> revokeRefreshToken() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Identity implements GoogleIdentityService {
  bool configured = true;
  int attempts = 0, signOuts = 0;
  Future<String> Function()? authenticateResult;

  @override
  bool get isConfigured => configured;

  @override
  Future<String> authenticate() async {
    attempts++;
    return await authenticateResult?.call() ?? 'google-id-token';
  }

  @override
  Future<void> signOut() async => signOuts++;
}

class _NonceIdentity extends _Identity implements NonceGoogleIdentityService {
  final nonces = <String>[];
  final events = <String>[];

  @override
  bool get supportsNonce => true;

  @override
  Future<String> authenticateWithNonce(String nonce) async {
    nonces.add(nonce);
    events.add('chooser');
    return 'nonce-bound-token';
  }
}

class _Cache extends LocalCacheStore {
  final clearedOwners = <String>[];

  @override
  Future<void> clearPrivateCache(String userId) async {
    clearedOwners.add(userId);
  }

  @override
  Future<String?> readSelectedAddressId(String userId) async => '$userId-home';
}

class _Settings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

class _OwnerCache extends _Cache {
  final addresses = <String, List<Address>>{};
  final selections = <String, String>{};

  @override
  Future<List<Address>> readAddresses(String userId) async =>
      addresses[userId] ?? [];

  @override
  Future<void> writeAddresses(String userId, List<Address> values) async =>
      addresses[userId] = values;

  @override
  Future<String?> readSelectedAddressId(String userId) async =>
      selections[userId];

  @override
  Future<void> writeSelectedAddressId(String userId, String addressId) async =>
      selections[userId] = addressId;

  @override
  Future<void> clearPrivateCache(String userId) async {
    await super.clearPrivateCache(userId);
    addresses.remove(userId);
    selections.remove(userId);
  }
}

class _GuestStore implements GuestSessionStore {
  List<GuestCartEntry> entries = [];

  @override
  Future<List<GuestCartEntry>> loadCart() async => [...entries];

  @override
  Future<void> saveCart(List<GuestCartEntry> values) async =>
      entries = [...values];

  @override
  Future<bool> hasSeenAccountPrompt() async => true;

  @override
  Future<void> markAccountPromptSeen() async {}
}

class _PushSession extends PushSession {
  int clears = 0;

  @override
  Future<void> clear(ApiClient api, {bool pause = true}) async {
    clears++;
    if (pause) paused = true;
  }
}

ProviderContainer _container(
  _Api api, {
  _Identity? identity,
  _Cache? cache,
  _PushSession? push,
  _GuestStore? guest,
}) {
  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      googleIdentityProvider.overrideWithValue(identity ?? _Identity()),
      localCacheProvider.overrideWithValue(cache ?? _Cache()),
      pushSessionProvider.overrideWithValue(push ?? _PushSession()),
      appSettingsProvider.overrideWith(_Settings.new),
      if (guest != null) guestSessionStoreProvider.overrideWithValue(guest),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'only confirmed owners see their searches and recently viewed packs',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'cache_recent_searches_v1': '["legacy search"]',
        'cache_recently_viewed_medicine_ids_v1': '["legacy pack"]',
      });
      final api = _Api()..respond = (_, _) async => _session('first');
      final c = _container(api);
      await c.read(authProvider.future);
      final auth = c.read(authProvider.notifier);
      Future<void> expectHistory(String? label) async {
        expect(
          await c.read(recentSearchesProvider.future),
          label == null ? isEmpty : equals(['$label search']),
        );
        expect(
          await c.read(recentlyViewedProvider.future),
          label == null ? isEmpty : equals(['$label pack']),
        );
      }

      Future<void> writeHistory(String label) async {
        await c.read(recentSearchesProvider.notifier).remember('$label search');
        await c.read(recentlyViewedProvider.notifier).remember('$label pack');
      }

      await expectHistory(null);
      await writeHistory('guest');
      await auth.login('first@example.test', 'test');
      await expectHistory(null);
      await writeHistory('private');
      await expectHistory('private');
      final restored = _container(_Api()..restoredOwner = 'first');
      await restored.read(authProvider.future);
      expect(await restored.read(recentSearchesProvider.future), [
        'private search',
      ]);
      expect(await restored.read(recentlyViewedProvider.future), [
        'private pack',
      ]);
      api.respond = (_, _) async => _session('second');
      await auth.login('second@example.test', 'test');
      await expectHistory(null);
      await writeHistory('second');
      await auth.sessionExpired();
      await expectHistory('guest');
      await c.read(recentSearchesProvider.notifier).clear();
      await c.read(recentlyViewedProvider.notifier).clear();
      await expectHistory(null);
      expect(await LocalCacheStore().readRecentSearches(), isEmpty);
      expect(await LocalCacheStore().readRecentlyViewedIds(), isEmpty);
    },
  );

  test('queued writes cannot restore private history after logout', () async {
    final store = LocalCacheStore();
    await Future.wait([
      store.saveSearchesFor('first', ['search']),
      store.saveViewsFor('first', ['pack']),
      store.saveViewsFor('second', ['unrelated']),
      store.clearPrivateCache('first'),
    ]);
    expect(await store.searchesFor('first'), isEmpty);
    expect(await store.viewsFor('first'), isEmpty);
    expect(await store.viewsFor('second'), ['unrelated']);
  });

  for (final register in [false, true]) {
    test(
      '${register ? 'registration' : 'login'} double submission makes one exchange',
      () async {
        final response = Completer<Map<String, dynamic>>();
        final api = _Api()..respond = (_, _) => response.future;
        final container = _container(api);
        await container.read(authProvider.future);
        final controller = container.read(authProvider.notifier);
        Future<void> submit() => register
            ? controller.register({
                'email': 'customer-a@example.test',
                'password': 'test-password',
              })
            : controller.login('customer-a@example.test', 'test-password');
        final first = submit();
        await submit();
        expect(api.calls.map((call) => call.path), [
          register ? '/auth/register/' : '/auth/login/',
        ]);
        response.complete(_session('customer-a'));
        await first;
        expect(api.savedOwners, ['customer-a']);
        expect(container.read(authProvider).value?.id, 'customer-a');
      },
    );
  }

  test('logout wins over a held password login response', () async {
    final response = Completer<Map<String, dynamic>>();
    final api = _Api()..respond = (_, _) => response.future;
    final container = _container(api);
    await container.read(authProvider.future);
    final controller = container.read(authProvider.notifier);
    final login = controller.login('customer-a@example.test', 'test-password');
    await controller.logout();
    response.complete(_session('customer-a'));
    await login;
    expect(api.tokens, isNull);
    expect(api.savedOwners, isEmpty);
    expect(container.read(authProvider).value, isNull);
    expect(container.read(authProvider).hasError, isFalse);
  });

  test(
    'leaving a completed failed sign-in restores guest state and clears partial tokens',
    () async {
      final api = _Api()
        ..tokens = {'access': 'partial-access', 'refresh': 'partial-refresh'}
        ..respond = (_, _) async =>
            throw const ApiException('Invalid password', statusCode: 401);
      final container = _container(api);
      expect(await container.read(authProvider.future), isNull);
      final controller = container.read(authProvider.notifier);
      await controller.login('customer-a@example.test', 'incorrect-password');
      expect(container.read(authProvider).hasError, isTrue);
      expect(container.read(authProvider).isLoading, isFalse);
      await controller.cancelAuthentication();
      expect(container.read(authProvider).hasError, isFalse);
      expect(container.read(authProvider).value, isNull);
      expect(api.tokens, isNull);
      expect(api.savedOwners, isEmpty);
      expect(await container.read(selectedAddressIdProvider.future), isNull);
      expect(await container.read(notificationsProvider.future), isEmpty);
    },
  );

  test(
    'leaving a completed successful sign-in preserves its authenticated session',
    () async {
      final api = _Api();
      final cache = _Cache(), push = _PushSession();
      final container = _container(api, cache: cache, push: push);
      await container.read(authProvider.future);
      final controller = container.read(authProvider.notifier);
      await controller.login('customer-a@example.test', 'correct-password');
      await controller.cancelAuthentication();
      expect(container.read(authProvider).value?.id, 'customer-a');
      expect(api.tokens?['access'], 'customer-a-access');
      expect(cache.clearedOwners, isEmpty);
      expect(push.clears, 0);
    },
  );

  test('logout wins over a held session restoration request', () async {
    final response = Completer<Map<String, dynamic>>();
    final api = _Api()..restoreResponse = response.future;
    final container = _container(api);
    final restore = container.read(authProvider.future);
    await container.read(authProvider.notifier).logout();
    response.complete(_session('customer-a')['user'] as Map<String, dynamic>);
    await restore;
    await Future<void>.delayed(Duration.zero);
    expect(api.tokens, isNull);
    expect(container.read(authProvider).value, isNull);
    expect(container.read(authProvider).hasError, isFalse);
  });

  test('late initial session failure cannot clear a newer account', () async {
    final response = Completer<Map<String, dynamic>>();
    final api = _Api()
      ..restoreResponse = response.future
      ..respond = (_, _) async => _session('customer-b');
    final container = _container(api);
    final restoration = container.read(authProvider.future);
    final controller = container.read(authProvider.notifier);
    await controller.logout();
    await controller.login('customer-b@example.test', 'test-password');
    response.completeError(
      const ApiException('Previous session expired', statusCode: 401),
    );
    await restoration;
    await Future<void>.delayed(Duration.zero);
    expect(container.read(authProvider).value?.id, 'customer-b');
    expect(api.tokens?['access'], 'customer-b-access');
  });

  test(
    'logout while Google chooser is open cannot restore a session',
    () async {
      final chooser = Completer<String>();
      final identity = _Identity()..authenticateResult = () => chooser.future;
      final api = _Api();
      final container = _container(api, identity: identity);
      await container.read(authProvider.future);
      final controller = container.read(authProvider.notifier);
      final login = controller.loginWithGoogle();
      expect(identity.attempts, 1);
      await controller.logout();
      chooser.complete('obsolete-google-id-token');
      await login;
      expect(api.calls, isEmpty);
      expect(api.tokens, isNull);
      expect(api.savedOwners, isEmpty);
      expect(container.read(authProvider).value, isNull);
      expect(identity.signOuts, 1);
    },
  );

  test('leaving authentication cancels a delayed login result', () async {
    final response = Completer<Map<String, dynamic>>();
    final api = _Api()..respond = (_, _) => response.future;
    final container = _container(api);
    await container.read(authProvider.future);
    final controller = container.read(authProvider.notifier);
    final login = controller.login('customer-a@example.test', 'test-password');
    controller.cancelAuthentication();
    response.complete(_session('customer-a'));
    await login;
    expect(api.tokens, isNull);
    expect(api.savedOwners, isEmpty);
    expect(container.read(authProvider).value, isNull);
    expect(container.read(authProvider).isLoading, isFalse);
  });

  test(
    'old account response cannot overwrite a later account session',
    () async {
      final first = Completer<Map<String, dynamic>>();
      final api = _Api()
        ..respond = (_, data) =>
            (data as Map<String, dynamic>)['email'] == 'customer-a@example.test'
            ? first.future
            : Future.value(_session('customer-b'));
      final container = _container(api);
      await container.read(authProvider.future);
      final controller = container.read(authProvider.notifier);
      final old = controller.login('customer-a@example.test', 'test-password');
      await controller.logout();
      await controller.login('customer-b@example.test', 'test-password');
      first.complete(_session('customer-a'));
      await old;
      expect(api.savedOwners, ['customer-b']);
      expect(api.tokens?['access'], 'customer-b-access');
      expect(container.read(authProvider).value?.id, 'customer-b');
    },
  );

  test('a late language save cannot restore a previous account', () async {
    final response = Completer<Map<String, dynamic>>();
    final api = _Api()
      ..restoredOwner = 'customer-a'
      ..profileResponse = response.future
      ..respond = (_, _) async => _session('customer-b');
    final container = _container(api);
    await container.read(authProvider.future);
    final controller = container.read(authProvider.notifier);
    final languageSave = controller.updatePreferredLanguage('fa');
    await controller.logout();
    await controller.login('customer-b@example.test', 'test-password');
    response.complete({
      ..._session('customer-a')['user'] as Map<String, dynamic>,
      'preferred_language': 'fa',
    });
    await languageSave;
    expect(container.read(authProvider).value?.id, 'customer-b');
    expect(container.read(authProvider).value?.preferredLanguage, 'en');
    expect(api.tokens?['access'], 'customer-b-access');
  });

  for (final path in ['/orders/', '/prescriptions/']) {
    test(
      'late previous-owner $path 401 cannot expire a newer account',
      () async {
        final entered = Completer<void>();
        final oldResponse = Completer<Map<String, dynamic>>();
        var requested = false;
        final api = _Api()
          ..restoredOwner = 'customer-a'
          ..respond = ((_, _) async => _session('customer-b'))
          ..privateResponse = (requestPath) {
            expect(requestPath, path);
            if (!requested) {
              requested = true;
              entered.complete();
              return oldResponse.future;
            }
            return Future.value({'results': <dynamic>[]});
          };
        final container = _container(api);
        await container.read(authProvider.future);
        final subscription = path == '/orders/'
            ? container.listen(ordersProvider, (_, _) {})
            : container.listen(prescriptionsProvider, (_, _) {});
        addTearDown(subscription.close);
        await entered.future;
        final controller = container.read(authProvider.notifier);
        await controller.logout();
        await controller.login('customer-b@example.test', 'test-password');
        oldResponse.completeError(
          const ApiException('Old session expired', statusCode: 401),
        );
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(container.read(authProvider).value?.id, 'customer-b');
        expect(api.tokens?['access'], 'customer-b-access');
      },
    );
  }

  test(
    'a previous-owner address response cannot recreate cache after logout',
    () async {
      final entered = Completer<void>();
      final oldResponse = Completer<Map<String, dynamic>>();
      var requested = false;
      final api = _Api()
        ..restoredOwner = 'customer-a'
        ..respond = ((_, _) async => _session('customer-b'))
        ..privateResponse = (path) {
          expect(path, '/addresses/');
          if (!requested) {
            requested = true;
            entered.complete();
            return oldResponse.future;
          }
          return Future.value({'results': <dynamic>[], 'next': null});
        };
      final cache = _OwnerCache();
      final container = _container(api, cache: cache);
      await container.read(authProvider.future);
      final subscription = container.listen(addressesProvider, (_, _) {});
      addTearDown(subscription.close);
      await entered.future;
      final controller = container.read(authProvider.notifier);
      await controller.logout();
      await controller.login('customer-b@example.test', 'test-password');
      oldResponse.complete({
        'results': [
          {
            'id': 'customer-a-private-address',
            'recipient_name': 'Old owner',
            'recipient_phone': 'private-phone',
            'province': 'Kabul',
            'city': 'Kabul',
            'street_address': 'Old private street',
            'is_default': true,
          },
        ],
        'next': null,
      });
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(cache.clearedOwners, contains('customer-a'));
      expect(cache.addresses['customer-a'], isNull);
      expect(cache.selections['customer-a'], isNull);
      expect(container.read(authProvider).value?.id, 'customer-b');
      expect(
        container.read(addressesProvider).value?.map((address) => address.id),
        isNot(contains('customer-a-private-address')),
      );
    },
  );

  test(
    'a held cart refresh 401 cannot expire or replace the newer account cart',
    () async {
      final entered = Completer<void>();
      final oldResponse = Completer<Map<String, dynamic>>();
      var cartReads = 0;
      final api = _Api()
        ..restoredOwner = 'customer-a'
        ..respond = ((_, _) async => _session('customer-b'))
        ..privateResponse = (path) {
          expect(path, '/cart/');
          cartReads++;
          if (cartReads == 2) {
            entered.complete();
            return oldResponse.future;
          }
          return Future.value({
            'id': cartReads == 1 ? 'cart-a' : 'cart-b',
            'items': <dynamic>[],
            'subtotal': '0.00',
          });
        };
      final container = _container(api, guest: _GuestStore());
      await container.read(authProvider.future);
      expect((await container.read(cartProvider.future)).id, 'cart-a');
      final refresh = container.read(cartProvider.notifier).refresh();
      await entered.future;
      final auth = container.read(authProvider.notifier);
      await auth.logout();
      await auth.login('customer-b@example.test', 'test-password');
      expect((await container.read(cartProvider.future)).id, 'cart-b');
      oldResponse.completeError(
        const ApiException('Old cart session expired', statusCode: 401),
      );
      await refresh;
      await Future<void>.delayed(Duration.zero);
      expect(container.read(authProvider).value?.id, 'customer-b');
      expect(api.tokens?['access'], 'customer-b-access');
      expect(container.read(cartProvider).value?.id, 'cart-b');
      expect(container.read(cartProvider).hasError, isFalse);
    },
  );

  test(
    'late previous-account guest merge cannot consume entries or continue as the new account',
    () async {
      final oldEntered = Completer<void>(), newEntered = Completer<void>();
      final oldResponse = Completer<Map<String, dynamic>>(),
          newResponse = Completer<Map<String, dynamic>>();
      var merges = 0;
      final guest = _GuestStore()
        ..entries = [
          for (final id in ['first-sku', 'second-sku'])
            GuestCartEntry(
              medicine: Medicine.fromJson({
                'id': id,
                'brand_name': id,
                'price': '10.00',
                'available_quantity': 10,
              }),
              quantity: 1,
            ),
        ];
      final api = _Api()
        ..restoredOwner = 'customer-a'
        ..respond = (path, _) {
          if (path == '/auth/login/') {
            return Future.value(_session('customer-b'));
          }
          expect(path, '/cart/draft/');
          merges++;
          if (merges == 1) {
            oldEntered.complete();
            return oldResponse.future;
          }
          if (merges == 2) {
            newEntered.complete();
            return newResponse.future;
          }
          return Future.value(<String, dynamic>{});
        }
        ..privateResponse = (path) async {
          if (path.startsWith('/medicines/')) {
            return {
              'id': path.split('/')[2],
              'brand_name': 'Guest medicine',
              'price': '10.00',
              'available_quantity': 10,
            };
          }
          expect(path, '/cart/');
          return {'id': 'cart-b', 'items': <dynamic>[], 'subtotal': '0.00'};
        };
      final container = _container(api, guest: guest);
      await container.read(authProvider.future);
      final subscription = container.listen(cartProvider, (_, _) {});
      addTearDown(subscription.close);
      await oldEntered.future;
      final auth = container.read(authProvider.notifier);
      await auth.logout();
      await auth.login('customer-b@example.test', 'test-password');
      await newEntered.future;
      oldResponse.complete(<String, dynamic>{});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(guest.entries.map((entry) => entry.medicine.id), [
        'first-sku',
        'second-sku',
      ]);
      expect(merges, 2);
      newResponse.complete(<String, dynamic>{});
      expect((await container.read(cartProvider.future)).id, 'cart-b');
      expect(guest.entries, isEmpty);
      expect(merges, 3);
      expect(container.read(authProvider).value?.id, 'customer-b');
    },
  );

  test(
    'late guest metadata cannot recreate entries already merged into a signed-in cart',
    () async {
      final entered = Completer<void>();
      final oldMetadata = Completer<Map<String, dynamic>>();
      final guest = _GuestStore()
        ..entries = [
          GuestCartEntry(
            medicine: Medicine.fromJson({
              'id': 'guest-sku',
              'brand_name': 'Guest medicine',
              'price': '10.00',
              'available_quantity': 10,
            }),
            quantity: 1,
          ),
        ];
      final api = _Api()
        ..respond = ((path, _) async => path == '/auth/login/'
            ? _session('customer-b')
            : <String, dynamic>{})
        ..privateResponse = (path) {
          if (path == '/medicines/guest-sku/') {
            if (!entered.isCompleted) entered.complete();
            return oldMetadata.future;
          }
          expect(path, '/cart/');
          return Future.value({
            'id': 'cart-b',
            'items': <dynamic>[],
            'subtotal': '0.00',
          });
        };
      final container = _container(api, guest: guest);
      await container.read(authProvider.future);
      final subscription = container.listen(cartProvider, (_, _) {});
      addTearDown(subscription.close);
      await entered.future;
      await container
          .read(authProvider.notifier)
          .login('customer-b@example.test', 'test-password');
      expect((await container.read(cartProvider.future)).id, 'cart-b');
      expect(guest.entries, isEmpty);
      oldMetadata.complete({
        'id': 'guest-sku',
        'brand_name': 'Guest medicine',
        'price': '10.00',
        'available_quantity': 10,
      });
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(guest.entries, isEmpty);
      expect(container.read(cartProvider).value?.id, 'cart-b');
    },
  );

  test(
    'Android nonce challenge is passed to identity and exact exchange',
    () async {
      final identity = _NonceIdentity();
      final api = _Api()
        ..respond = (path, _) async {
          if (path == '/auth/google/challenge/') {
            identity.events.add('challenge');
            return {'id': 'challenge-uuid', 'nonce': 'server-one-time-nonce'};
          }
          identity.events.add('exchange');
          return _session('customer-a');
        };
      final container = _container(api, identity: identity);
      await container.read(authProvider.future);
      await container.read(authProvider.notifier).loginWithGoogle();
      expect(identity.events, ['challenge', 'chooser', 'exchange']);
      expect(identity.attempts, 0);
      expect(identity.nonces, ['server-one-time-nonce']);
      expect(api.calls.map((call) => call.path), [
        '/auth/google/challenge/',
        '/auth/google/',
      ]);
      expect(api.calls.first.data, isEmpty);
      expect(api.calls.last.data, {
        'id_token': 'nonce-bound-token',
        'challenge_id': 'challenge-uuid',
      });
      expect(container.read(authProvider).value?.id, 'customer-a');
    },
  );

  test(
    'missing Google configuration makes no chooser or backend request',
    () async {
      final api = _Api(), identity = _Identity()..configured = false;
      final container = _container(api, identity: identity);
      await container.read(authProvider.future);
      await container.read(authProvider.notifier).loginWithGoogle();
      expect(api.calls, isEmpty);
      expect(identity.attempts, 0);
      expect(api.tokens, isNull);
      expect(
        container.read(authProvider).error,
        isA<GoogleIdentityException>().having(
          (error) => error.kind,
          'kind',
          GoogleIdentityFailure.configuration,
        ),
      );
    },
  );

  test(
    'Google user cancellation remains typed and makes no identity exchange',
    () async {
      final api = _Api();
      final identity = _Identity()
        ..authenticateResult = () async => throw const GoogleIdentityException(
          'User cancelled',
          kind: GoogleIdentityFailure.cancelled,
        );
      final container = _container(api, identity: identity);
      await container.read(authProvider.future);
      await container.read(authProvider.notifier).loginWithGoogle();
      expect(api.calls, isEmpty);
      expect(api.savedOwners, isEmpty);
      expect(
        container.read(authProvider).error,
        isA<GoogleIdentityException>().having(
          (error) => error.isCancelled,
          'cancelled',
          true,
        ),
      );
    },
  );

  test(
    'logout clears owner cache and previously selected delivery address',
    () async {
      final api = _Api()..restoredOwner = 'customer-a';
      final cache = _Cache(), push = _PushSession();
      final container = _container(api, cache: cache, push: push);
      await container.read(authProvider.future);
      expect(
        await container.read(selectedAddressIdProvider.future),
        'customer-a-home',
      );
      await container.read(authProvider.notifier).logout();
      expect(cache.clearedOwners, ['customer-a']);
      expect(push.clears, 1);
      expect(await container.read(selectedAddressIdProvider.future), isNull);
    },
  );

  testWidgets(
    'push registration failure does not reject a valid account login',
    (tester) async {
      final api = _Api()
        ..respond = (path, _) async {
          if (path == '/push/registration/') {
            throw const ApiException('Push unavailable', statusCode: 503);
          }
          return _session('customer-a');
        };
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        pushChannel,
        (call) async => switch (call.method) {
          'status' => {
            'configured': true,
            'allowed': true,
            'asked': true,
            'channels': true,
          },
          'identity' => {
            'installation_id': 'test-installation',
            'secret': 'test-secret',
          },
          'token' => 'test-fcm-token',
          _ => null,
        },
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('darmalton/push_events'),
        (_) async => null,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(pushChannel, null);
        messenger.setMockMethodCallHandler(
          const MethodChannel('darmalton/push_events'),
          null,
        );
      });
      final container = _container(api);
      await container.read(authProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: NotificationRuntime(child: Scaffold(body: Text('Review'))),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await container
          .read(authProvider.notifier)
          .login('customer-a@example.test', 'test-password');
      await tester.pumpAndSettle();
      expect(
        api.calls.map((call) => call.path),
        contains('/push/registration/'),
      );
      expect(container.read(pushRegistrationProvider), isFalse);
      expect(container.read(authProvider).hasError, isFalse);
      expect(container.read(authProvider).value?.id, 'customer-a');
      expect(api.tokens?['access'], 'customer-a-access');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
