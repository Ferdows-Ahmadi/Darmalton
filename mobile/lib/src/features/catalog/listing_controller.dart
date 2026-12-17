import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/local_cache.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class ListingPage {
  const ListingPage(this.items, this.count, this.nextPage);
  final List<Medicine> items;
  final int count;
  final int? nextPage;
}

class ListingRepository {
  ListingRepository(this.api);
  final ApiClient api;

  // Only simultaneous identical public reads share work. A completed result,
  // failed request or another page can never stand in for fresh price/stock.
  final _pending = <(CatalogueQuery, int), Future<ListingPage>>{};
  Future<ListingPage> page(CatalogueQuery query, int number) {
    final key = (query, number);
    return _pending.putIfAbsent(
      key,
      () => _fetch(query, number).whenComplete(() {
        _pending.remove(key);
      }),
    );
  }

  Future<ListingPage> _fetch(CatalogueQuery query, int number) async {
    final response = await api.get<Map<String, dynamic>>(
      '/medicines/',
      skipAuthorization: true,
      query: {
        'family_listing': true,
        'include_variants': false,
        if (query.offers) 'offers': true,
        if (query.search.isNotEmpty) 'search': query.search,
        if (query.category.isNotEmpty) 'category': query.category,
        if (query.shopperCategory.isNotEmpty)
          'shopper_category': query.shopperCategory,
        if (query.collection.isNotEmpty) 'collection': query.collection,
        if (query.manufacturer.isNotEmpty) 'manufacturer': query.manufacturer,
        if (query.prescriptionRequired != null)
          'prescription_required': query.prescriptionRequired,
        if (query.inStock != null) 'in_stock': query.inStock,
        if (query.inStock == true) 'include_pharmacy': true,
        if (query.minPrice != null) 'min_price': query.minPrice,
        if (query.maxPrice != null) 'max_price': query.maxPrice,
        'ordering': query.ordering,
        'page': number,
      },
    );
    final data = response.data!;
    // Never follow response URLs; keep all active filters on our own API.
    final next = Uri.tryParse(data['next'] as String? ?? '');
    final page = int.tryParse(next?.queryParameters['page'] ?? '');
    return ListingPage(
      (data['results'] as List)
          .map((m) => Medicine.fromJson(Map<String, dynamic>.from(m as Map)))
          .toList(),
      data['count'] as int,
      page != null && page > number ? page : null,
    );
  }
}

class _SavedListings extends ListingRepository {
  _SavedListings(super.api, this.cache);
  final LocalCacheStore cache;

  Future<List<Medicine>> preview(CatalogueQuery query) async {
    // Do not infer a current stock, discount, price range or clinical filter
    // from historical product descriptions.
    if (query.offers ||
        query.inStock != null ||
        query.minPrice != null ||
        query.maxPrice != null ||
        query.prescriptionRequired != null ||
        query.manufacturer.isNotEmpty ||
        query.collection.isNotEmpty ||
        query.ordering != 'name') {
      return [];
    }
    final rows = await cache.browseSaved(
      search: query.search,
      category: query.category,
    );
    return groupMedicineFamilies(
      rows.where(
        (row) =>
            query.shopperCategory.isEmpty ||
            row.shopperCategory == query.shopperCategory,
      ),
    )..sort((a, b) => a.displayName.compareTo(b.displayName));
  }

  @override
  Future<ListingPage> _fetch(CatalogueQuery query, int number) async {
    final result = await super._fetch(query, number);
    unawaited(cache.rememberProducts(result.items));
    return result;
  }
}

final listingRepositoryProvider = Provider<ListingRepository>(
  (ref) => _SavedListings(
    ref.watch(apiClientProvider),
    ref.read(localCacheProvider),
  ),
);

/// Screen-owned state survives detail/back. No stale query may replace results,
/// including during the debounce window or after filters change mid-pagination.
class ListingController extends ChangeNotifier {
  ListingController(this.repository, {this.onConnection});
  final ListingRepository repository;
  final void Function(bool online)? onConnection;
  CatalogueQuery query = const CatalogueQuery();
  List<Medicine> items = [];
  int count = 0;
  int? nextPage;
  bool loading = true, loadingMore = false, failed = false, offline = false;
  bool moreFailed = false;
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;

  void search(CatalogueQuery value, {bool debounce = false}) {
    _timer?.cancel();
    final generation = ++_generation;
    query = value;
    items = [];
    count = 0;
    nextPage = null;
    loading = true;
    loadingMore = failed = moreFailed = false;
    notifyListeners();
    if (debounce) {
      _timer = Timer(
        const Duration(milliseconds: 300),
        () => _first(generation),
      );
    } else {
      unawaited(_first(generation));
    }
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  /// Reprice loaded pages without clearing the list or its browsing offset.
  Future<void> refreshPricing() async {
    if (_disposed || loading || loadingMore) return;
    final generation = ++_generation;
    final active = query;
    try {
      final refreshed = <Medicine>[];
      var number = 1;
      ListingPage page;
      do {
        page = await repository.page(active, number);
        if (!_current(generation)) return;
        refreshed.addAll(page.items);
        number = page.nextPage ?? 0;
      } while (number > 0 && refreshed.length < items.length);
      items = groupMedicineFamilies(refreshed);
      count = page.count;
      nextPage = page.nextPage;
      offline = failed = false;
      onConnection?.call(true);
    } catch (error) {
      if (_current(generation)) _failure(error);
    }
    if (_current(generation)) notifyListeners();
  }

  void _failure(Object error) {
    offline = error is ApiException && error.statusCode == null;
    if (offline) onConnection?.call(false);
  }

  Future<void> _first(int generation) async {
    final source = repository;
    if (source is _SavedListings) {
      unawaited(
        source
            .preview(query)
            .then((saved) {
              if (!_current(generation) || !loading || saved.isEmpty) return;
              items = saved;
              count = saved.length;
              offline = true;
              notifyListeners();
            })
            .catchError((Object _) {}),
      );
    }
    try {
      final page = await repository.page(query, 1);
      if (!_current(generation)) return;
      items = groupMedicineFamilies(page.items);
      count = page.count;
      nextPage = page.nextPage;
      offline = false;
      onConnection?.call(true);
    } catch (error) {
      if (!_current(generation)) return;
      _failure(error);
      if (offline && items.isEmpty && source is _SavedListings) {
        final snapshot = await source.preview(query);
        if (!_current(generation)) return;
        items = snapshot;
        count = items.length;
      }
      if (!offline) {
        items = [];
        count = 0;
      }
      failed = items.isEmpty;
    }
    if (!_current(generation)) return;
    loading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || nextPage == null || failed) return;
    final generation = _generation;
    final activeQuery = query;
    loadingMore = true;
    moreFailed = false;
    notifyListeners();
    try {
      final page = await repository.page(activeQuery, nextPage!);
      if (!_current(generation)) return;
      items = groupMedicineFamilies([...items, ...page.items]);
      count = page.count;
      nextPage = page.nextPage;
      offline = false;
      onConnection?.call(true);
    } catch (error) {
      if (!_current(generation)) return;
      moreFailed = true;
      _failure(error);
    }
    if (!_current(generation)) return;
    loadingMore = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
