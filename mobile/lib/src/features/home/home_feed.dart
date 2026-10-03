import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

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
      query: {'ordering': 'name', 'page': number, 'family_listing': true},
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
  });
  final List<Medicine> items;
  final int count;
  final int? nextPage;
  final bool loadingMore, moreFailed, cached;
}

// Kept alive in the app's provider scope: detail/back and tab visits retain pages.
final homeFeedProvider =
    AsyncNotifierProvider<HomeFeedController, HomeFeedState>(
      HomeFeedController.new,
    );
final homeScrollProvider = Provider((ref) => HomeScrollMemory());

// Freeze this optional rail until refresh so a detail visit or a newly loaded
// page cannot insert a section above the user's restored scroll position.
final homeRecentProductsProvider = FutureProvider<List<Medicine>>((ref) async {
  final ids = await ref.read(recentlyViewedProvider.future);
  final feed = await ref.read(homeFeedProvider.future);
  return groupMedicineFamilies([
    for (final id in ids)
      ...feed.items.where(
        (item) => item.id == id || item.variants.any((v) => v.id == id),
      ),
  ]);
});

class HomeScrollMemory {
  double offset = 0;
  int carouselIndex = 0;
}

class HomeFeedController extends AsyncNotifier<HomeFeedState> {
  int _generation = 0;
  @override
  Future<HomeFeedState> build() async {
    try {
      final page = await ref.read(homeRepositoryProvider).page(1);
      await ref.read(localCacheProvider).writeMedicines(page.items);
      ref.read(offlineProvider.notifier).markOnline();
      return HomeFeedState(
        items: page.items,
        count: page.count,
        nextPage: page.nextPage,
      );
    } on ApiException catch (error) {
      if (error.statusCode != null) rethrow;
      ref.read(offlineProvider.notifier).markOffline();
      final cached = await ref.read(localCacheProvider).readMedicines();
      if (cached.isEmpty) rethrow;
      return HomeFeedState(items: groupMedicineFamilies(cached), cached: true);
    }
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    // Old data remains visible while refreshing; no full-screen loading reset.
    try {
      final fresh = await build();
      if (ref.mounted && generation == _generation) state = AsyncData(fresh);
    } catch (e, st) {
      if (ref.mounted && generation == _generation) state = AsyncError(e, st);
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null ||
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
      final merged = {
        for (final m in current.items) m.id: m,
        for (final m in page.items) m.id: m,
      };
      state = AsyncData(
        HomeFeedState(
          items: merged.values.toList(),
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
