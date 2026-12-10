import 'package:flutter/material.dart';
import 'exact_medicines.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/product_card.dart';
import 'catalog_search_header.dart';
import '../../presentation/v2/tokens.dart';

class FavoriteProducts {
  const FavoriteProducts(this.items, this.live);
  final List<Medicine> items;
  final bool live;
}

/// Resolve the saved pack IDs against current prices and inventory.
final favoriteProductsProvider = FutureProvider<FavoriteProducts>((ref) async {
  ref.watch(pricingRevisionProvider);
  final ids = await ref.watch(favoritesProvider.future);
  if (ids.isEmpty) return const FavoriteProducts([], true);
  final api = ref.read(apiClientProvider);
  final cache = ref.read(localCacheProvider);
  try {
    final saved = await fetchExactMedicines(api, ids);
    for (final medicine in saved) {
      await cache.rememberFavoriteMetadata(medicine);
    }
    ref.read(offlineProvider.notifier).markOnline();
    return FavoriteProducts(groupMedicineFamilies(saved), true);
  } on ApiException catch (e) {
    if (e.statusCode != null) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    final metadata = await cache.readFavoriteMetadata();
    final exact = {
      for (final entry in metadata)
        for (final variant in entry.variants) variant.id: variant,
    };
    final cached = [for (final id in ids) ?exact[id]];
    if (cached.isEmpty) rethrow;
    return FavoriteProducts(groupMedicineFamilies(cached), false);
  }
}, retry: (_, _) => null);

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});
  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(favoritesProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(favoritesProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(favoriteProductsProvider);
    void retry() {
      ref.read(favoritesProvider.notifier).refresh();
      ref.invalidate(favoriteProductsProvider);
    }

    return MainScaffold(
      destination: CustomerDestination.favorites,
      hasUsableContent: products.asData?.value.items.isNotEmpty ?? false,
      onOfflineRetry: retry,
      child: Scaffold(
        appBar: CatalogSearchHeader(
          title: DariStrings.t('علاقه‌مندی‌ها', 'Favorites'),
          fallback: '/account',
          fieldKey: const Key('favorites-title'),
          actions: const [CatalogCartAction()],
        ),
        body: CustomScrollView(
          key: const PageStorageKey('favorite-products-scroll'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 14),
              sliver: SliverToBoxAdapter(
                child: Text(
                  ref.watch(authProvider).value == null
                      ? DariStrings.t(
                          'با ورود به حساب، علاقه‌مندی‌های شما بین دستگاه‌ها همگام می‌شود.',
                          'Sign in to sync favorites across devices.',
                        )
                      : DariStrings.t(
                          'بسته‌های ذخیره‌شده در حساب شما',
                          'Your saved packs',
                        ),
                  style: V2.text(13, color: V2.muted),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 20),
              sliver: products.when(
                loading: () => const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => SliverToBoxAdapter(
                  child: Column(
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
                ),
                data: (data) => data.items.isEmpty
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            DariStrings.t(
                              'محصول ذخیره‌شده‌ای برای نمایش نیست.',
                              'No saved products to show.',
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : V2MedicineGrid(
                        items: data.items,
                        live: data.live,
                        sliver: true,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
