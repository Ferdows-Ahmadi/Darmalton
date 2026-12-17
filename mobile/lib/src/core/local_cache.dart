import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';
import 'favorite_ledger.dart';

const _categoriesKey = 'cache_public_categories_v1';
const _promotionalBannersKey = 'cache_public_promotional_banners_v1';
const _healthArticlesKey = 'cache_public_health_articles_v1';
const _favoritesKey = 'cache_favorite_medicine_ids_v1';
const _recentSearchesKey = 'cache_recent_searches_v2_guest';
const _recentlyViewedKey = 'cache_recently_viewed_medicine_ids_v2_guest';
const _settingsKey = 'cache_app_settings_v1';

class LocalCacheStore {
  LocalCacheStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _medicinesKey(String search, String category) =>
      'cache_public_medicines_v1_${search.trim().toLowerCase()}_${category.trim().toLowerCase()}';
  String _addressesKey(String userId) => 'cache_private_addresses_v1_$userId';
  String _selectedAddressKey(String userId) =>
      'cache_private_selected_address_v1_$userId';

  Future<List<Category>> readCategories() async {
    try {
      final decoded = await _readList(_categoriesKey);
      return decoded.map(Category.fromJson).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> writeCategories(List<Category> categories) => _queue(
    () => _writeList(
      _categoriesKey,
      categories.map((item) => item.toJson()).toList(),
    ),
  );

  Future<List<PromotionalBanner>> readPromotionalBanners() async {
    final decoded = await _readList(_promotionalBannersKey);
    return decoded.map(PromotionalBanner.fromJson).toList();
  }

  Future<void> writePromotionalBanners(List<PromotionalBanner> banners) =>
      _writeList(
        _promotionalBannersKey,
        banners.map((item) => item.toJson()).toList(),
      );

  Future<List<HealthArticle>> readHealthArticles() async => (await _readList(
    _healthArticlesKey,
  )).map(HealthArticle.fromJson).toList();

  Future<void> writeHealthArticles(List<HealthArticle> articles) => _writeList(
    _healthArticlesKey,
    articles.map((item) => item.toJson()).toList(),
  );

  // One bounded encrypted index for offline discovery, independent of page
  // order and query filters. Do not keep a new storage key per typed query.
  static const _indexKey = 'cache_public_pack_index_v2';
  static const _sessionKey = 'offline_owner_v1';
  Future<void> _pending = Future.value();
  Future<List<Medicine>>? _index;

  Future<String?> previousOwner() async {
    try {
      final owner = await _storage.read(key: _sessionKey);
      if (owner == null || owner.isEmpty) return null;
      final token = await _storage.read(key: 'refresh_token');
      if (token == null || token.isEmpty) return null;
      final parts = token.split('.');
      if (parts.length != 3) return null;
      // A hint to partition local drafts only. It never authenticates a user.
      final claims =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
              )
              as Map;
      if (claims['user_id']?.toString() != owner ||
          claims['exp'] is! int ||
          (claims['exp'] as int) * 1000 <=
              DateTime.now().millisecondsSinceEpoch) {
        return null;
      }
      return owner;
    } catch (_) {
      return null;
    }
  }

  Future<void> rememberOwner(String? id) async {
    try {
      if (id == null) {
        await _storage.delete(key: _sessionKey);
      } else {
        await _storage.write(key: _sessionKey, value: id);
      }
    } catch (_) {
      // A storage outage must not grant access to historical private records.
    }
  }

  Future<List<Medicine>> _readPacks(String key) async {
    try {
      return (await _readList(
        key,
      )).map(Medicine.fromJson).toList(growable: false);
    } catch (_) {
      // A corrupt or unreadable snapshot is a cache miss, never a network error.
      return const [];
    }
  }

  Future<List<Medicine>> _all() => _index ??= _readPacks(_indexKey);

  Future<Medicine?> readProduct(String id) async {
    final rows = await _all();
    for (final item in rows.reversed) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<List<Medicine>> browseSaved({
    String search = '',
    String category = '',
  }) async {
    final needle = search.trim().toLowerCase();
    return (await _all()).where((m) {
      if (category.isNotEmpty &&
          m.categorySlug != category &&
          m.categoryId != category) {
        return false;
      }
      if (needle.isEmpty) return true;
      return [
        m.sku,
        m.brandName,
        m.brandNameDari,
        m.brandNamePashto,
        m.displayName,
        m.genericName,
        m.genericNameDari,
        m.genericNamePashto,
        m.strength,
        m.manufacturer,
        m.displayGenericName,
      ].join(' ').toLowerCase().contains(needle);
    }).toList();
  }

  Future<void> _queue(Future<void> Function() work) {
    // Serialize writes so a detail response cannot erase a concurrent page.
    final next = _pending.then((_) => work()).catchError((Object _) {});
    return _pending = next;
  }

  Future<void> rememberProducts(Iterable<Medicine> medicines) => _queue(
    () async {
      final index = {for (final row in await _all()) row.id: row};
      for (final row in medicines) {
        for (final m in [
          row,
          ...row.familyVariants.where((v) => v.id != row.id),
        ]) {
          if (m.id.isEmpty) continue;
          index.remove(m.id);
          index[m.id] = Medicine.fromJson(m.toCacheJson());
        }
      }
      final values = index.values
          .skip(index.length > 240 ? index.length - 240 : 0)
          .toList();
      _index = Future.value(values);
      await _writeList(_indexKey, values.map((m) => m.toCacheJson()).toList());
    },
  );

  Future<void> forgetProduct(String id) => _queue(() async {
    final values = (await _all())
        .where((m) => m.id != id && !m.familyVariants.any((v) => v.id == id))
        .toList();
    _index = Future.value(values);
    await _writeList(_indexKey, values.map((m) => m.toCacheJson()).toList());
    await _storage.delete(key: _medicinesKey('detail:$id', ''));
    for (final category in ['', '__home_v2']) {
      final key = _medicinesKey('', category);
      final page = await _readPacks(key);
      if (page.any((m) => m.id == id || m.variants.any((v) => v.id == id))) {
        await _storage.delete(key: key);
      }
    }
  });

  Future<List<Medicine>> readMedicines({
    String search = '',
    String category = '',
  }) async {
    if (search.startsWith('detail:')) {
      final id = search.substring(7);
      final exact = await readProduct(id);
      if (exact != null) return [exact];
      return _readPacks(_medicinesKey(search, category));
    }
    if (search.isNotEmpty || (category.isNotEmpty && category != '__home_v2')) {
      return browseSaved(search: search, category: category);
    }
    final items = await _readPacks(_medicinesKey(search, category));
    if (category == '__home_v2' && items.isEmpty) {
      return _readPacks(_medicinesKey('', ''));
    }
    return items;
  }

  Future<void> writeMedicines(
    List<Medicine> medicines, {
    String search = '',
    String category = '',
  }) async {
    if (search.isEmpty && (category.isEmpty || category == '__home_v2')) {
      await _queue(
        () => _writeList(
          _medicinesKey('', category),
          medicines.take(240).map((item) => item.toCacheJson()).toList(),
        ),
      );
    }
    if (medicines.isNotEmpty) await rememberProducts(medicines);
  }

  Future<FavoriteLedger> readFavoriteLedger() async {
    final raw = await _storage.read(key: _favoritesKey);
    return FavoriteLedger.decode(raw == null ? null : jsonDecode(raw));
  }

  Future<void> writeFavoriteLedger(FavoriteLedger ledger) =>
      _storage.write(key: _favoritesKey, value: jsonEncode(ledger.toJson()));
  Future<Set<String>> readFavoriteIds() async =>
      (await readFavoriteLedger()).guest;
  Future<List<Medicine>> readFavoriteMetadata() async => (await _readList(
    'cache_favorite_metadata_v2',
  )).map(Medicine.fromJson).toList();

  Future<void> rememberFavoriteMetadata(Medicine medicine) async {
    final current = await readFavoriteMetadata();
    await _writeList('cache_favorite_metadata_v2', [
      ...current.where((m) => m.id != medicine.id).map((m) => m.toCacheJson()),
      medicine.toCacheJson(),
    ]);
  }

  Future<void> writeFavoriteIds(Set<String> ids) async {
    final ledger = await readFavoriteLedger();
    ledger.guest
      ..clear()
      ..addAll(ids);
    await writeFavoriteLedger(ledger);
  }

  // Old installations kept one history for the whole phone. There is no
  // trustworthy owner for those entries, so never display them on upgrade.
  Future<void>? _legacyRemoval;
  Future<void> _removeLegacyHistory() => _legacyRemoval ??= Future.wait([
    _storage.delete(key: 'cache_recent_searches_v1'),
    _storage.delete(key: 'cache_recently_viewed_medicine_ids_v1'),
  ]).then<void>((_) {}).catchError((Object _) {});

  Future<List<String>> _history(String key) async {
    await _removeLegacyHistory();
    await _pending;
    try {
      return await _readStringList(key);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveHistory(String key, List<String> values) {
    final next = values.take(8).toList();
    final write = _pending.then(
      (_) => next.isEmpty
          ? _storage.delete(key: key)
          : _writeStringList(key, next),
    );
    _pending = write.catchError((Object _) {});
    return write;
  }

  String _searchKey(String id) => 'cache_private_searches_v2_$id';
  String _viewKey(String id) => 'cache_private_views_v2_$id';

  Future<List<String>> searchesFor(String? id) =>
      id == null ? readRecentSearches() : _history(_searchKey(id));
  Future<void> saveSearchesFor(String? id, List<String> values) => id == null
      ? writeRecentSearches(values)
      : _saveHistory(_searchKey(id), values);
  Future<List<String>> viewsFor(String? id) =>
      id == null ? readRecentlyViewedIds() : _history(_viewKey(id));
  Future<void> saveViewsFor(String? id, List<String> values) => id == null
      ? writeRecentlyViewedIds(values)
      : _saveHistory(_viewKey(id), values);

  Future<List<String>> readRecentSearches() => _history(_recentSearchesKey);

  Future<void> writeRecentSearches(List<String> searches) =>
      _saveHistory(_recentSearchesKey, searches);

  Future<List<String>> readRecentlyViewedIds() => _history(_recentlyViewedKey);

  Future<void> writeRecentlyViewedIds(List<String> ids) =>
      _saveHistory(_recentlyViewedKey, ids);

  Future<List<Address>> readAddresses(String userId) async {
    final decoded = await _readList(_addressesKey(userId));
    return decoded.map(Address.fromJson).toList();
  }

  Future<void> writeAddresses(String userId, List<Address> addresses) =>
      _writeList(
        _addressesKey(userId),
        addresses.map((item) => item.toJson()).toList(),
      );

  Future<String?> readSelectedAddressId(String userId) =>
      _storage.read(key: _selectedAddressKey(userId));

  Future<void> writeSelectedAddressId(String userId, String addressId) =>
      _storage.write(key: _selectedAddressKey(userId), value: addressId);

  Future<void> deleteSelectedAddressId(String userId) =>
      _storage.delete(key: _selectedAddressKey(userId));

  Future<String?> pendingLanguage(String id) async {
    try {
      final v = await _storage.read(key: 'pending_language_$id');
      return const {'ps', 'fa', 'en'}.contains(v) ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> rememberPendingLanguage(String id, String language) => _storage
      .write(key: 'pending_language_$id', value: language)
      .catchError((Object _) {});

  Future<void> clearPendingLanguage(String id, String language) async {
    if (await pendingLanguage(id) == language) {
      await _storage.delete(key: 'pending_language_$id');
    }
  }

  Future<void> clearPrivateCache(String userId) async {
    await Future.wait([
      saveSearchesFor(userId, const []),
      saveViewsFor(userId, const []),
    ]);
    await _storage.delete(key: 'pending_language_$userId');
    await _storage.delete(key: _addressesKey(userId));
    await _storage.delete(key: _selectedAddressKey(userId));
  }

  Future<Map<String, dynamic>> readSettings() async {
    final raw = await _storage.read(key: _settingsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      await _storage.delete(key: _settingsKey);
      return const {};
    }
  }

  Future<void> writeSettings(Map<String, dynamic> settings) =>
      _storage.write(key: _settingsKey, value: jsonEncode(settings));

  Future<void> clearPublicCache() async {
    await _pending;
    _index = null;
    final all = await _storage.readAll();
    for (final key
        in all.keys
            .where((key) => key.startsWith('cache_public_'))
            .toList(growable: false)) {
      await _storage.delete(key: key);
    }
  }

  Future<List<Map<String, dynamic>>> _readList(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();
    } on FormatException {
      await _storage.delete(key: key);
      return const [];
    }
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> values) =>
      _storage.write(key: key, value: jsonEncode(values));

  Future<List<String>> _readStringList(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>).cast<String>();
    } on FormatException {
      await _storage.delete(key: key);
      return const [];
    }
  }

  Future<void> _writeStringList(String key, List<String> values) =>
      _storage.write(key: key, value: jsonEncode(values));
}
