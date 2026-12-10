import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';
import 'favorite_ledger.dart';

const _categoriesKey = 'cache_public_categories_v1';
const _promotionalBannersKey = 'cache_public_promotional_banners_v1';
const _healthArticlesKey = 'cache_public_health_articles_v1';
const _favoritesKey = 'cache_favorite_medicine_ids_v1';
const _recentSearchesKey = 'cache_recent_searches_v1';
const _recentlyViewedKey = 'cache_recently_viewed_medicine_ids_v1';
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
    final decoded = await _readList(_categoriesKey);
    return decoded.map(Category.fromJson).toList();
  }

  Future<void> writeCategories(List<Category> categories) => _writeList(
    _categoriesKey,
    categories.map((item) => item.toJson()).toList(),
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

  Future<List<Medicine>> readMedicines({
    String search = '',
    String category = '',
  }) async {
    final decoded = await _readList(_medicinesKey(search, category));
    return decoded.map(Medicine.fromJson).toList();
  }

  Future<void> writeMedicines(
    List<Medicine> medicines, {
    String search = '',
    String category = '',
  }) => _writeList(
    _medicinesKey(search, category),
    medicines.map((item) => item.toCacheJson()).toList(),
  );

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

  Future<List<String>> readRecentSearches() =>
      _readStringList(_recentSearchesKey);

  Future<void> writeRecentSearches(List<String> searches) =>
      _writeStringList(_recentSearchesKey, searches.take(8).toList());

  Future<List<String>> readRecentlyViewedIds() =>
      _readStringList(_recentlyViewedKey);

  Future<void> writeRecentlyViewedIds(List<String> ids) =>
      _writeStringList(_recentlyViewedKey, ids.take(8).toList());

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

  Future<void> clearPrivateCache(String userId) async {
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
    final all = await _storage.readAll();
    for (final key in all.keys.where(
      (key) => key.startsWith('cache_public_'),
    )) {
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
