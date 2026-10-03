import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/campaign.dart';
import '../../presentation/v2/hero_carousel.dart';
import '../../presentation/v2/offline_state.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/section.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/top_bar.dart';
import 'home_discovery.dart';
import 'home_feed.dart';
import 'home_sections.dart';

class V2HomeScreen extends ConsumerStatefulWidget {
  const V2HomeScreen({super.key});
  @override
  ConsumerState<V2HomeScreen> createState() => _V2HomeScreenState();
}

class _V2HomeScreenState extends ConsumerState<V2HomeScreen> {
  late final ScrollController scroll;
  final searchProgress = ValueNotifier<double>(0);
  final heroVisible = ValueNotifier<bool>(true);
  final searchKey = GlobalKey();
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
      final viewportTop = MediaQuery.paddingOf(context).top + 52;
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
    heroVisible.value = scroll.offset < searchTop + searchHeight + 230;
  }

  void _onScroll() {
    ref.read(homeScrollProvider).offset = scroll.offset;
    _updateSearchProgress();
    final feed = ref.read(homeFeedProvider).asData?.value;
    if (scroll.position.extentAfter < 600 && feed != null && !feed.moreFailed) {
      ref.read(homeFeedProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    searchProgress.dispose();
    heroVisible.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(categoriesProvider);
    ref.invalidate(manufacturersProvider);
    ref.invalidate(promotionalBannersProvider);
    ref.invalidate(healthArticlesProvider);
    ref.invalidate(homeCollectionsProvider);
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
    final data = feed.asData?.value;
    final products = data?.items ?? const <Medicine>[];
    final categories = ref.watch(categoriesProvider);
    final collections = ref.watch(homeCollectionsProvider);
    final otc = ref.watch(
      medicinesProvider(const CatalogueQuery(prescriptionRequired: false)),
    );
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
          preferredSize: const Size.fromHeight(52),
          child: ValueListenableBuilder<double>(
            valueListenable: searchProgress,
            builder: (_, progress, _) =>
                V2CustomerTopBar(homeSearchProgress: progress),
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
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (data?.cached == true &&
                              !ref.watch(offlineProvider))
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
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                            child: ValueListenableBuilder<double>(
                              valueListenable: searchProgress,
                              builder: (_, progress, _) => ExcludeSemantics(
                                excluding: progress >= .8,
                                child: IgnorePointer(
                                  ignoring: progress >= .8,
                                  child: V2SearchEntry(key: searchKey),
                                ),
                              ),
                            ),
                          ),
                          Padding(padding: V2.gutter, child: _hero()),
                          const SizedBox(height: 18),
                          categories.when(
                            data: (items) => items.isEmpty
                                ? const SizedBox.shrink()
                                : V2CategoryShortcuts(categories: items),
                            loading: () => const Padding(
                              padding: V2.gutter,
                              child: LinearProgressIndicator(),
                            ),
                            error: (_, _) =>
                                ref.watch(offlineProvider) &&
                                    products.isNotEmpty
                                ? const SizedBox.shrink()
                                : V2Message(
                                    onRetry: () =>
                                        ref.invalidate(categoriesProvider),
                                  ),
                          ),
                          const SizedBox(height: 2),
                          V2SectionHeading(
                            DariStrings.t('محصولات منتخب', 'Featured products'),
                            onAll: () => search(),
                          ),
                          const SizedBox(height: 2),
                          if (products.isNotEmpty)
                            V2ProductRail(
                              items: products.take(6).toList(),
                              live: !(data?.cached ?? false),
                              referenceCompact: true,
                            )
                          else if (feed.isLoading)
                            const V2ProductSkeleton()
                          else
                            V2Message(
                              empty: !feed.hasError,
                              onRetry: feed.hasError ? _refresh : null,
                            ),
                          const SizedBox(height: 12),
                          Padding(
                            padding: V2.gutter,
                            child: V2Campaign(
                              key: const Key('home-prescription-banner'),
                              homePrescription: true,
                              data: V2CampaignData(
                                artwork:
                                    'assets/home/v2/campaign-prescription-demo.jpg',
                                ratio: 1.75,
                                title: DariStrings.t(
                                  'نسخه دارید؟',
                                  'Have a prescription?',
                                ),
                                subtitle: DariStrings.t(
                                  'نسخهٔ خود را برای بررسی فارمسست بفرستید.',
                                  'Send your prescription for pharmacist review.',
                                ),
                                cta: DariStrings.t(
                                  'ارسال نسخه',
                                  'Upload prescription',
                                ),
                              ),
                              onTap: () => context.push('/prescription'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SliverList(
                      delegate: SliverChildListDelegate([
                        ..._lowerSections(
                          collections,
                          otc,
                          recent,
                          products,
                          live: !(data?.cached ?? false),
                        ),
                      ]),
                    ),
                    SliverLayoutBuilder(
                      builder: (context, c) {
                        final large =
                            MediaQuery.textScalerOf(context).scale(14) > 18;
                        final count = large ? 2 : 3;
                        final discovery = products
                            .where(homeHasCataloguePhoto)
                            .skip(6)
                            .toList(growable: false);
                        return SliverPadding(
                          padding: V2.gutter,
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: count,
                                  mainAxisExtent: large ? 218 : 156,
                                  mainAxisSpacing: 10,
                                  crossAxisSpacing: 10,
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (_, i) => V2ProductCard(
                                key: ValueKey('feed-${discovery[i].id}'),
                                medicine: discovery[i],
                                referenceCompact: true,
                                live: !(data?.cached ?? false),
                              ),
                              childCount: discovery.length,
                            ),
                          ),
                        );
                      },
                    ),
                    SliverToBoxAdapter(child: _feedEnd(data, feed)),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _hero() {
    return ValueListenableBuilder<bool>(
      valueListenable: heroVisible,
      builder: (_, visible, _) => V2HeroCarousel(
        visible: visible,
        initialIndex: ref.read(homeScrollProvider).carouselIndex,
        onIndexChanged: (index) =>
            ref.read(homeScrollProvider).carouselIndex = index,
        campaigns: [
          (
            V2CampaignData(
              artwork: 'assets/home/reset/01_everyday_health.png',
              title: DariStrings.t(
                'سلامتی\nدر هر لحظه',
                'Care for\nevery moment',
              ),
              subtitle: DariStrings.t(
                'محصولات صحی برای زندگی روزانه',
                'Explore everyday health products',
              ),
              cta: DariStrings.t('خرید کنید', 'Shop now'),
            ),
            () => search(),
          ),
          (
            V2CampaignData(
              artwork: 'assets/home/reset/02_pharmacy_care.png',
              title: DariStrings.t('مراقبت با اطمینان', 'Care with confidence'),
              subtitle: DariStrings.t(
                'محصولات صحی را ببینید',
                'Explore health products',
              ),
              cta: DariStrings.t('مشاهده همه', 'Explore'),
            ),
            () => search(),
          ),
          (
            V2CampaignData(
              artwork: 'assets/home/reset/03_personal_care.png',
              title: DariStrings.t('مراقبت شخصی', 'Personal care'),
              subtitle: DariStrings.t(
                'محصولات مراقبتی را ببینید',
                'Explore care products',
              ),
              cta: DariStrings.t('مشاهده', 'Explore'),
            ),
            () => search(),
          ),
        ],
      ),
    );
  }

  List<Widget> _lowerSections(
    AsyncValue<List<Medicine>> collections,
    AsyncValue<List<Medicine>> otc,
    List<Medicine> recent,
    List<Medicine> products, {
    required bool live,
  }) {
    final selections = collections.value ?? const <Medicine>[];
    return [
      ..._collection(
        DariStrings.t(
          'مکمل‌های غذایی و تغذیه‌ای',
          'Dietary & nutritional supplements',
        ),
        homeCategoryProducts(selections, homeSupplementCategories),
        () => context.push('/categories'),
        live: live,
      ),
      if (collections.isLoading)
        const Padding(padding: V2.gutter, child: LinearProgressIndicator()),
      if (collections.hasError)
        V2Message(onRetry: () => ref.invalidate(homeCollectionsProvider)),
      const SizedBox(height: 16),
      HomeEditorialBanner(
        key: const Key('home-daily-care-banner'),
        artwork: 'assets/home/reset/daily_care.png',
        title: DariStrings.t('مراقبت‌های روزانه', 'Everyday care'),
        subtitle: DariStrings.t(
          'محصولات صحی را مرور کنید.',
          'Explore the health catalogue.',
        ),
        onTap: () => search(),
      ),
      ..._collection(
        DariStrings.t('محصولات بیشتر', 'More products'),
        (otc.value ?? const <Medicine>[])
            .where(homeHasCataloguePhoto)
            .where((m) => !products.take(6).any((first) => first.id == m.id))
            .take(9)
            .toList(),
        () => search('?prescription=otc'),
        live: live,
      ),
      const SizedBox(height: 16),
      HomeEditorialBanner(
        key: const Key('home-family-health-banner'),
        artwork: 'assets/home/reset/family_health.png',
        title: DariStrings.t('سلامت خانواده', 'Family health'),
        subtitle: DariStrings.t(
          'مراقبت با راهنمایی فارمسست',
          'Explore products with pharmacist guidance.',
        ),
        onTap: () => search(),
      ),
      ..._collection(
        DariStrings.t('مکمل‌های آهن', 'Iron supplements'),
        homeCategoryProducts(selections, homeIronCategories),
        () => context.push('/categories'),
        live: live,
      ),
      ..._collection(
        DariStrings.t(
          'مکمل‌های گیاهی و تغذیه‌ای',
          'Herbal & nutritional supplements',
        ),
        homeCategoryProducts(selections, homeOtherSupplementCategories),
        () => context.push('/categories'),
        live: live,
      ),
      if (recent.any(homeHasCataloguePhoto))
        ..._collection(
          DariStrings.t('اخیراً دیده‌شده', 'Recently viewed'),
          recent.where(homeHasCataloguePhoto).toList(),
          null,
          live: live,
        ),
      const SizedBox(height: 16),
      V2SectionHeading(
        DariStrings.t('محصولات بیشتر', 'More to discover'),
        onAll: () => search(),
      ),
      const SizedBox(height: 4),
    ];
  }

  List<Widget> _collection(
    String title,
    List<Medicine> items,
    VoidCallback? onAll, {
    required bool live,
  }) {
    if (items.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      V2SectionHeading(title, onAll: onAll),
      const SizedBox(height: 4),
      V2ProductRail(
        key: PageStorageKey('home-collection-$title'),
        items: items,
        live: live,
        referenceCompact: true,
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
    if (data.nextPage != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: OutlinedButton(
          onPressed: () => ref.read(homeFeedProvider.notifier).loadMore(),
          child: Text(DariStrings.t('محصولات بیشتر', 'Load more products')),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        children: [
          const V2Wordmark(),
          const SizedBox(height: 12),
          Text(
            DariStrings.t('پایان محصولات خانه', 'End of Home selection'),
            style: V2.text(16, weight: FontWeight.w600, color: V2.ink),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => search(),
            child: Text(
              DariStrings.t('مرور همهٔ محصولات', 'Browse the full catalogue'),
            ),
          ),
          TextButton.icon(
            onPressed: () => scroll.animateTo(
              0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            ),
            icon: const Icon(Icons.arrow_upward),
            label: Text(DariStrings.t('بازگشت به بالا', 'Back to top')),
          ),
        ],
      ),
    );
  }
}
