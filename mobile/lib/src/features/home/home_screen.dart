import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/customer_navigation.dart' show openCustomerLocation;
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import 'healthcare_home.dart';
import '../catalog/promotion_carousel.dart';
import '../../presentation/v2/offline_state.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/section.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/top_bar.dart';
import 'home_discovery.dart';
import 'home_composition.dart';
import 'home_feed.dart';
import 'home_offers.dart';
import 'home_sections.dart';

class V2HomeScreen extends ConsumerStatefulWidget {
  const V2HomeScreen({super.key});
  @override
  ConsumerState<V2HomeScreen> createState() => _V2HomeScreenState();
}

class _V2HomeScreenState extends ConsumerState<V2HomeScreen> {
  static const homeToolbarHeight = 44.0;
  late final ScrollController scroll;
  final searchProgress = ValueNotifier<double>(0);
  final searchKey = GlobalKey();
  final searchHitKey = GlobalKey();
  double searchTop = 0;
  double searchHeight = 44;
  @override
  void initState() {
    super.initState();
    scroll = ScrollController(
      initialScrollOffset: ref.read(homeScrollProvider).offset,
    );
    scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureSearch());
  }

  void _measureSearch() {
    if (!mounted || !scroll.hasClients) return;
    final box = searchKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final viewportTop = MediaQuery.paddingOf(context).top + homeToolbarHeight;
      searchTop =
          box.localToGlobal(Offset.zero).dy + scroll.offset - viewportTop;
      searchHeight = box.size.height;
      _updateSearchProgress();
    }
  }

  void _updateSearchProgress() {
    if (!scroll.hasClients) return;
    searchProgress.value = ((scroll.offset - searchTop) / searchHeight).clamp(
      0.0,
      1.0,
    );
  }

  void _onScroll() {
    ref.read(homeScrollProvider).offset = scroll.offset;
    _updateSearchProgress();
    final feed = ref.read(homeFeedProvider).value;
    if (scroll.position.extentAfter < 600 &&
        feed != null &&
        !feed.moreFailed &&
        homeFamilyPhotoProducts(feed.items).length < 3) {
      ref.read(homeFeedProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    searchProgress.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(categoriesProvider);
    ref.invalidate(manufacturersProvider);
    ref.invalidate(promotionalBannersProvider);
    ref.invalidate(healthArticlesProvider);
    ref.invalidate(homeCollectionRepositoryProvider);
    ref.invalidate(homeCollectionsProvider);
    ref.invalidate(homeOffersProvider);
    ref.invalidate(homeWellnessPreviewProvider('everyday-care'));
    ref.invalidate(homeWellnessPreviewProvider('daily-supplements'));
    ref.invalidate(homeWellnessPreviewProvider('iron-supplements'));
    ref.invalidate(homeAdditionalShelvesProvider);
    ref.invalidate(
      medicinesProvider(const CatalogueQuery(category: 'dietary-supplement')),
    );
    ref.invalidate(
      medicinesProvider(const CatalogueQuery(prescriptionRequired: false)),
    );
    await ref.read(homeFeedProvider.notifier).refresh();
    ref.invalidate(homeRecentProductsProvider);
  }

  void search([String query = '']) => context.push('/search$query');
  @override
  Widget build(BuildContext context) {
    // Home copy is derived from the app language; subscribe to locale changes
    // so the retained route rebuilds when the user switches languages.
    Localizations.localeOf(context);
    final feed = ref.watch(homeFeedProvider);
    final data = feed.value;
    final products = data?.items ?? const <Medicine>[];
    final categories = ref.watch(categoriesProvider);
    final collections = ref.watch(homeCollectionsProvider);
    final offers = ref.watch(homeOffersProvider);
    final recent =
        ref.watch(homeRecentProductsProvider).value ?? const <Medicine>[];
    final offline =
        ref.watch(offlineProvider) && (feed.hasError || data?.cached == true);
    return MainScaffold(
      destination: CustomerDestination.home,
      hasUsableContent: products.isNotEmpty,
      onOfflineRetry: _refresh,
      child: Scaffold(
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(homeToolbarHeight),
          child: ValueListenableBuilder<double>(
            valueListenable: searchProgress,
            builder: (_, progress, _) => V2CustomerTopBar(
              homeSearchProgress: progress,
              homeToolbarHeight: homeToolbarHeight,
            ),
          ),
        ),
        body: offline
            ? V2OfflineState(
                onRetry: () async {
                  await ref.read(apiEndpointManagerProvider).retryAndDiscover();
                  await _refresh();
                },
              )
            : feed.hasError && products.isEmpty
            ? Center(child: V2Message(onRetry: _refresh))
            : RefreshIndicator(
                onRefresh: _refresh,
                child: CustomScrollView(
                  controller: scroll,
                  key: const PageStorageKey('v2-home-scroll'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverList(
                      delegate: SliverChildListDelegate([
                        if (data?.cached == true && !ref.watch(offlineProvider))
                          TextButton.icon(
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh),
                            label: Text(
                              DariStrings.t(
                                'تازه‌سازی قیمت و موجودی',
                                'Refresh live price and stock',
                              ),
                            ),
                          ),
                        const HealthcareHero(),
                        const SizedBox(height: 7),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          child: ValueListenableBuilder<double>(
                            valueListenable: searchProgress,
                            builder: (_, progress, _) => ExcludeSemantics(
                              excluding: progress >= 1,
                              child: IgnorePointer(
                                ignoring: progress >= 1,
                                child: HomeDiscoverySearch(
                                  key: searchHitKey,
                                  controlKey: searchKey,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const HealthcareServices(),
                        const SizedBox(height: 12),
                        HomeDiscoveryHeading(
                          DariStrings.t(
                            'خرید بر اساس دسته',
                            'Shop by category',
                          ),
                          onAll: () =>
                              openCustomerLocation(context, '/categories'),
                        ),
                        const SizedBox(height: 8),
                        categories.when(
                          data: (items) => items.isEmpty
                              ? const SizedBox.shrink()
                              : V2CategoryShortcuts(categories: items),
                          loading: () => const Padding(
                            padding: V2.gutter,
                            child: LinearProgressIndicator(),
                          ),
                          error: (_, _) =>
                              ref.watch(offlineProvider) && products.isNotEmpty
                              ? const SizedBox.shrink()
                              : V2Message(
                                  onRetry: () =>
                                      ref.invalidate(categoriesProvider),
                                ),
                        ),
                        const SizedBox(height: 14),
                        const SeasonalHealthcare(),
                        const SizedBox(height: 10),
                        ..._homeSections(
                          collections,
                          recent,
                          products,
                          offers,
                          live: !(data?.cached ?? false),
                        ),
                        _feedEnd(data, feed),
                      ]),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _homeSections(
    AsyncValue<List<Medicine>> collections,
    List<Medicine> recent,
    List<Medicine> products,
    AsyncValue<List<Medicine>> offers, {
    required bool live,
  }) {
    final selections = collections.value ?? const <Medicine>[];
    final verifiedOffers = live && !ref.watch(offlineProvider)
        ? (offers.value ?? const <Medicine>[])
              .map(VerifiedHomeOffer.fromMedicine)
              .whereType<VerifiedHomeOffer>()
              .toList()
        : <VerifiedHomeOffer>[];
    final exactDiscounts = [for (final offer in verifiedOffers) offer.exactSku];
    final shelves = HomeRailSelection(
      products: products,
      collections: selections,
      recent: recent,
      inlineDiscounts: exactDiscounts,
    );
    final rendered = <List<Widget>>[];
    final displayed = <Medicine>[];
    void addCollection(
      String title,
      List<Medicine> products,
      VoidCallback? onAll,
      String id,
    ) {
      final unique = products
          .where((m) => !homeOverlaps(m, displayed))
          .take(homeRailProductLimit)
          .toList();
      if (unique.isEmpty) return;
      final preview = unique.take(3).toList();
      displayed.addAll(preview);
      final widgets = _collection(
        title,
        preview,
        onAll,
        live: live,
        railId: id,
      );
      if (widgets.isNotEmpty) rendered.add(widgets);
    }

    addCollection(
      DariStrings.t('محصولات منتخب', 'Featured medicines'),
      shelves.featured.where((m) => !homeOverlaps(m, exactDiscounts)).toList(),
      () => search(),
      'featured',
    );
    addCollection(
      DariStrings.t('مکمل‌های غذایی', 'Supplements'),
      shelves.supplements
          .where((m) => !homeOverlaps(m, exactDiscounts))
          .toList(),
      shelves.supplementListingLocation == null
          ? null
          : () => context.push(shelves.supplementListingLocation!),
      'supplements',
    );
    addCollection(
      DariStrings.t('تخفیف‌های فعلی', 'Current offers'),
      homeFamilyPhotoProducts(exactDiscounts).where((m) => m.inStock).toList(),
      () => search('?offers=true'),
      'offers',
    );
    final children = <Widget>[for (final shelf in rendered) ...shelf];
    children.add(
      Consumer(
        builder: (context, ref, _) {
          final everyday = ref.watch(
            homeWellnessPreviewProvider('everyday-care'),
          );
          final confirmed =
              homeFamilyPhotoProducts(everyday.value ?? const <Medicine>[])
                  .where(
                    (m) =>
                        m.inStock && m.dispensingStatus == 'non_prescription',
                  )
                  .toList();
          var wellness = confirmed;
          var collection = 'everyday-care';
          if (const bool.fromEnvironment('DARMALTON_DEMO') &&
              confirmed.isEmpty &&
              everyday.hasValue) {
            // For an isolated demo only, keep the public destination tied to the
            // actual collection that supplied the pack. Never assert OTC clearance.
            final demo = ref.watch(
              homeWellnessPreviewProvider('daily-supplements'),
            );
            wellness = homeFamilyPhotoProducts(demo.value ?? const <Medicine>[])
                .where((m) => m.inStock && m.demoPurchaseMode == 'standard')
                .toList();
            collection = 'daily-supplements';
          }
          // Reserve the grouped collection from eligible source rows before
          // the wider daily collection consumes its most representative packs.
          final ironSource = ref.watch(
            homeWellnessPreviewProvider('iron-supplements'),
          );
          final ironPreview =
              homeFamilyPhotoProducts([
                    ...?ironSource.value,
                    ...homeCategoryProducts(selections, homeIronCategories),
                  ])
                  .where((m) => m.inStock && !homeOverlaps(m, displayed))
                  .take(3)
                  .toList();
          final preview = wellness
              .where((m) => !homeOverlaps(m, [...displayed, ...ironPreview]))
              .take(3)
              .toList();
          final promotional = live && !ref.watch(offlineProvider)
              ? ref.watch(promotionalBannersProvider).value ??
                    const <PromotionalBanner>[]
              : const <PromotionalBanner>[];
          final eligibleIds = {
            ...displayed,
            ...preview,
            ...ironPreview,
          }.map((m) => m.id).toSet();
          final banners = promotional.where((b) {
            final target = bannerAppLocation(b.actionUrl);
            if (target == null) return false;
            final uri = Uri.parse(target);
            return !uri.path.startsWith('/medicines/') ||
                eligibleIds.contains(uri.pathSegments.last);
          }).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._collection(
                DariStrings.t('مراقبت روزمره', 'Care for every day'),
                preview,
                () => context.push('/collections/$collection'),
                live: live,
                railId: 'everyday',
              ),
              if (banners.isNotEmpty) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: V2.gutter,
                  child: ClipRRect(
                    borderRadius: V2.cardRadius,
                    child: PromotionCarousel(banners: banners),
                  ),
                ),
              ],
              ..._collection(
                DariStrings.t('مکمل‌های آهن', 'Iron supplements'),
                ironPreview,
                () => context.push('/collections/iron-supplements'),
                live: live,
                railId: 'iron',
              ),
              const SizedBox(height: 12),
              HomeServiceStrip(
                title: DariStrings.t('راهنمای خرید', 'Shopping help'),
                subtitle: DariStrings.t(
                  'دربارهٔ نسخه، تحویل و سفارش معلومات بگیرید.',
                  'Help with prescriptions, delivery and ordering.',
                ),
                icon: Icons.help_outline,
                onTap: () => context.push('/settings/help'),
              ),
            ],
          );
        },
      ),
    );
    children.add(
      Padding(
        padding: V2.gutter,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ActionChip(
              avatar: const Icon(Icons.search, size: 17),
              label: Text(DariStrings.t('همهٔ محصولات', 'All products')),
              onPressed: () => search(),
            ),
            ActionChip(
              avatar: const Icon(Icons.favorite_border, size: 17),
              label: Text(DariStrings.t('علاقه‌مندی‌ها', 'Favorites')),
              onPressed: () => context.push('/favorites'),
            ),
          ],
        ),
      ),
    );
    if (products.isEmpty) {
      children.add(
        ref.watch(homeFeedProvider).isLoading
            ? const V2ProductSkeleton()
            : V2Message(empty: true, onRetry: _refresh),
      );
    }
    if (collections.isLoading || offers.isLoading) {
      children.add(
        const Padding(padding: V2.gutter, child: LinearProgressIndicator()),
      );
    }
    if (collections.hasError || offers.hasError) {
      children.add(
        V2Message(
          onRetry: () {
            ref.invalidate(homeCollectionsProvider);
            ref.invalidate(homeAdditionalShelvesProvider);
            ref.invalidate(homeOffersProvider);
          },
        ),
      );
    }
    return children;
  }

  List<Widget> _collection(
    String title,
    List<Medicine> items,
    VoidCallback? onAll, {
    required bool live,
    required String railId,
  }) {
    if (items.isEmpty) return const [];
    return [
      const SizedBox(height: 4),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(child: HomeDiscoveryHeading(title, onAll: onAll)),
      ),
      const SizedBox(height: 3),
      V2ProductRail(
        key: PageStorageKey('home-collection-$railId'),
        items: items,
        live: live,

        presentation: ProductCardPresentation.homeDiscovery,
      ),
    ];
  }

  Widget _feedEnd(HomeFeedState? data, AsyncValue<HomeFeedState> feed) {
    if (data == null) {
      return feed.isLoading
          ? const V2ProductSkeleton()
          : V2Message(onRetry: _refresh);
    }
    if (data.loadingMore) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          liveRegion: true,
          label: DariStrings.t(
            'در حال دریافت محصولات بیشتر',
            'Loading more products',
          ),
          child: const Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (data.cached) return const SizedBox(height: 24);
    if (data.moreFailed) {
      if (ref.watch(offlineProvider)) return const SizedBox(height: 24);
      return V2Message(
        onRetry: () => ref.read(homeFeedProvider.notifier).loadMore(),
      );
    }
    if (homeBroadRailPreviewsReady(data.items) || data.items.isNotEmpty) {
      return const SizedBox(height: 20);
    }
    if (data.nextPage != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: OutlinedButton(
          onPressed: () => ref.read(homeFeedProvider.notifier).loadMore(),
          child: Text(DariStrings.t('محصولات بیشتر', 'Load more products')),
        ),
      );
    }
    return const SizedBox(height: 20);
  }
}
