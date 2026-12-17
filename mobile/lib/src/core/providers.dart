import 'dart:async';

import 'package:dio/dio.dart' show FormData, MultipartFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/prescription/prescription_repository.dart';
import 'api_client.dart';
import 'favorite_ledger.dart';
import 'api_endpoint_manager.dart';
import 'app_settings.dart';
import 'google_identity_service.dart';
import 'guest_session.dart';
import 'models.dart';
import 'push_session.dart';
import 'pricing_session.dart';
import 'strings.dart';

export '../features/prescription/prescription_repository.dart';
part 'cart_controller.dart';

final apiEndpointManagerProvider = Provider<ApiEndpointManager>((ref) {
  final manager = ApiEndpointManager();
  ref.onDispose(manager.dispose);
  return manager;
});
final Provider<ApiClient> apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(
    endpointManager: ref.watch(apiEndpointManagerProvider),
    onPricingData: (data) {
      if (ref.mounted) {
        ref.read(pricingRefreshProvider).observe(data);
      }
    },
  ),
);
final guestSessionStoreProvider = Provider<GuestSessionStore>(
  (ref) => SecureGuestSessionStore(),
);
final googleIdentityProvider = Provider<GoogleIdentityService>(
  (ref) => PlatformGoogleIdentityService(),
);

final offlineProvider = NotifierProvider<OfflineController, bool>(
  OfflineController.new,
);

final offlineBannerVisibleProvider =
    NotifierProvider<OfflineBannerController, bool>(
      OfflineBannerController.new,
    );

class OfflineBannerController extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;
  void dismiss() => state = false;
}

class OfflineController extends Notifier<bool> {
  @override
  bool build() => false;

  void markOffline() {
    if (state) return;
    state = true;
    ref.read(offlineBannerVisibleProvider.notifier).show();
  }

  void markOnline() {
    if (!state) return;
    state = false;
    ref.read(offlineBannerVisibleProvider.notifier).dismiss();
  }
}

// A local cart namespace is not an authenticated account. Only a current
// server response can populate authProvider or unlock any private route.
final offlineOwnerProvider = NotifierProvider<OfflineOwner, String?>(
  OfflineOwner.new,
);

class OfflineOwner extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? owner) => state = owner;
}

final authProvider = AsyncNotifierProvider<AuthController, User?>(
  AuthController.new,
);

// Only a confirmed server session can expose this customer's search or view
// history. An offline cart owner cannot grant access to these records.
final _historyOwnerProvider = NotifierProvider<_HistoryOwner, String?>(
  _HistoryOwner.new,
);

class _HistoryOwner extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

class AuthController extends AsyncNotifier<User?> {
  ApiClient get _api => ref.read(apiClientProvider);
  GoogleIdentityService get _google => ref.read(googleIdentityProvider);
  int _authenticationGeneration = 0;
  bool _authenticating = false;
  bool _endingSession = false;
  String? _sessionOwner;

  void _showOwner(String? id) =>
      ref.read(_historyOwnerProvider.notifier).set(id);

  bool _isCurrent(int generation) =>
      ref.mounted && generation == _authenticationGeneration;

  void _invalidatePrivateState() {
    // Address/notification providers already rebuild when auth changes.
    // Invalidating dependents here creates a circular dependency in Riverpod.
    ref.invalidate(ordersProvider);
    ref.invalidate(orderProvider);
    ref.invalidate(prescriptionsProvider);
  }

  Future<void> _authenticate(
    Future<Map<String, dynamic>> Function() operation,
  ) async {
    if (_authenticating || _endingSession) return;
    _authenticating = true;
    final generation = ++_authenticationGeneration;
    _showOwner(null);
    state = const AsyncLoading();
    try {
      final payload = await operation();
      if (!_isCurrent(generation)) return;
      final user = User.fromJson(payload['user'] as Map<String, dynamic>);
      final previousOwner = _sessionOwner ?? ref.read(offlineOwnerProvider);
      if (previousOwner != null && previousOwner != user.id) {
        await ref.read(pushSessionProvider).clear(_api);
        await ref.read(localCacheProvider).clearPrivateCache(previousOwner);
        await ref.read(cartDraftStoreProvider).clear(previousOwner);
        if (!_isCurrent(generation)) return;
      }
      await _api.saveTokens(payload);
      if (!_isCurrent(generation)) return;
      await _applyPreferredLanguage(user);
      if (!_isCurrent(generation)) return;
      _sessionOwner = user.id;
      ref.read(offlineOwnerProvider.notifier).set(null);
      await ref.read(localCacheProvider).rememberOwner(user.id);
      if (!_isCurrent(generation)) return;
      _invalidatePrivateState();
      _showOwner(user.id);
      state = AsyncData(user);
    } catch (error, stack) {
      if (_isCurrent(generation)) state = AsyncError(error, stack);
    } finally {
      if (_isCurrent(generation)) _authenticating = false;
    }
  }

  @override
  Future<User?> build() async {
    final generation = _authenticationGeneration;
    try {
      final response = await _api.get<Map<String, dynamic>>('/auth/me/');
      if (!_isCurrent(generation)) return state.value;
      final user = User.fromJson(response.data!);
      await _applyPreferredLanguage(user);
      if (!_isCurrent(generation)) return state.value;
      _sessionOwner = user.id;
      ref.read(offlineOwnerProvider.notifier).set(null);
      await ref.read(localCacheProvider).rememberOwner(user.id);
      if (_isCurrent(generation)) _showOwner(user.id);
      return _isCurrent(generation) ? user : state.value;
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return state.value;
      final store = ref.read(localCacheProvider);
      _showOwner(null);
      if (error.statusCode == null || (error.statusCode ?? 0) >= 500) {
        final owner = await store.previousOwner();
        if (!_isCurrent(generation)) return state.value;
        ref.read(offlineOwnerProvider.notifier).set(owner);
        ref.read(offlineProvider.notifier).markOffline();
      } else if ({401, 403}.contains(error.statusCode)) {
        ref.read(offlineOwnerProvider.notifier).set(null);
        await store.rememberOwner(null);
      }
      return _isCurrent(generation) ? null : state.value;
    }
  }

  Future<void> login(String email, String password) => _authenticate(() async {
    final response = await _api.post<Map<String, dynamic>>(
      '/auth/login/',
      data: {'email': email, 'password': password},
    );
    return response.data!;
  });

  Future<void> register(Map<String, dynamic> data) => _authenticate(() async {
    final response = await _api.post<Map<String, dynamic>>(
      '/auth/register/',
      data: data,
    );
    if (response.data?['verification_required'] == true) {
      throw const ApiException(
        'Verification required',
        code: 'email_verification_required',
      );
    }
    return response.data!;
  });

  Future<void> loginWithGoogle() => _authenticate(() async {
    final generation = _authenticationGeneration;
    final identity = _google;
    if (!identity.isConfigured) {
      throw const GoogleIdentityException(
        'Google sign-in is not configured.',
        kind: GoogleIdentityFailure.configuration,
      );
    }
    String? challengeId;
    String idToken;
    if (identity is NonceGoogleIdentityService && identity.supportsNonce) {
      final challenge = await _api.post<Map<String, dynamic>>(
        '/auth/google/challenge/',
        data: const {},
      );
      challengeId = challenge.data!['id'] as String;
      if (!_isCurrent(generation)) {
        throw const ApiException('Sign-in superseded');
      }
      idToken = await identity.authenticateWithNonce(
        challenge.data!['nonce'] as String,
      );
    } else {
      idToken = await identity.authenticate();
    }
    if (!_isCurrent(generation)) throw const ApiException('Sign-in superseded');
    final response = await _api.post<Map<String, dynamic>>(
      '/auth/google/',
      data: {'id_token': idToken, 'challenge_id': ?challengeId},
    );
    return response.data!;
  });

  Future<void> cancelAuthentication() async {
    // Leaving a failed attempt must restore the guest context as well.
    if (!_authenticating && !state.hasError) return;
    if (_sessionOwner != null) {
      await logout();
      return;
    }
    ++_authenticationGeneration;
    _authenticating = false;
    _endingSession = true;
    try {
      if (_sessionOwner == null) await _api.clearTokens();
      state = const AsyncData(null);
    } finally {
      _endingSession = false;
    }
  }

  Future<void> updateProfile({
    required String firstName,
    required String lastName,
    required String phone,
  }) async {
    final current = state.value;
    if (current == null || state.isLoading || state.hasError) {
      throw const ApiException('Authentication required', statusCode: 401);
    }
    final response = await _api.patch<Map<String, dynamic>>(
      '/auth/me/',
      data: {
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'phone': phone.trim(),
      },
    );
    final updated = User.fromJson(response.data!);
    // A late save must not restore an account after logout or a user switch.
    if (state.isLoading ||
        state.hasError ||
        state.value?.id != current.id ||
        updated.id != current.id) {
      throw const ApiException('Profile request superseded', statusCode: 401);
    }
    state = AsyncData(updated);
  }

  Future<void> updatePreferredLanguage(String languageCode) async {
    final current = state.value;
    if (current == null) return;
    final generation = _authenticationGeneration;
    final store = ref.read(localCacheProvider);
    await store.rememberPendingLanguage(current.id, languageCode);
    if (!_isCurrent(generation)) return;
    final response = await _api.patch<Map<String, dynamic>>(
      '/auth/me/',
      data: {
        'preferred_language': const {'en', 'fa', 'ps'}.contains(languageCode)
            ? languageCode
            : 'fa',
      },
    );
    final updated = User.fromJson(response.data!);
    if (_isCurrent(generation) &&
        state.value?.id == current.id &&
        updated.id == current.id) {
      if (updated.preferredLanguage == languageCode) {
        await store.clearPendingLanguage(current.id, languageCode);
      }
      if (_isCurrent(generation)) state = AsyncData(updated);
    }
  }

  Future<void> updateAvatar(List<int>? pixels) async {
    final owner = state.value?.id;
    final generation = _authenticationGeneration;
    if (owner == null || !_isCurrent(generation)) {
      throw const ApiException('Authentication required', statusCode: 401);
    }
    const path = '/auth/me/avatar/';
    final Map<String, dynamic> payload;
    if (pixels == null) {
      await _api.delete(path);
      if (!_isCurrent(generation)) return;
      payload = (await _api.get<Map<String, dynamic>>('/auth/me/')).data!;
    } else {
      payload = (await _api.post<Map<String, dynamic>>(
        path,
        data: FormData.fromMap({
          'image': MultipartFile.fromBytes(pixels, filename: 'avatar'),
        }),
      )).data!;
    }
    final updated = User.fromJson(payload);
    if (_isCurrent(generation) &&
        state.value?.id == owner &&
        updated.id == owner) {
      state = AsyncData(updated);
    }
  }

  Future<void> _applyPreferredLanguage(User user) async {
    final settings = await ref.read(appSettingsProvider.future);
    if (!ref.mounted) return;
    final pending = await ref.read(localCacheProvider).pendingLanguage(user.id);
    if (pending != null || !ref.mounted) return;
    if (settings.languageCode != user.preferredLanguage) {
      await ref
          .read(appSettingsProvider.notifier)
          .save(settings.copyWith(languageCode: user.preferredLanguage));
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.post(
      '/auth/me/change-password/',
      data: {'current_password': currentPassword, 'new_password': newPassword},
    );
  }

  Future<void> deactivateAccount({
    required String currentPassword,
    required String confirmation,
  }) async {
    await _api.post(
      '/auth/me/request-deletion/',
      data: {
        'current_password': currentPassword,
        'confirmation': confirmation.trim(),
      },
    );
    ++_authenticationGeneration;
    _authenticating = false;
    _showOwner(null);
    final userId =
        state.value?.id ?? _sessionOwner ?? ref.read(offlineOwnerProvider);
    ref.read(offlineOwnerProvider.notifier).set(null);
    await ref.read(localCacheProvider).rememberOwner(null);
    await ref.read(pushSessionProvider).clear(_api);
    if (userId != null) {
      await ref.read(localCacheProvider).clearPrivateCache(userId);
      await ref.read(cartDraftStoreProvider).clear(userId);
    }
    await _api.clearTokens();
    await _google.signOut();
    _sessionOwner = null;
    _invalidatePrivateState();
    state = const AsyncData(null);
  }

  Future<void> logout() async {
    if (_endingSession) return;
    _endingSession = true;
    ++_authenticationGeneration;
    _showOwner(null);
    await _api.revokeRefreshToken();
    _authenticating = false;
    final userId =
        state.value?.id ?? _sessionOwner ?? ref.read(offlineOwnerProvider);
    ref.read(offlineOwnerProvider.notifier).set(null);
    await ref.read(localCacheProvider).rememberOwner(null);
    await ref.read(pushSessionProvider).clear(_api);
    if (userId != null) {
      await ref.read(localCacheProvider).clearPrivateCache(userId);
      await ref.read(cartDraftStoreProvider).clear(userId);
    }
    await _api.clearTokens();
    await _google.signOut();
    _sessionOwner = null;
    _invalidatePrivateState();
    state = const AsyncData(null);
    _endingSession = false;
  }

  Future<void> sessionExpired() async {
    if (_endingSession) return;
    _endingSession = true;
    ++_authenticationGeneration;
    _authenticating = false;
    _showOwner(null);
    final userId =
        state.value?.id ?? _sessionOwner ?? ref.read(offlineOwnerProvider);
    ref.read(offlineOwnerProvider.notifier).set(null);
    await ref.read(localCacheProvider).rememberOwner(null);
    await ref.read(pushSessionProvider).clear(_api);
    if (userId != null) {
      await ref.read(localCacheProvider).clearPrivateCache(userId);
      await ref.read(cartDraftStoreProvider).clear(userId);
    }
    await _api.clearTokens();
    _sessionOwner = null;
    _invalidatePrivateState();
    state = const AsyncData(null);
    _endingSession = false;
  }
}

class CatalogueQuery {
  const CatalogueQuery({
    this.collection = '',
    this.search = '',
    this.offers = false,
    this.category = '',
    this.shopperCategory = '',
    this.manufacturer = '',
    this.prescriptionRequired,
    this.inStock,
    this.minPrice,
    this.maxPrice,
    this.ordering = 'name',
  });
  final String search;
  final String collection;
  final bool offers;
  final String category;
  final String shopperCategory;
  final String manufacturer;
  final bool? prescriptionRequired;
  final bool? inStock;
  final double? minPrice;
  final double? maxPrice;
  final String ordering;

  bool get hasLiveFilters =>
      collection.isNotEmpty ||
      shopperCategory.isNotEmpty ||
      offers ||
      manufacturer.isNotEmpty ||
      prescriptionRequired != null ||
      inStock != null ||
      minPrice != null ||
      maxPrice != null ||
      ordering != 'name';

  @override
  bool operator ==(Object other) =>
      other is CatalogueQuery &&
      other.collection == collection &&
      other.search == search &&
      other.offers == offers &&
      other.category == category &&
      other.shopperCategory == shopperCategory &&
      other.manufacturer == manufacturer &&
      other.prescriptionRequired == prescriptionRequired &&
      other.inStock == inStock &&
      other.minPrice == minPrice &&
      other.maxPrice == maxPrice &&
      other.ordering == ordering;

  @override
  int get hashCode => Object.hash(
    collection,
    search,
    offers,
    category,
    shopperCategory,
    manufacturer,
    prescriptionRequired,
    inStock,
    minPrice,
    maxPrice,
    ordering,
  );
}

typedef ManufacturerOption = ({
  String id,
  String name,
  String nameDari,
  String namePashto,
  String logoUrl,
  String countryCode,
});

final manufacturersProvider = FutureProvider<List<ManufacturerOption>>((
  ref,
) async {
  final response = await ref
      .read(apiClientProvider)
      .get<List<dynamic>>('/manufacturers/');
  return response.data!
      .map(
        (item) => (
          id: (item as Map<String, dynamic>)['id'] as String,
          name: item['name'] as String,
          nameDari: item['name_dari'] as String? ?? '',
          namePashto: item['name_pashto'] as String? ?? '',
          logoUrl: item['logo_url'] as String? ?? '',
          countryCode: item['country_code'] as String? ?? '',
        ),
      )
      .toList();
});

final categoriesProvider = StreamProvider<List<Category>>((ref) async* {
  final cache = ref.read(localCacheProvider);
  final cached = await cache.readCategories();
  if (!ref.mounted) return;
  if (cached.isNotEmpty) yield cached;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<List<dynamic>>('/categories/', skipAuthorization: true);
    final fresh = response.data!
        .map((item) => Category.fromJson(item as Map<String, dynamic>))
        .toList();
    await cache.writeCategories(fresh);
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException catch (error) {
    if (error.statusCode != null || !ref.mounted) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    if (cached.isEmpty) rethrow;
  }
});

final promotionalBannersProvider = StreamProvider<List<PromotionalBanner>>((
  ref,
) async* {
  if (!ref.mounted) return;
  final cache = ref.read(localCacheProvider);
  final endpointManager = ref.read(apiEndpointManagerProvider);
  final cached = normalizePromotionalBanners(
    (await cache.readPromotionalBanners()).map(
      (banner) => banner.copyWith(
        imageUrl: endpointManager.resolvePublicApiUrl(banner.imageUrl),
      ),
    ),
  );
  if (cached.isNotEmpty && ref.mounted) yield cached;
  if (!ref.mounted) return;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(
          '/cms/banners/',
          skipAuthorization: true,
          query: {
            'channel': 'app',
            'placement': 'HOME_HERO',
            'ordering': 'display_order',
            'page_size': 10,
          },
        );
    if (!ref.mounted) return;
    final fresh = normalizePromotionalBanners(
      (response.data!['results'] as List<dynamic>).map((item) {
        final banner = PromotionalBanner.fromJson(item as Map<String, dynamic>);
        return banner.copyWith(
          imageUrl: ApiEndpointManager.rebasePublicApiUrl(
            banner.imageUrl,
            apiBaseUrl: response.requestOptions.baseUrl,
          ),
        );
      }),
    );
    await cache.writePromotionalBanners(fresh);
    if (!ref.mounted) return;
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException catch (error) {
    if (error.statusCode != null || !ref.mounted) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    if (cached.isEmpty) rethrow;
  }
});

final healthArticlesProvider = StreamProvider<List<HealthArticle>>((
  ref,
) async* {
  final cache = ref.read(localCacheProvider);
  final cached = normalizeHealthArticles(await cache.readHealthArticles());
  if (cached.isNotEmpty) yield cached;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(
          '/cms/health-articles/',
          skipAuthorization: true,
          query: {'ordering': 'display_order', 'page_size': 12},
        );
    final fresh = normalizeHealthArticles(
      (response.data!['results'] as List<dynamic>).map(
        (item) => HealthArticle.fromJson(item as Map<String, dynamic>),
      ),
    );
    await cache.writeHealthArticles(fresh);
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException catch (error) {
    if (error.statusCode != null || !ref.mounted) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    if (cached.isEmpty) rethrow;
  }
});

final medicinesProvider = StreamProvider.family<List<Medicine>, CatalogueQuery>(
  (ref, query) async* {
    ref.watch(pricingRevisionProvider);
    final cache = ref.read(localCacheProvider);
    final cached = await cache.readMedicines(
      search: query.search,
      category: query.category,
    );
    if (cached.isNotEmpty && !query.hasLiveFilters) {
      yield groupMedicineFamilies(cached);
    }
    try {
      final response = await ref
          .read(apiClientProvider)
          .get<Map<String, dynamic>>(
            '/medicines/',
            query: {
              if (query.search.isNotEmpty) 'search': query.search,
              if (query.category.isNotEmpty) 'category': query.category,
              if (query.shopperCategory.isNotEmpty)
                'shopper_category': query.shopperCategory,
              if (query.collection.isNotEmpty) 'collection': query.collection,
              if (query.manufacturer.isNotEmpty)
                'manufacturer': query.manufacturer,
              if (query.prescriptionRequired != null)
                'prescription_required': query.prescriptionRequired,
              if (query.inStock != null) 'in_stock': query.inStock,
              if (query.minPrice != null) 'min_price': query.minPrice,
              if (query.maxPrice != null) 'max_price': query.maxPrice,
              'ordering': query.ordering,
              'family_listing': true,
              'include_variants': false,
              if (query.offers) 'offers': true,
            },
          );
      final fresh = (response.data!['results'] as List<dynamic>)
          .map((item) => Medicine.fromJson(item as Map<String, dynamic>))
          .toList();
      if (!query.hasLiveFilters) {
        await cache.writeMedicines(
          fresh,
          search: query.search,
          category: query.category,
        );
      }
      ref.read(offlineProvider.notifier).markOnline();
      yield groupMedicineFamilies(fresh);
    } on ApiException catch (error) {
      if (error.statusCode != null || !ref.mounted) rethrow;
      ref.read(offlineProvider.notifier).markOffline();
      if (cached.isEmpty || query.hasLiveFilters) rethrow;
    }
  },
);

final medicineProvider = StreamProvider.family<Medicine, String>((
  ref,
  id,
) async* {
  ref.watch(pricingRevisionProvider);
  final cache = ref.read(localCacheProvider);
  final cachedItems = await cache.readMedicines();
  final cached = cachedItems.where((item) => item.id == id).firstOrNull;
  if (cached != null) yield cached;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>('/medicines/$id/');
    final fresh = Medicine.fromJson(response.data!);
    final merged = [...cachedItems.where((item) => item.id != id), fresh];
    await cache.writeMedicines(merged);
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException catch (error) {
    if (error.statusCode != null || !ref.mounted) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    if (cached == null) rethrow;
  }
});

final favoritesProvider =
    AsyncNotifierProvider<FavoritesController, Set<String>>(
      FavoritesController.new,
    );

class FavoritesController extends AsyncNotifier<Set<String>> {
  Future<void> _writes = Future.value();
  String? get _owner =>
      ref.read(authProvider).value?.id ?? ref.read(offlineOwnerProvider);
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _writes.then((_) => operation());
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<Set<String>> build() {
    final owner =
        ref.watch(authProvider.select((auth) => auth.value?.id)) ??
        ref.watch(offlineOwnerProvider);
    ref.listen(offlineProvider, (wasOffline, offline) {
      if (wasOffline == true && !offline && owner != null) unawaited(refresh());
    });
    return _serial(() => _load(owner));
  }

  Future<Set<String>> _load(String? owner) async {
    final cache = ref.read(localCacheProvider);
    if (owner == null) return cache.readFavoriteIds();
    final ledger = await cache.readFavoriteLedger();
    final account = ledger.claim(owner);
    await cache.writeFavoriteLedger(ledger);
    await _sync(owner, ledger, account);
    return {...account.ids};
  }

  Future<void> _sync(
    String owner,
    FavoriteLedger ledger,
    FavoriteAccount account,
  ) async {
    final api = ref.read(apiClientProvider),
        cache = ref.read(localCacheProvider);
    try {
      do {
        if (!ref.mounted ||
            ref.read(authProvider).value?.id != owner ||
            ref.read(offlineProvider)) {
          return;
        }
        final add = account.add.take(500).toSet(),
            remove = account.remove.take(500).toSet();
        final ids = await api.syncFavoriteIds(owner, add: add, remove: remove);
        account.add.removeAll(add);
        account.remove.removeAll(remove);
        account.ids = {...ids, ...account.add}..removeAll(account.remove);
        await cache.writeFavoriteLedger(ledger);
      } while (account.add.isNotEmpty || account.remove.isNotEmpty);
    } on ApiException {
      // Keep the persisted delta until the next successful fetch or mutation.
    }
  }

  Future<void> refresh() async {
    final owner = _owner;
    if (owner == null) return;
    await _serial(() async {
      final ids = await _load(owner);
      if (ref.mounted && _owner == owner) state = AsyncData(ids);
    });
  }

  Future<void> toggle(String medicineId) => _enqueue((next) {
    if (!next.add(medicineId)) next.remove(medicineId);
  });

  Future<void> _enqueue(
    void Function(Set<String>) change, {
    Future<void> Function()? prepare,
  }) {
    final owner = _owner, cache = ref.read(localCacheProvider);
    return _serial(() async {
      if (!ref.mounted || _owner != owner) return;
      await prepare?.call();
      if (owner == null) {
        final next = {...await cache.readFavoriteIds()};
        change(next);
        await cache.writeFavoriteIds(next);
        if (ref.mounted && _owner == null) state = AsyncData(next);
        return;
      }
      final ledger = await cache.readFavoriteLedger(),
          account = ledger.claim(owner);
      final next = {...account.ids};
      change(next);
      account.change(next);
      await cache.writeFavoriteLedger(ledger);
      if (ref.mounted && _owner == owner) state = AsyncData({...next});
      await _sync(owner, ledger, account);
      if (ref.mounted && _owner == owner) state = AsyncData({...account.ids});
    });
  }

  Future<void> toggleSku(Medicine medicine) => _enqueue(
    (next) {
      if (!next.add(medicine.id)) next.remove(medicine.id);
    },
    prepare: () =>
        ref.read(localCacheProvider).rememberFavoriteMetadata(medicine),
  );

  Future<void> toggleFamily(Medicine medicine) async {
    await _enqueue(
      (next) {
        final ids = medicine.variants.map((m) => m.id).toSet()
          ..add(medicine.id);
        if (next.any(ids.contains)) {
          next.removeAll(ids);
        } else {
          next.add(medicine.id);
        }
      },
      prepare: () =>
          ref.read(localCacheProvider).rememberFavoriteMetadata(medicine),
    );
  }
}

final recentSearchesProvider =
    AsyncNotifierProvider<RecentSearchesController, List<String>>(
      RecentSearchesController.new,
    );

class RecentSearchesController extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() => ref
      .read(localCacheProvider)
      .searchesFor(ref.watch(_historyOwnerProvider));

  Future<void> remember(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return;
    final owner = ref.read(_historyOwnerProvider);
    final settings = await ref.read(appSettingsProvider.future);
    if (!ref.mounted || !settings.rememberSearches) return;
    if (state.isLoading) await future;
    if (!ref.mounted || owner != ref.read(_historyOwnerProvider)) return;
    final next = [
      normalized,
      ...?state.value?.where(
        (item) => item.toLowerCase() != normalized.toLowerCase(),
      ),
    ].take(8).toList();
    state = AsyncData(next);
    await ref.read(localCacheProvider).saveSearchesFor(owner, next);
  }

  Future<void> clear() async {
    state = const AsyncData([]);
    await ref
        .read(localCacheProvider)
        .saveSearchesFor(ref.read(_historyOwnerProvider), const []);
  }
}

final recentlyViewedProvider =
    AsyncNotifierProvider<RecentlyViewedController, List<String>>(
      RecentlyViewedController.new,
    );

class RecentlyViewedController extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() =>
      ref.read(localCacheProvider).viewsFor(ref.watch(_historyOwnerProvider));

  Future<void> remember(String medicineId) async {
    final owner = ref.read(_historyOwnerProvider);
    if (state.isLoading) await future;
    if (!ref.mounted || owner != ref.read(_historyOwnerProvider)) return;
    final next = [
      medicineId,
      ...?state.value?.where((id) => id != medicineId),
    ].take(8).toList();
    state = AsyncData(next);
    await ref.read(localCacheProvider).saveViewsFor(owner, next);
  }

  Future<void> clear() async {
    state = const AsyncData([]);
    await ref
        .read(localCacheProvider)
        .saveViewsFor(ref.read(_historyOwnerProvider), const []);
  }
}

final guestAccountPromptProvider =
    AsyncNotifierProvider<GuestAccountPromptController, bool>(
      GuestAccountPromptController.new,
    );

class GuestAccountPromptController extends AsyncNotifier<bool> {
  GuestSessionStore get _store => ref.read(guestSessionStoreProvider);

  @override
  Future<bool> build() async {
    final user = await ref.watch(authProvider.future);
    if (user != null || ref.read(offlineOwnerProvider) != null) return false;
    return !await _store.hasSeenAccountPrompt();
  }

  Future<void> markSeen() async {
    await _store.markAccountPromptSeen();
    state = const AsyncData(false);
  }
}

bool _privateRequestIsCurrent(Ref ref, String? owner, int generation) =>
    ref.mounted &&
    ref.read(authProvider.notifier)._authenticationGeneration == generation &&
    ref.read(authProvider).value?.id == owner;

final addressesProvider = StreamProvider<List<Address>>((ref) async* {
  final user = await ref.watch(authProvider.future);
  if (user == null) {
    yield const [];
    return;
  }
  final cache = ref.read(localCacheProvider);
  final generation = ref.read(authProvider.notifier)._authenticationGeneration;
  final cached = await cache.readAddresses(user.id);
  if (!_privateRequestIsCurrent(ref, user.id, generation)) return;
  if (cached.isNotEmpty) yield cached;
  try {
    final fresh = <Address>[];
    var page = 1;
    while (true) {
      final response = await ref
          .read(apiClientProvider)
          .get<Map<String, dynamic>>(
            '/addresses/',
            query: page == 1 ? null : {'page': page},
          );
      if (!_privateRequestIsCurrent(ref, user.id, generation)) return;
      fresh.addAll(
        (response.data!['results'] as List<dynamic>).map(
          (item) => Address.fromJson(item as Map<String, dynamic>),
        ),
      );
      if (response.data!['next'] == null) break;
      page++;
    }
    if (!_privateRequestIsCurrent(ref, user.id, generation)) return;
    await cache.writeAddresses(user.id, fresh);
    if (!_privateRequestIsCurrent(ref, user.id, generation)) {
      await cache.clearPrivateCache(user.id);
      return;
    }
    final selectedId = await cache.readSelectedAddressId(user.id);
    if (!_privateRequestIsCurrent(ref, user.id, generation)) return;
    final selectedStillExists = fresh.any((item) => item.id == selectedId);
    final defaultAddress = fresh.where((item) => item.isDefault).firstOrNull;
    if (!selectedStillExists && defaultAddress != null) {
      await cache.writeSelectedAddressId(user.id, defaultAddress.id);
    }
    if (!_privateRequestIsCurrent(ref, user.id, generation)) {
      await cache.clearPrivateCache(user.id);
      return;
    }
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException catch (error) {
    if (!_privateRequestIsCurrent(ref, user.id, generation)) return;
    if (error.statusCode == 401) {
      await ref.read(authProvider.notifier).sessionExpired();
      return;
    }
    ref.read(offlineProvider.notifier).markOffline();
    if (cached.isEmpty) rethrow;
  }
});

final selectedAddressIdProvider = FutureProvider<String?>((ref) async {
  final user = await ref.watch(authProvider.future);
  if (user == null) return null;
  return ref.read(localCacheProvider).readSelectedAddressId(user.id);
});

// A delayed response and a 401 from a previous session must both be
// discarded before touching the current customer's providers.
Future<T> _privateGet<T>(
  Ref ref,
  String path,
  T Function(Map<String, dynamic>) decode,
) async {
  final owner = ref.read(authProvider).value?.id;
  final generation = ref.read(authProvider.notifier)._authenticationGeneration;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(path);
    if (!_privateRequestIsCurrent(ref, owner, generation)) {
      throw const ApiException('Request superseded');
    }
    return decode(response.data!);
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        _privateRequestIsCurrent(ref, owner, generation)) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
}

final ordersProvider = FutureProvider<List<Order>>(
  (ref) => _privateGet(
    ref,
    '/orders/',
    (data) => (data['results'] as List<dynamic>)
        .map((item) => Order.fromJson(item as Map<String, dynamic>))
        .toList(),
  ),
);

final orderProvider = FutureProvider.family<Order, String>(
  (ref, id) => _privateGet(ref, '/orders/$id/', Order.fromJson),
);

final prescriptionsProvider = FutureProvider<List<Prescription>>(
  (ref) => _privateGet(
    ref,
    '/prescriptions/',
    (data) => (data['results'] as List<dynamic>)
        .map((item) => Prescription.fromJson(item as Map<String, dynamic>))
        .toList(),
  ),
);

final notificationsProvider = FutureProvider<List<AppNotification>>((
  ref,
) async {
  final user = await ref.watch(authProvider.future);
  if (user == null) return const [];
  final generation = ref.read(authProvider.notifier)._authenticationGeneration;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>('/notifications/');
    if (!_privateRequestIsCurrent(ref, user.id, generation)) {
      throw const ApiException('Request superseded');
    }
    return (response.data!['results'] as List<dynamic>? ?? [])
        .map((item) => AppNotification.fromJson(item as Map<String, dynamic>))
        .toList();
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        _privateRequestIsCurrent(ref, user.id, generation)) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
});

class NotificationActions {
  const NotificationActions(this.ref);

  final Ref ref;

  Future<void> markRead(String id) async {
    await ref
        .read(apiClientProvider)
        .post('/notifications/$id/read/', data: const {});
    ref.invalidate(notificationsProvider);
  }

  Future<void> markAllRead() async {
    await ref
        .read(apiClientProvider)
        .post('/notifications/read-all/', data: const {});
    ref.invalidate(notificationsProvider);
  }
}

final notificationActionsProvider = Provider(NotificationActions.new);

final prescriptionRepositoryProvider = Provider<PrescriptionRepositoryBase>(
  (ref) => PrescriptionRepository(ref.read(apiClientProvider)),
);
