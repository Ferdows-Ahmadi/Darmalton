import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/app_settings.dart';
import '../../core/local_cache.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class ProductDetailData {
  const ProductDetailData(this.family, {required this.live});
  final Medicine family;
  final bool live;
}

class ProductDetailRepository {
  ProductDetailRepository(this.api, this.cache);
  final ApiClient api;
  final LocalCacheStore cache;

  Future<ProductDetailData> load(String id) async {
    try {
      final response = await api.get<Map<String, dynamic>>(
        '/medicines/$id/',
        skipAuthorization: true,
      );
      final exact = Medicine.fromJson(response.data!);
      var family = exact;
      if (exact.familyCode.isNotEmpty) {
        // Backend groups ALL matching members before paginating families.
        // No name matching, arbitrary page of SKUs or inferred relationships.
        final response = await api.get<Map<String, dynamic>>(
          '/medicines/',
          skipAuthorization: true,
          query: {'family_code': exact.familyCode, 'family_listing': true},
        );
        final rows = (response.data!['results'] as List).map(
          (v) => Medicine.fromJson(Map<String, dynamic>.from(v as Map)),
        );
        family =
            rows
                .where(
                  (m) =>
                      m.familyCode == exact.familyCode &&
                      m.variants.any((v) => v.id == id),
                )
                .firstOrNull ??
            exact;
      }
      await cache.writeMedicines([family], search: 'detail:$id');
      return ProductDetailData(family, live: true);
    } on ApiException catch (error) {
      // Deleted/private/unavailable responses must not revive cached products.
      if (error.statusCode != null) rethrow;
      final cached = await cache.readMedicines(search: 'detail:$id');
      if (cached.isEmpty) rethrow;
      return ProductDetailData(cached.first, live: false);
    }
  }
}

final productDetailRepositoryProvider = Provider(
  (ref) => ProductDetailRepository(
    ref.read(apiClientProvider),
    ref.read(localCacheProvider),
  ),
);

final productDetailProvider = FutureProvider.autoDispose
    .family<ProductDetailData, String>((ref, id) async {
      try {
        final data = await ref.read(productDetailRepositoryProvider).load(id);
        if (ref.mounted) {
          if (data.live) {
            ref.read(offlineProvider.notifier).markOnline();
          } else {
            ref.read(offlineProvider.notifier).markOffline();
          }
        }
        return data;
      } on ApiException catch (error) {
        if (ref.mounted && error.statusCode == null) {
          ref.read(offlineProvider.notifier).markOffline();
        }
        rethrow;
      }
    }, retry: (_, _) => null);

final productRelatedProvider = FutureProvider.autoDispose
    .family<List<Medicine>, String>((ref, category) async {
      if (category.isEmpty) return [];
      final response = await ref
          .read(apiClientProvider)
          .get<Map<String, dynamic>>(
            '/medicines/',
            skipAuthorization: true,
            query: {
              'category': category,
              'family_listing': true,
              'page_size': 8,
            },
          );
      return (response.data!['results'] as List)
          .map((v) => Medicine.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList();
    }, retry: (_, _) => null);
