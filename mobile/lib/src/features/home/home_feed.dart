import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../catalog/exact_medicines.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';

class HomePage {
  const HomePage(this.items, this.count, this.nextPage);
  final List<Medicine> items;
  final int count;
  final int? nextPage;
}

class HomeRepository {
  HomeRepository(this.api);
  final ApiClient api;
  Future<HomePage> page(int number) async {
    final response = await api.get<Map<String, dynamic>>(
      '/medicines/',
      query: {
        // Include real stock even when a pharmacy has not licensed a pack photo.
        'page_size': 18,
        'page': number,
        'family_listing': true,
        'include_variants': false,
      },
      skipAuthorization: true,
    );
    final json = response.data!;
    // Only extract a forward page number. Never follow arbitrary response URLs.
    final next = Uri.tryParse(json['next'] as String? ?? '');
    final nextPage = int.tryParse(next?.queryParameters['page'] ?? '');
    return HomePage(
      (json['results'] as List)
          .map((m) => Medicine.fromJson(Map<String, dynamic>.from(m as Map)))
          .toList(),
      json['count'] as int,
      nextPage != null && nextPage > number ? nextPage : null,
    );
  }
}

final homeRepositoryProvider = Provider(
  (ref) => HomeRepository(ref.watch(apiClientProvider)),
);

class HomeFeedState {
  const HomeFeedState({
    required this.items,
    this.count = 0,
    this.nextPage,
    this.loadingMore = false,
    this.moreFailed = false,
    this.cached = false,
    this.checking = false,
  });
  final List<Medicine> items;
  final int count;
  final int? nextPage;
  final bool loadingMore, moreFailed, cached, checking;
}

// Kept alive in the app's provider scope: detail/back and tab visits retain pages.
final homeFeedProvider =
    AsyncNotifierProvider<HomeFeedController, HomeFeedState>(
      HomeFeedController.new,
    );
final homeScrollProvider = Provider((ref) => HomeScrollMemory());

final homeRecentProductsProvider = FutureProvider<List<Medicine>>((ref) async {
  ref.watch(pricingRevisionProvider);
  final offline = ref.read(offlineProvider);
  final cache = ref.watch(localCacheProvider);
  final ids = await ref.watch(recentlyViewedProvider.future);
  if (ids.isEmpty || !ref.mounted) return [];
  if (!offline) {
    try {
      final exact = await fetchExactMedicines(ref.read(apiClientProvider), ids);
      if (ref.mounted) {
        unawaited(cache.rememberProducts(exact).catchError((_) {}));
      }
      return exact;
    } on ApiException catch (error) {
      if (error.statusCode != null) rethrow;
    }
  }
  final matches = await Future.wait(ids.map(cache.readProduct));
  return matches.whereType<Medicine>().toList();
});

class HomeScrollMemory {
  double offset = 0;
  int carouselIndex = 0;
}

class HomeFeedController extends AsyncNotifier<HomeFeedState> {
  static const _key = '__home_v2';
  int _generation = 0;
  bool _refreshing = false;
  bool _current(int generation) => ref.mounted && _generation == generation;

  Future<void> _save(List<Medicine> items) async {
    try {
      await ref.read(localCacheProvider).writeMedicines(items, category: _key);
    } catch (_) {
      // A full disk must not hide a successful public catalogue request.
    }
  }

  @override
  Future<HomeFeedState> build() {
    // OfflineNotice already issues a pricing revision on reconnect. A second
    // listener here would duplicate page one and race the recovery request.
    ref.watch(pricingRevisionProvider);
    return _firstPage(++_generation, preview: true);
  }

  Future<HomeFeedState> _firstPage(
    int generation, {
    bool preview = false,
  }) async {
    _refreshing = true;
    var pending = true;
    final stored = ref
        .read(localCacheProvider)
        .readMedicines(category: _key)
        .onError((_, _) => <Medicine>[]);
    if (preview) {
      unawaited(
        stored.then((rows) {
          if (pending && _current(generation) && rows.isNotEmpty) {
            state = AsyncData(
              HomeFeedState(
                items: groupMedicineFamilies(rows),
                cached: true,
                checking: true,
              ),
            );
          }
        }),
      );
    }
    try {
      final page = await ref.read(homeRepositoryProvider).page(1);
      final fresh = HomeFeedState(
        items: groupMedicineFamilies(page.items),
        count: page.count,
        nextPage: page.nextPage,
      );
      if (_current(generation)) {
        unawaited(_save(fresh.items));
        ref.read(offlineProvider.notifier).markOnline();
      }
      return fresh;
    } on ApiException catch (error) {
      if (error.statusCode != null && error.statusCode! < 500) rethrow;
      if (_current(generation) && error.statusCode == null) {
        ref.read(offlineProvider.notifier).markOffline();
      }
      final cached = await stored;
      if (cached.isEmpty) rethrow;
      return HomeFeedState(items: groupMedicineFamilies(cached), cached: true);
    } finally {
      pending = false;
      if (generation == _generation) _refreshing = false;
    }
  }

  Future<void> refresh() async {
    if (_refreshing) return;
    final generation = ++_generation;
    // Old data remains visible while refreshing; no full-screen loading reset.
    try {
      final fresh = await _firstPage(generation);
      if (ref.mounted && generation == _generation) state = AsyncData(fresh);
    } catch (e, st) {
      if (ref.mounted && generation == _generation) state = AsyncError(e, st);
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (_refreshing ||
        current == null ||
        current.loadingMore ||
        current.cached ||
        current.nextPage == null) {
      return;
    }
    final generation = _generation;
    state = AsyncData(
      HomeFeedState(
        items: current.items,
        count: current.count,
        nextPage: current.nextPage,
        loadingMore: true,
      ),
    );
    try {
      final page = await ref
          .read(homeRepositoryProvider)
          .page(current.nextPage!);
      if (!ref.mounted || generation != _generation) return;
      final merged = groupMedicineFamilies([...current.items, ...page.items]);
      unawaited(_save(merged));
      ref.read(offlineProvider.notifier).markOnline();
      state = AsyncData(
        HomeFeedState(
          items: merged,
          count: page.count,
          nextPage: page.nextPage,
        ),
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation) return;
      if (error is ApiException && error.statusCode == null) {
        ref.read(offlineProvider.notifier).markOffline();
      }
      state = AsyncData(
        HomeFeedState(
          items: current.items,
          count: current.count,
          nextPage: current.nextPage,
          moreFailed: true,
        ),
      );
    }
  }
}
