import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_settings.dart';
import '../../core/feature_flags.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/campaign.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/section.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/top_bar.dart';
import '../addresses/address_selector.dart';
import '../catalog/promotion_carousel.dart' show bannerAppLocation;
import 'home_discovery.dart';
import 'home_feed.dart';

class V2HomeScreen extends ConsumerStatefulWidget {
  const V2HomeScreen({super.key});
  @override
  ConsumerState<V2HomeScreen> createState() => _V2HomeScreenState();
}

class _V2HomeScreenState extends ConsumerState<V2HomeScreen> {
  late final ScrollController scroll;
  int campaignIndex = 0;
  @override
  void initState() {
    super.initState();
    scroll = ScrollController(
      initialScrollOffset: ref.read(homeScrollProvider).offset,
    );
    scroll.addListener(_onScroll);
  }

  void _onScroll() {
    ref.read(homeScrollProvider).offset = scroll.offset;
    final feed = ref.read(homeFeedProvider).asData?.value;
    if (scroll.position.extentAfter < 600 && feed != null && !feed.moreFailed) {
      ref.read(homeFeedProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(categoriesProvider);
    ref.invalidate(manufacturersProvider);
    ref.invalidate(promotionalBannersProvider);
    ref.invalidate(healthArticlesProvider);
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
    final feed = ref.watch(homeFeedProvider);
    final data = feed.asData?.value;
    final products = data?.items ?? const <Medicine>[];
    final categories = ref.watch(categoriesProvider);
    final brands = ref.watch(manufacturersProvider);
    final campaigns =
        ref.watch(promotionalBannersProvider).value ??
        const <PromotionalBanner>[];
    final articles =
        ref.watch(healthArticlesProvider).value ?? const <HealthArticle>[];
    final supplements = ref.watch(
      medicinesProvider(const CatalogueQuery(category: 'dietary-supplement')),
    );
    final otc = ref.watch(
      medicinesProvider(const CatalogueQuery(prescriptionRequired: false)),
    );
    final user = ref.watch(authProvider).value;
    final settings = ref.watch(appSettingsProvider).value;
    final addresses = user == null
        ? const <Address>[]
        : ref.watch(addressesProvider).value ?? const <Address>[];
    final addressId = user == null
        ? null
        : ref.watch(selectedAddressIdProvider).value;
    final address =
        addresses.where((a) => a.id == addressId).firstOrNull ??
        addresses.where((a) => a.isDefault).firstOrNull ??
        addresses.firstOrNull;
    final unread = user == null || settings?.notifications == false
        ? 0
        : ref
                  .watch(notificationsProvider)
                  .value
                  ?.where((n) => !n.isRead)
                  .length ??
              0;
    final recent =
        ref.watch(homeRecentProductsProvider).value ?? const <Medicine>[];
    return MainScaffold(
      destination: CustomerDestination.home,
      child: Scaffold(
        appBar: V2TopBar(
          onMenu: _menu,
          onAddress: () => showAddressSelector(context, ref),
          onNotifications: () => context.push('/notifications'),
          unread: unread,
          showNotifications:
              settings?.notifications != false &&
              FeatureFlags.notificationCenter,
          addressLabel: address == null
              ? DariStrings.t('انتخاب آدرس', 'Choose address')
              : address.city,
        ),
        body: RefreshIndicator(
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
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: V2SearchEntry(),
                    ),
                    Padding(padding: V2.gutter, child: _hero(campaigns)),
                    const SizedBox(height: 20),
                    categories.when(
                      data: (items) => items.isEmpty
                          ? const SizedBox.shrink()
                          : V2CategoryShortcuts(categories: items),
                      loading: () => const Padding(
                        padding: V2.gutter,
                        child: LinearProgressIndicator(),
                      ),
                      error: (_, _) => V2Message(
                        onRetry: () => ref.invalidate(categoriesProvider),
                      ),
                    ),
                    const SizedBox(height: 12),
                    V2SectionHeading(
                      DariStrings.t('محصولات منتخب', 'Featured products'),
                      onAll: () => search(),
                    ),
                    const SizedBox(height: 8),
                    if (products.isNotEmpty)
                      V2ProductRail(
                        items: products.take(6).toList(),
                        live: !(data?.cached ?? false),
                      )
                    else if (feed.isLoading)
                      const V2ProductSkeleton()
                    else
                      V2Message(
                        empty: !feed.hasError,
                        onRetry: feed.hasError ? _refresh : null,
                      ),
                    const SizedBox(height: V2.sectionGap),
                    Padding(
                      padding: V2.gutter,
                      child: V2Campaign(
                        key: const Key('home-prescription-banner'),
                        data: V2CampaignData(
                          artwork: 'assets/home/v2/prescription.webp',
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
                    ..._collection(
                      DariStrings.t('مکمل‌های غذایی', 'Dietary supplements'),
                      supplements,
                      () => search('?category=dietary-supplement'),
                    ),
                    if (brands.value?.isNotEmpty ?? false) ...[
                      const SizedBox(height: V2.sectionGap),
                      V2SectionHeading(
                        DariStrings.t('خرید از برندها', 'Shop by brand'),
                      ),
                      const SizedBox(height: 12),
                      V2BrandRail(brands: brands.value!),
                    ],
                    const SizedBox(height: V2.sectionGap),
                    V2EditorialPair(
                      onCatalogue: () => search(),
                      onSupplements: () =>
                          search('?category=dietary-supplement'),
                    ),
                    ..._collection(
                      DariStrings.t(
                        'محصولات بدون نسخه',
                        'Non-prescription products',
                      ),
                      otc,
                      () => search('?prescription=otc'),
                    ),
                    if (recent.isNotEmpty) ...[
                      const SizedBox(height: V2.sectionGap),
                      V2SectionHeading(
                        DariStrings.t('اخیراً دیده‌شده', 'Recently viewed'),
                      ),
                      const SizedBox(height: 8),
                      V2ProductRail(
                        items: recent,
                        live: !(data?.cached ?? false),
                      ),
                    ],
                    if (articles.isNotEmpty) ...[
                      const SizedBox(height: V2.sectionGap),
                      V2SectionHeading(
                        DariStrings.t('صحت و تندرستی', 'Health & wellness'),
                      ),
                      const SizedBox(height: 12),
                      V2ArticleRail(articles: articles),
                    ],
                    const SizedBox(height: V2.sectionGap),
                    Padding(
                      padding: V2.gutter,
                      child: V2Campaign(
                        data: V2CampaignData(
                          artwork: 'assets/home/v2/wellness.webp',
                          title: DariStrings.t(
                            'برای مراقبت روزانه',
                            'Care for every day',
                          ),
                          subtitle: DariStrings.t(
                            'محصولات درملتون را مرور کنید.',
                            'Explore the Darmalton catalogue.',
                          ),
                          cta: DariStrings.t('مشاهده همه', 'Shop products'),
                        ),
                        onTap: () => search(),
                      ),
                    ),
                    const SizedBox(height: V2.sectionGap),
                    V2SectionHeading(
                      DariStrings.t('محصولات بیشتر', 'More to discover'),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              SliverLayoutBuilder(
                builder: (context, c) {
                  final large = MediaQuery.textScalerOf(context).scale(14) > 18;
                  final count = large ? 1 : 2;
                  final width =
                      (c.crossAxisExtent - 32 - (count - 1) * 12) / count;
                  return SliverPadding(
                    padding: V2.gutter,
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: count,
                        mainAxisExtent: v2ProductHeight(
                          context,
                          width,
                          products,
                          live:
                              !(data?.cached ?? false) &&
                              !ref.watch(offlineProvider),
                        ),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (_, i) => V2ProductCard(
                          key: ValueKey('feed-${products[i].id}'),
                          medicine: products[i],
                          live: !(data?.cached ?? false),
                        ),
                        childCount: products.length,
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

  Widget _hero(List<PromotionalBanner> banners) {
    if (banners.isEmpty) {
      return V2Campaign(
        key: const Key('home-collection-banner'),
        data: V2CampaignData(
          artwork: 'assets/home/v2/catalogue.webp',
          title: DariStrings.t(
            'دوا و مراقبت،\nدر یک‌جا',
            'Medicine & care,\nin one place',
          ),
          subtitle: DariStrings.t(
            'محصولات صحی درملتون',
            'Explore health products',
          ),
          cta: DariStrings.t('خرید کنید', 'Shop now'),
        ),
        onTap: () => search(),
      );
    }
    final b = banners[campaignIndex % banners.length];
    final route = bannerAppLocation(b.actionUrl);
    return Column(
      children: [
        V2Campaign(
          data: V2CampaignData(
            artwork: b.imageUrl,
            network: true,
            title: DariStrings.isEnglish || b.titleDari.isEmpty
                ? b.title
                : b.titleDari,
            cta: DariStrings.t('مشاهده', 'Explore'),
          ),
          onTap: route == null ? null : () => context.push(route),
        ),
        if (banners.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < banners.length; i++)
                  IconButton(
                    tooltip: '${i + 1} / ${banners.length}',
                    onPressed: () => setState(() => campaignIndex = i),
                    icon: Icon(
                      Icons.circle,
                      size: i == campaignIndex ? 10 : 6,
                      color: i == campaignIndex ? V2.action : V2.line,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _collection(
    String title,
    AsyncValue<List<Medicine>> items,
    VoidCallback onAll,
  ) {
    if (items.value?.isEmpty ?? true) return const [];
    return [
      const SizedBox(height: V2.sectionGap),
      V2SectionHeading(title, onAll: onAll),
      const SizedBox(height: 8),
      V2ProductRail(
        items: items.value!,
        live: !(ref.watch(homeFeedProvider).value?.cached ?? true),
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
    if (data.cached) return V2Message(onRetry: _refresh);
    if (data.moreFailed) {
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
            DariStrings.t(
              'همهٔ محصولات را دیدید',
              'You’ve seen all available products',
            ),
            style: V2.text(16, weight: FontWeight.w600, color: V2.ink),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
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

  void _menu() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in [
            (
              '/profile',
              DariStrings.t('حساب کاربری', 'Account'),
              Icons.person_outline,
            ),
            (
              '/orders',
              DariStrings.t('سفارش‌های من', 'My orders'),
              Icons.receipt_long_outlined,
            ),
            (
              '/settings',
              DariStrings.t('تنظیمات', 'Settings'),
              Icons.settings_outlined,
            ),
          ])
            ListTile(
              leading: Icon(entry.$3),
              title: Text(entry.$2),
              onTap: () {
                Navigator.pop(sheet);
                context.push(entry.$1);
              },
            ),
        ],
      ),
    ),
  );
}
