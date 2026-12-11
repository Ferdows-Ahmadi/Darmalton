import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/app_settings.dart';
import '../../core/local_cache.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';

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
        query: {'include_variants': true},
        skipAuthorization: true,
      );
      final exact = Medicine.fromJson(response.data!);
      if (exact.id != id ||
          (response.data!.containsKey('family_variants') &&
              (!exact.familyVariants.any((m) => m.id == id) ||
                  exact.familyVariants.any(
                    (m) => m.familyCode != exact.familyCode,
                  )))) {
        throw const FormatException('Invalid medicine family');
      }
      final family = exact.familyVariants.isNotEmpty || exact.familyCode.isEmpty
          ? exact
          : await _family(exact);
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

  Future<Medicine> _family(Medicine opened) async {
    final rows = <String, Map<String, dynamic>>{};
    var page = 1;
    int? expected;
    while (true) {
      final response = await api.get<Map<String, dynamic>>(
        '/medicines/',
        skipAuthorization: true,
        query: {
          'family_code': opened.familyCode,
          'page_size': 60,
          'page': page,
        },
      );
      final data = response.data!;
      expected ??= data['count'] as int;
      if (data['count'] != expected) {
        throw const FormatException(
          'Medicine family changed during pagination',
        );
      }
      for (final row
          in (data['results'] as List).cast<Map<String, dynamic>>()) {
        if (row['family_code'] == opened.familyCode) {
          rows[row['id'] as String] = row;
        }
      }
      final next = data['next'] as String?;
      if (next == null) break;
      final nextPage = int.tryParse(
        Uri.parse(next).queryParameters['page'] ?? '',
      );
      if (nextPage == null || nextPage <= page) {
        throw const FormatException('Invalid medicine family page');
      }
      page = nextPage;
    }
    final selected = rows[opened.id];
    if (selected == null) {
      throw const ApiException('Medicine unavailable', statusCode: 404);
    }
    if (rows.length != expected) {
      throw const FormatException('Incomplete medicine family');
    }
    return Medicine.fromJson({
      ...selected,
      'family_variants': rows.values.toList(),
    });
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
      ref.watch(pricingRevisionProvider);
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
    .family<List<Medicine>, Medicine>((ref, selected) async {
      final approved = selected.retail?.relatedSkus ?? const [];
      final api = ref.watch(apiClientProvider);
      if (selected.reviewStandardCheckout &&
          selected.sku.startsWith('REVIEW-SHOWCASE-')) {
        final response = await api.get<Map<String, dynamic>>(
          '/medicines/',
          skipAuthorization: true,
          query: {'shopper_category': 'medical-devices', 'page_size': 12},
        );
        final rows = (response.data?['results'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(Medicine.fromJson)
            .where(
              (item) =>
                  item.inStock &&
                  !item.prescriptionRequired &&
                  item.detailImage.isNotEmpty,
            );
        return groupMedicineFamilies(rows).take(4).toList();
      }
      if (selected.dispensingStatus != 'non_prescription' || approved.isEmpty) {
        return [];
      }
      final matches = await Future.wait(
        approved.take(6).map((sku) async {
          final response = await api.get<Map<String, dynamic>>(
            '/medicines/',
            skipAuthorization: true,
            query: {'search': sku, 'page_size': 10},
          );
          return (response.data?['results'] as List? ?? const [])
              .map(
                (raw) =>
                    Medicine.fromJson(Map<String, dynamic>.from(raw as Map)),
              )
              .where(
                (m) =>
                    m.sku == sku &&
                    m.familyKey != selected.familyKey &&
                    !m.prescriptionRequired &&
                    m.dispensingStatus == 'non_prescription',
              );
        }),
      );
      return groupMedicineFamilies(matches.expand((rows) => rows));
    }, retry: (_, _) => null);
