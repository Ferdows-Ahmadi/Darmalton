import 'dart:async';

import 'package:dio/dio.dart' show FormData, MultipartFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final authProvider = AsyncNotifierProvider<AuthController, User?>(
  AuthController.new,
);

class AuthController extends AsyncNotifier<User?> {
  ApiClient get _api => ref.read(apiClientProvider);
  GoogleIdentityService get _google => ref.read(googleIdentityProvider);
  int _authenticationGeneration = 0;
  bool _authenticating = false;
  bool _endingSession = false;
  String? _sessionOwner;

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
    state = const AsyncLoading();
    try {
      final payload = await operation();
      if (!_isCurrent(generation)) return;
      final user = User.fromJson(payload['user'] as Map<String, dynamic>);
      final previousOwner = _sessionOwner;
      if (previousOwner != null && previousOwner != user.id) {
        await ref.read(pushSessionProvider).clear(_api);
        await ref.read(localCacheProvider).clearPrivateCache(previousOwner);
        if (!_isCurrent(generation)) return;
      }
      await _api.saveTokens(payload);
      if (!_isCurrent(generation)) return;
      await _applyPreferredLanguage(user);
      if (!_isCurrent(generation)) return;
      _sessionOwner = user.id;
      _invalidatePrivateState();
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
      return user;
    } on ApiException {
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
      state = AsyncData(updated);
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
    if (user.preferredLanguage == 'ps') return;
    final settings = await ref.read(appSettingsProvider.future);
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
    final userId = state.value?.id ?? _sessionOwner;
    await ref.read(pushSessionProvider).clear(_api);
    if (userId != null) {
      await ref.read(localCacheProvider).clearPrivateCache(userId);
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
    await _api.revokeRefreshToken();
    _authenticating = false;
    final userId = state.value?.id ?? _sessionOwner;
    await ref.read(pushSessionProvider).clear(_api);
    if (userId != null) {
      await ref.read(localCacheProvider).clearPrivateCache(userId);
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
    final userId = state.value?.id ?? _sessionOwner;
    await ref.read(pushSessionProvider).clear(_api);
    if (userId != null) {
      await ref.read(localCacheProvider).clearPrivateCache(userId);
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
          logoUrl: item['logo_url'] as String? ?? '',
          countryCode: item['country_code'] as String? ?? '',
        ),
      )
      .toList();
});

final categoriesProvider = StreamProvider<List<Category>>((ref) async* {
  final cache = ref.read(localCacheProvider);
  final cached = await cache.readCategories();
  if (cached.isNotEmpty) yield cached;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<List<dynamic>>('/categories/');
    final fresh = response.data!
        .map((item) => Category.fromJson(item as Map<String, dynamic>))
        .toList();
    await cache.writeCategories(fresh);
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException {
    ref.read(offlineProvider.notifier).markOffline();
    if (cached.isEmpty) rethrow;
  }
});

final promotionalBannersProvider = StreamProvider<List<PromotionalBanner>>((
  ref,
) async* {
  final cache = ref.read(localCacheProvider);
  final endpointManager = ref.read(apiEndpointManagerProvider);
  final cached = normalizePromotionalBanners(
    (await cache.readPromotionalBanners()).map(
      (banner) => banner.copyWith(
        imageUrl: endpointManager.resolvePublicApiUrl(banner.imageUrl),
      ),
    ),
  );
  if (cached.isNotEmpty) yield cached;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(
          '/cms/banners/',
          skipAuthorization: true,
          query: {
            'placement': 'HOME_HERO',
            'ordering': 'display_order',
            'page_size': 10,
          },
        );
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
    ref.read(offlineProvider.notifier).markOnline();
    yield fresh;
  } on ApiException {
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
  } on ApiException {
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
    } on ApiException {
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
  } on ApiException {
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
  String? get _owner => ref.read(authProvider).value?.id;
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _writes.then((_) => operation());
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<Set<String>> build() {
    final owner = ref.watch(authProvider.select((auth) => auth.value?.id));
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
        if (!ref.mounted || _owner != owner) return;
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
  Future<List<String>> build() =>
      ref.read(localCacheProvider).readRecentSearches();

  Future<void> remember(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return;
    final settings = ref.read(appSettingsProvider).value;
    if (settings?.rememberSearches == false) return;
    final next = [
      normalized,
      ...?state.value?.where(
        (item) => item.toLowerCase() != normalized.toLowerCase(),
      ),
    ].take(8).toList();
    state = AsyncData(next);
    await ref.read(localCacheProvider).writeRecentSearches(next);
  }

  Future<void> clear() async {
    state = const AsyncData([]);
    await ref.read(localCacheProvider).writeRecentSearches(const []);
  }
}

final recentlyViewedProvider =
    AsyncNotifierProvider<RecentlyViewedController, List<String>>(
      RecentlyViewedController.new,
    );

class RecentlyViewedController extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() =>
      ref.read(localCacheProvider).readRecentlyViewedIds();

  Future<void> remember(String medicineId) async {
    final next = [
      medicineId,
      ...?state.value?.where((id) => id != medicineId),
    ].take(8).toList();
    state = AsyncData(next);
    await ref.read(localCacheProvider).writeRecentlyViewedIds(next);
  }
}

final cartProvider = AsyncNotifierProvider<CartController, Cart>(
  CartController.new,
);

class CartController extends AsyncNotifier<Cart> {
  ApiClient get _api => ref.read(apiClientProvider);
  GuestSessionStore get _guestStore => ref.read(guestSessionStoreProvider);

  @override
  Future<Cart> build() async {
    final user = await ref.watch(authProvider.future);
    if (user == null) return _loadGuest();
    await _synchronizeGuestCart();
    return _loadServer();
  }

  Future<Cart> _loadServer() async {
    final owner = ref.read(authProvider).value?.id;
    final generation = ref
        .read(authProvider.notifier)
        ._authenticationGeneration;
    try {
      final response = await _api.get<Map<String, dynamic>>('/cart/');
      if (!_privateRequestIsCurrent(ref, owner, generation)) {
        throw const ApiException('Request superseded');
      }
      final cart = Cart.fromJson(response.data!);
      if (cart.branchId.isNotEmpty && _api.pricingBranchId != cart.branchId) {
        _api.pricingBranchId = cart.branchId;
        // Include first discovery: anonymous browsing may already have default
        // branch quotes. Refresh public consumers without another Cart request.
        scheduleMicrotask(() {
          if (_privateRequestIsCurrent(ref, owner, generation) &&
              _api.pricingBranchId == cart.branchId) {
            ref.read(pricingRevisionProvider.notifier).refresh();
          }
        });
      }
      return cart;
    } on ApiException catch (error) {
      if (error.statusCode == 401 &&
          _privateRequestIsCurrent(ref, owner, generation)) {
        await ref.read(authProvider.notifier).sessionExpired();
      }
      rethrow;
    }
  }

  Future<Cart> _loadGuest() async {
    final owner = ref.read(authProvider).value?.id;
    final generation = ref
        .read(authProvider.notifier)
        ._authenticationGeneration;
    final cachedEntries = await _guestStore.loadCart();
    final entries = <GuestCartEntry>[];
    var networkFailed = false;
    for (final entry in cachedEntries) {
      if (!_privateRequestIsCurrent(ref, owner, generation)) {
        throw const ApiException('Request superseded');
      }
      try {
        final response = await _api.get<Map<String, dynamic>>(
          '/medicines/${entry.medicine.id}/',
        );
        entries.add(
          entry.copyWith(medicine: Medicine.fromJson(response.data!)),
        );
      } on ApiException {
        networkFailed = true;
        entries.add(entry);
      }
    }
    if (!_privateRequestIsCurrent(ref, owner, generation)) {
      throw const ApiException('Request superseded');
    }
    if (entries.isNotEmpty) {
      await _guestStore.saveCart(entries);
      if (!_privateRequestIsCurrent(ref, owner, generation)) {
        throw const ApiException('Request superseded');
      }
      if (networkFailed) {
        ref.read(offlineProvider.notifier).markOffline();
      } else {
        ref.read(offlineProvider.notifier).markOnline();
      }
    }
    final items = entries
        .map(
          (entry) => CartItem(
            id: 'guest:${entry.medicine.id}',
            medicine: entry.medicine,
            quantity: entry.quantity,
            availableQuantity: entry.medicine.availableQuantity,
            unitPrice: entry.medicine.currentPrice,
            pricing: entry.medicine.pricing,
            lineTotal: entry.medicine.currentPrice == null
                ? null
                : minorUnitsToMoney(
                    moneyToMinorUnits(entry.medicine.currentPrice) *
                        entry.quantity,
                  ),
          ),
        )
        .toList();
    final subtotal = items.fold<int>(
      0,
      (total, item) => total + moneyToMinorUnits(item.lineTotal),
    );
    return Cart(
      id: 'guest',
      items: items,
      subtotal: minorUnitsToMoney(subtotal),
    );
  }

  Future<void> _synchronizeGuestCart() async {
    final owner = ref.read(authProvider).value?.id;
    final generation = ref
        .read(authProvider.notifier)
        ._authenticationGeneration;
    final entries = [...await _guestStore.loadCart()];
    while (entries.isNotEmpty) {
      if (!_privateRequestIsCurrent(ref, owner, generation)) {
        throw const ApiException('Request superseded');
      }
      final entry = entries.first;
      await _api.post(
        '/cart/items/',
        data: {'medicine_id': entry.medicine.id, 'quantity': entry.quantity},
      );
      if (!_privateRequestIsCurrent(ref, owner, generation)) {
        throw const ApiException('Request superseded');
      }
      entries.removeAt(0);
      await _guestStore.saveCart(entries);
    }
  }

  Future<void> refresh() async {
    final user = ref.read(authProvider).value;
    final generation = ref
        .read(authProvider.notifier)
        ._authenticationGeneration;
    final next = await AsyncValue.guard(
      user == null ? _loadGuest : _loadServer,
    );
    if (_privateRequestIsCurrent(ref, user?.id, generation)) state = next;
  }

  Future<void> add(
    Medicine medicine, {
    int quantity = 1,
    String? prescriptionId,
  }) async {
    if (!medicine.canOrder) {
      throw ApiException(
        DariStrings.t(
          'وضعیت عرضه در دست بررسی فارمسست است.',
          'Dispensing status is under pharmacist review.',
        ),
      );
    }
    if (medicine.requiresPrescriptionForPurchase &&
        (prescriptionId == null || prescriptionId.isEmpty)) {
      throw ApiException(
        DariStrings.t(
          'برای این بسته نسخهٔ تأییدشده لازم است.',
          'This pack requires an approved prescription.',
        ),
      );
    }
    final user = ref.read(authProvider).value;
    if (user == null) {
      final entries = [...await _guestStore.loadCart()];
      final index = entries.indexWhere(
        (entry) => entry.medicine.id == medicine.id,
      );
      if (index == -1) {
        entries.add(GuestCartEntry(medicine: medicine, quantity: quantity));
      } else {
        final updated = entries[index].quantity + quantity;
        entries[index] = entries[index].copyWith(
          quantity: updated.clamp(1, medicine.availableQuantity),
        );
      }
      await _guestStore.saveCart(entries);
    } else {
      final payload = <String, dynamic>{
        'medicine_id': medicine.id,
        'quantity': quantity,
      };
      if (prescriptionId != null) {
        payload['prescription_id'] = prescriptionId;
      }
      await _api.post('/cart/items/', data: payload);
    }
    await refresh();
  }

  Future<({int added, int alreadyPresent})> addApprovedMedicines(
    String prescriptionId, {
    String? medicineId,
  }) async {
    final owner = ref.read(authProvider).value?.id;
    final generation = ref
        .read(authProvider.notifier)
        ._authenticationGeneration;
    final action = medicineId == null
        ? 'add-authorized-to-cart'
        : 'add-selected-to-cart';
    final response = await _api.post<Map<String, dynamic>>(
      '/prescriptions/$prescriptionId/$action/',
      data: {'medicine_id': ?medicineId},
    );
    if (!_privateRequestIsCurrent(ref, owner, generation)) {
      throw const ApiException('Request superseded');
    }
    final data = response.data!;
    state = AsyncData(Cart.fromJson(data['cart'] as Map<String, dynamic>));
    return (
      added: data['added_count'] as int? ?? 0,
      alreadyPresent: data['already_present_count'] as int? ?? 0,
    );
  }

  Future<void> updateQuantity(CartItem item, int quantity) async {
    final user = ref.read(authProvider).value;
    if (user == null) {
      final entries = [...await _guestStore.loadCart()];
      final index = entries.indexWhere(
        (entry) => entry.medicine.id == item.medicine.id,
      );
      if (index != -1) {
        entries[index] = entries[index].copyWith(quantity: quantity);
        await _guestStore.saveCart(entries);
      }
    } else {
      await _api.patch('/cart/items/${item.id}/', data: {'quantity': quantity});
    }
    await refresh();
  }

  Future<void> remove(String id) async {
    final user = ref.read(authProvider).value;
    if (user == null) {
      final medicineId = id.replaceFirst('guest:', '');
      final entries = [...await _guestStore.loadCart()]
        ..removeWhere((entry) => entry.medicine.id == medicineId);
      await _guestStore.saveCart(entries);
    } else {
      await _api.delete('/cart/items/$id/');
    }
    await refresh();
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
    if (user != null) return false;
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

final ordersProvider = FutureProvider<List<Order>>((ref) async {
  final owner = ref.read(authProvider).value?.id;
  final generation = ref.read(authProvider.notifier)._authenticationGeneration;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>('/orders/');
    if (!_privateRequestIsCurrent(ref, owner, generation)) {
      throw const ApiException('Request superseded');
    }
    return (response.data!['results'] as List<dynamic>)
        .map((item) => Order.fromJson(item as Map<String, dynamic>))
        .toList();
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        _privateRequestIsCurrent(ref, owner, generation)) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
});

final orderProvider = FutureProvider.family<Order, String>((ref, id) async {
  final owner = ref.read(authProvider).value?.id;
  final generation = ref.read(authProvider.notifier)._authenticationGeneration;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>('/orders/$id/');
    if (!_privateRequestIsCurrent(ref, owner, generation)) {
      throw const ApiException('Request superseded');
    }
    return Order.fromJson(response.data!);
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        _privateRequestIsCurrent(ref, owner, generation)) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
});

final prescriptionsProvider = FutureProvider<List<Prescription>>((ref) async {
  final owner = ref.read(authProvider).value?.id;
  final generation = ref.read(authProvider.notifier)._authenticationGeneration;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>('/prescriptions/');
    if (!_privateRequestIsCurrent(ref, owner, generation)) {
      throw const ApiException('Request superseded');
    }
    return (response.data!['results'] as List<dynamic>)
        .map((item) => Prescription.fromJson(item as Map<String, dynamic>))
        .toList();
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        _privateRequestIsCurrent(ref, owner, generation)) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
});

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

abstract interface class PrescriptionRepositoryBase {
  Future<Prescription> upload({
    required String filePath,
    required String filename,
    required Map<String, String> fields,
    void Function(int sent, int total)? onProgress,
  });

  Future<void> cancel(String id);

  Future<void> respond(String id, String message);
}

class PrescriptionRepository implements PrescriptionRepositoryBase {
  const PrescriptionRepository(this._api);
  final ApiClient _api;

  @override
  Future<Prescription> upload({
    required String filePath,
    required String filename,
    required Map<String, String> fields,
    void Function(int sent, int total)? onProgress,
  }) async {
    final response = await _api.postFile<Map<String, dynamic>>(
      '/prescriptions/',
      filePath: filePath,
      filename: filename,
      fields: fields,
      onSendProgress: onProgress,
    );
    return Prescription.fromJson(response.data!);
  }

  @override
  Future<void> cancel(String id) async {
    await _api.post('/prescriptions/$id/cancel/', data: const {});
  }

  @override
  Future<void> respond(String id, String message) async {
    await _api.post('/prescriptions/$id/respond/', data: {'response': message});
  }
}
