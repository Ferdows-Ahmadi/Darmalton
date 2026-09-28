import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/top_bar.dart';
import '../../presentation/v2/tokens.dart';

class FavoriteProducts {
  const FavoriteProducts(this.items, this.live);
  final List<Medicine> items;
  final bool live;
}

/// Local saved IDs survive login/logout. The API supplies fresh sale data only;
/// it is not a favorites sync service.
final favoriteProductsProvider = FutureProvider<FavoriteProducts>((ref) async {
  final ids = await ref.watch(favoritesProvider.future);
  if (ids.isEmpty) return const FavoriteProducts([], true);
  final api = ref.read(apiClientProvider);
  final cache = ref.read(localCacheProvider);
  final families = <String, Medicine>{};
  try {
    for (final id in ids) {
      try {
        final result = await api.get<Map<String, dynamic>>(
          '/medicines/$id/',
          skipAuthorization: true,
        );
        var m = Medicine.fromJson(result.data!);
        if (m.familyCode.isNotEmpty) {
          final family = await api.get<Map<String, dynamic>>(
            '/medicines/',
            skipAuthorization: true,
            query: {'family_code': m.familyCode, 'family_listing': true},
          );
          final rows = family.data!['results'] as List;
          if (rows.isNotEmpty) {
            m = Medicine.fromJson(Map<String, dynamic>.from(rows.first as Map));
          }
        }
        families[m.familyKey] = m;
        await cache.rememberFavoriteMetadata(m);
      } on ApiException catch (e) {
        if (e.statusCode != 404) rethrow; // Retain saved IDs even if withdrawn.
      }
    }
    ref.read(offlineProvider.notifier).markOnline();
    return FavoriteProducts(families.values.toList(), true);
  } on ApiException catch (e) {
    if (e.statusCode != null) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    final cached = (await cache.readFavoriteMetadata())
        .where(
          (m) =>
              ids.contains(m.id) || m.variants.any((v) => ids.contains(v.id)),
        )
        .toList();
    if (cached.isEmpty) rethrow;
    return FavoriteProducts(cached, false);
  }
}, retry: (_, _) => null);

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(favoriteProductsProvider);
    void retry() => ref.invalidate(favoriteProductsProvider);
    return MainScaffold(
      destination: CustomerDestination.favorites,
      hasUsableContent: products.asData?.value.items.isNotEmpty ?? false,
      onOfflineRetry: retry,
      child: Scaffold(
        appBar: const V2CustomerTopBar(),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              DariStrings.t('علاقه‌مندی‌ها', 'Favorites'),
              style: V2.text(24, weight: FontWeight.w700, color: V2.ink),
            ),
            const SizedBox(height: 4),
            Text(
              DariStrings.t(
                'در همین دستگاه ذخیره می‌شود؛ با حساب همگام نیست.',
                'Saved on this device; not synced to your account.',
              ),
              style: V2.text(13, color: V2.muted),
            ),
            const SizedBox(height: 20),
            products.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Column(
                children: [
                  Text(
                    DariStrings.t(
                      'دریافت محصولات ممکن نشد.',
                      'Could not load saved products.',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: retry,
                    icon: const Icon(Icons.refresh),
                    label: Text(DariStrings.t('تلاش دوباره', 'Retry')),
                  ),
                ],
              ),
              data: (data) => data.items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        DariStrings.t(
                          'محصول ذخیره‌شده‌ای برای نمایش نیست.',
                          'No saved products to show.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final columns =
                            MediaQuery.textScalerOf(context).scale(14) > 18
                            ? 1
                            : 2;
                        final width =
                            (box.maxWidth - (columns - 1) * 10) / columns;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: data.items.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                mainAxisExtent: v2ProductHeight(
                                  context,
                                  width,
                                  data.items,
                                  live:
                                      data.live && !ref.watch(offlineProvider),
                                ),
                              ),
                          itemBuilder: (_, i) => V2ProductCard(
                            medicine: data.items[i],
                            live: data.live,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
