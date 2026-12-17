import '../../core/review_timings.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/customer_navigation.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold;
import '../../presentation/v2/money.dart';
import '../../presentation/v2/offline_state.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/section.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/top_bar.dart';
import '../notifications/notification_data.dart';
import '../catalog/promotion_carousel.dart';
import 'home_feed.dart';
import 'home_offers.dart';
import 'home_sections.dart';
import 'published_content.dart';
import 'stitch_discovery.dart';

class V2HomeScreen extends ConsumerStatefulWidget {
  const V2HomeScreen({super.key});
  @override
  ConsumerState<V2HomeScreen> createState() => _V2HomeScreenState();
}

class _V2HomeScreenState extends ConsumerState<V2HomeScreen>
    with WidgetsBindingObserver {
  late final ScrollController scroll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final memory = ref.read(homeScrollProvider);
    scroll = ScrollController(initialScrollOffset: memory.offset)
      ..addListener(() {
        final position = scroll.position;
        memory.offset = position.pixels.clamp(0, position.maxScrollExtent);
        if (position.extentAfter > 520 || position.pixels <= 0) return;
        final feed = ref.read(homeFeedProvider).value;
        if (feed?.nextPage != null && !feed!.moreFailed && !feed.loadingMore) {
          ref.read(homeFeedProvider.notifier).loadMore();
        }
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _refreshContent();
  }

  void _refreshContent() {
    ref.invalidate(promotionalBannersProvider);
    ref.invalidate(featuredPacksProvider);
    ref.invalidate(publishedNoticesProvider);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final t = DariStrings.t;
    final feed = ref.watch(homeFeedProvider);
    final data = feed.value;
    if (ReviewTimings.enabled) {
      ReviewTimings.mark('home-interactive');
      if (data != null && data.items.isNotEmpty) {
        ReviewTimings.mark('products');
        if (!data.cached) ReviewTimings.mark('fresh-products');
      }
    }
    final feedItems = data?.items ?? const <Medicine>[];
    final online = !ref.watch(offlineProvider) && data?.cached != true;
    final cart = ref.watch(
      cartProvider.select((s) => s.value?.items.length ?? 0),
    );
    final user = ref.watch(authProvider.select((s) => s.value?.id));
    final unread = user == null ? 0 : ref.watch(unreadCountProvider).value ?? 0;
    final supplementCandidates =
        ref.watch(homeWellnessPreviewProvider('daily-supplements')).value ??
        const <Medicine>[];
    final offers = online
        ? (ref.watch(homeOffersProvider).value ?? const <Medicine>[])
              .map(VerifiedHomeOffer.fromMedicine)
              .whereType<VerifiedHomeOffer>()
              .map((o) => o.exactSku)
              .take(4)
              .toList()
        : const <Medicine>[];
    final reserved = offers.map((m) => m.id).toSet();
    final featured = online
        ? ref.watch(featuredPacksProvider).asData?.value
        : null;
    final items = withFeaturedPacks(
      [...?featured?['HOME_FEATURED'], ...?featured?['HOME_RECOMMENDED']],
      feedItems,
    ).where((m) => !reserved.contains(homeCatalogueBaseVariant(m).id)).toList();
    final cms = online
        ? (ref.watch(promotionalBannersProvider).value ??
              const <PromotionalBanner>[])
        : const <PromotionalBanner>[];
    // Keep the editorial area stable as the feed grows. Never take a newly
    // paginated product out of a customer's scroll position to fill a shelf.
    reserved.addAll(items.take(11).map((m) => homeCatalogueBaseVariant(m).id));
    final supplements = online
        ? supplementCandidates
              .where((m) => reserved.add(homeCatalogueBaseVariant(m).id))
              .take(4)
              .toList()
        : const <Medicine>[];
    final economy = [...offers];
    if (economy.isEmpty && online) {
      economy.addAll(
        items
            .skip(11)
            .take(7)
            .map(homeCatalogueBaseVariant)
            .where(
              (m) =>
                  !reserved.contains(m.id) &&
                  m.inStock &&
                  m.canOrder &&
                  !m.prescriptionRequired &&
                  m.currentPrice != null,
            ),
      );
      economy.sort(
        (a, b) => (double.tryParse(a.currentPrice!) ?? double.infinity)
            .compareTo(double.tryParse(b.currentPrice!) ?? double.infinity),
      );
    }
    reserved.addAll(economy.take(4).map((m) => m.id));
    final additional = items
        .skip(11)
        .where((m) => !reserved.contains(homeCatalogueBaseVariant(m).id))
        .toList();
    final recent =
        ref.watch(homeRecentProductsProvider).asData?.value ??
        const <Medicine>[];
    Future<void> refresh() async {
      ref.invalidate(homeOffersProvider);
      ref.invalidate(homeWellnessPreviewProvider('daily-supplements'));
      ref.invalidate(homeRecentProductsProvider);
      _refreshContent();
      await ref.read(homeFeedProvider.notifier).refresh();
    }

    void open(String route) => openCustomerLocation(context, route);
    Widget action(
      String key,
      String label,
      IconData icon,
      String path,
      int count,
    ) => IconButton(
      key: Key(key),
      tooltip: label,
      onPressed: () => open(path),
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 44),
        minimumSize: const Size(40, 44),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Badge(
        isLabelVisible: count > 0,
        alignment: AlignmentDirectional.topEnd,
        offset: const Offset(5, -4),
        label: key == 'header-cart'
            ? Text(formatV2Count(count, language))
            : null,
        backgroundColor: V2.action,
        child: Icon(icon, size: 21),
      ),
    );
    Widget heading(String title, String route, {String? link}) => Padding(
      padding: V2.gutter,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: V2.text(
                14,
                weight: FontWeight.w700,
                color: V2.of(context).ink,
              ),
            ),
          ),
          InkWell(
            onTap: () => open(route),
            child: Text(
              link ?? t('مشاهده همه', 'View all'),
              style: V2.text(
                11,
                color: V2.of(context).action,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    Widget rail(
      String key,
      String title,
      String route,
      List<Medicine> list, {
      StitchHomeCard card = StitchHomeCard.shelf,
      int? columns,
      String? link,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(title, route, link: link),
        const SizedBox(height: 8),
        V2ProductRail(
          key: PageStorageKey(key),
          items: list.take(9).toList(),
          live: online,
          presentation: ProductCardPresentation.homeDiscovery,
          stitchHome: card,
          stitchColumns: columns,
        ),
      ],
    );
    Widget service(
      String label,
      IconData icon,
      String route, {
      required Color fill,
      required Color foreground,
      Color? iconColor,
      bool outlined = false,
    }) => Expanded(
      child: InkWell(
        onTap: () => open(route),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              height: 32,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(12),
                border: outlined
                    ? Border.all(color: V2.of(context).line)
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 15, color: iconColor ?? foreground),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V2.text(
                        11,
                        color: foreground,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Widget page(double sideInset) => MainScaffold(
      destination: CustomerDestination.home,
      stitchHomeNavigation: true,
      onOfflineRetry: refresh,
      hasUsableContent: feedItems.isNotEmpty,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 50,
          titleSpacing: sideInset + 14,
          centerTitle: false,
          title: const Padding(
            padding: EdgeInsets.only(top: 10),
            child: V2Wordmark(key: Key('home-wordmark')),
          ),
          actions: [
            Padding(
              padding: EdgeInsetsDirectional.only(end: sideInset + 14, top: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  action(
                    'home-support',
                    t('پشتیبانی', 'Support', pashto: 'مرسته'),
                    Icons.headset_mic_outlined,
                    '/settings/contact?compose=1',
                    0,
                  ),
                  action(
                    'notification-button',
                    t('اعلان‌ها', 'Notifications'),
                    StitchSymbols.notifications,
                    '/notifications',
                    unread,
                  ),
                  const SizedBox(width: 4),
                  action(
                    'header-cart',
                    t('سبد خرید', 'Cart'),
                    StitchSymbols.shoppingBag,
                    '/cart',
                    cart,
                  ),
                ],
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(59),
            child: Container(
              width: double.infinity,
              foregroundDecoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0x99e2e5e7))),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sideInset + 14,
                  8,
                  sideInset + 14,
                  11,
                ),
                child: SizedBox(
                  height: 40,
                  key: const Key('stitch-home-search'),
                  child: Material(
                    color: V2.of(context).panel,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: V2.of(context).line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: const Key('home-search'),
                            onTap: () => open('/search'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    StitchSymbols.search,
                                    size: 18,
                                    color: V2.of(context).muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      t(
                                        'جستجوی دوا، ویتامین یا مراقبت پوست…',
                                        'Search medicines, vitamins or skin care…',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textDirection: V2.readingDirection(
                                        context,
                                      ),
                                      style: V2.text(
                                        12,
                                        color: V2.of(context).muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: IconButton(
                            tooltip: t(
                              'ارسال تصویر نسخه',
                              'Upload prescription',
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 40,
                              height: 40,
                            ),
                            icon: Icon(
                              StitchSymbols.photoCamera,
                              color: V2.of(context).action,
                              size: 19,
                            ),
                            onPressed: () => open('/prescription'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: CustomScrollView(
                key: const PageStorageKey('v2-home-scroll'),
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  SliverList.list(
                    children: [
                      if (!online && items.isEmpty && feed.hasError)
                        V2OfflineState(onRetry: refresh)
                      else ...[
                        const EditorialHero(),
                        const SizedBox(height: 16),
                        const Padding(
                          padding: V2.gutter,
                          child: PublishedNotices(placement: 'HOME'),
                        ),
                        const DepartmentPhotos(),
                        const SizedBox(height: 2),
                        Padding(
                          padding: V2.gutter,
                          child: Row(
                            key: const Key('stitch-home-shortcuts'),
                            children: [
                              service(
                                t('ارسال نسخه', 'Prescription'),
                                StitchSymbols.documentScanner,
                                '/prescription',
                                fill: V2.of(context).action,
                                foreground: V2.of(context).panel,
                              ),
                              const SizedBox(width: 6),
                              service(
                                t('تخفیف‌ها', 'Offers'),
                                StitchSymbols.percent,
                                '/search?offers=true',
                                fill: V2.of(context).tint,
                                foreground: V2.of(context).deepTintInk,
                              ),
                              const SizedBox(width: 6),
                              service(
                                t('تحویل فوری', 'Express delivery'),
                                StitchSymbols.bolt,
                                '/addresses',
                                fill: V2.of(context).panel,
                                foreground: V2.of(context).ink,
                                iconColor: V2.of(context).action,
                                outlined: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (data?.cached == true)
                          Padding(
                            padding: V2.gutter,
                            child: Text(
                              data!.checking
                                  ? t(
                                      'بررسی قیمت و موجودی…',
                                      'Checking prices and availability…',
                                    )
                                  : t(
                                      'موجودی و قیمت‌ها پس از اتصال به‌روز می‌شوند.',
                                      'Reconnect to update prices and availability.',
                                    ),
                              textDirection: V2.readingDirection(context),
                              style: V2.of(context).text(12),
                            ),
                          ),
                        if (feed.isLoading && items.isEmpty)
                          const V2ProductSkeleton()
                        else if (feed.hasError && items.isEmpty)
                          V2Message(onRetry: refresh)
                        else if (items.isEmpty && offers.isEmpty)
                          V2Message(empty: true, onRetry: refresh),
                        if (items.isNotEmpty)
                          rail(
                            'home-collection-featured',
                            t('منتخب‌های برای شما', 'Selected for you'),
                            '/search',
                            items.take(5).toList(),
                          ),
                        if (items.length > 5) ...[
                          const SizedBox(height: 16),
                          KeyedSubtree(
                            key: const Key('stitch-home-popular'),
                            child: rail(
                              'home-collection-popular',
                              t('اقلام پرکاربرد', 'Popular essentials'),
                              '/search',
                              items.skip(5).take(6).toList(),
                              card: StitchHomeCard.popular,
                              columns: 3,
                              link: t('همه محصولات', 'All products'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Padding(
                          padding: V2.gutter,
                          child: DecoratedBox(
                            key: const Key('stitch-home-prescription'),
                            decoration: BoxDecoration(
                              color: V2.of(context).tint,
                              borderRadius: V2.cardRadius,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t(
                                            'سرویس نسخه داکتر',
                                            'Prescription service',
                                          ),
                                          style: V2.text(
                                            10,
                                            color: V2.of(context).deepTintInk,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          t(
                                            'ارسال عکس نسخه برای بررسی',
                                            'Send a prescription for review',
                                          ),
                                          style: V2
                                              .of(context)
                                              .text(
                                                13,
                                                weight: FontWeight.w700,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  InkWell(
                                    onTap: () => open('/prescription'),
                                    borderRadius: BorderRadius.circular(99),
                                    child: Container(
                                      height: 32,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        color: V2.of(context).ink,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            StitchSymbols.uploadFile,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            t('ارسال نسخه', 'Upload'),
                                            style: V2.text(
                                              11,
                                              color: Colors.white,
                                              weight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (supplements.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          rail(
                            'home-collection-supplements',
                            t(
                              'ویتامین‌ها و مراقبت پوست',
                              'Vitamins & skin care',
                            ),
                            '/collections/daily-supplements',
                            supplements.take(4).toList(),
                          ),
                        ],
                        if (cms.isNotEmpty)
                          Padding(
                            padding: V2.gutter,
                            child: PromotionCarousel(banners: cms),
                          ),
                        const SizedBox(height: 16),
                        Padding(
                          padding: V2.gutter,
                          child: Card(
                            key: const Key('stitch-home-family'),
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () =>
                                  open('/search?shopper_category=baby-care'),
                              child: Padding(
                                padding: const EdgeInsets.all(1),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 7,
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              t(
                                                'بسته‌های صحی فامیلی',
                                                'Family wellness packs',
                                              ),
                                              style: V2.text(
                                                10,
                                                color: V2.of(context).action,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              t(
                                                'مراقبت کامل برای مادر و طفل',
                                                'Care for mother and baby',
                                              ),
                                              style: V2.text(
                                                14,
                                                height: 1.375,
                                                color: V2.of(context).ink,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Container(
                                              constraints: const BoxConstraints(
                                                minHeight: 28,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: V2.of(context).ice,
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                              ),
                                              child: Text(
                                                t(
                                                  'مشاهده بسته‌ها',
                                                  'View packs',
                                                ),
                                                style: V2
                                                    .of(context)
                                                    .text(
                                                      11,
                                                      weight: FontWeight.w600,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 5,
                                      child: SizedBox(
                                        height: 112,
                                        child: Image.asset(
                                          'assets/stitch/family-banner.webp',
                                          fit: BoxFit.cover,
                                          cacheWidth: 360,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (economy.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          rail(
                            'home-collection-offers',
                            t('پیشنهادات اقتصادی', 'Everyday value'),
                            offers.isEmpty ? '/search' : '/search?offers=true',
                            economy.take(4).toList(),
                            card: StitchHomeCard.economy,
                            columns: 4,
                            link: t('همه', 'All'),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Padding(
                          padding: V2.gutter,
                          child: Container(
                            key: const Key('stitch-home-trust'),
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 8,
                            ),
                            decoration: BoxDecoration(
                              color: V2.of(context).panel,
                              borderRadius: V2.cardRadius,
                              border: Border.all(color: V2.of(context).line),
                            ),
                            child: Row(
                              children: [
                                for (final (index, service)
                                    in <(IconData, String)>[
                                      (
                                        StitchSymbols.verifiedUser,
                                        t('بررسی فارمسست', 'Pharmacist review'),
                                      ),
                                      (
                                        StitchSymbols.localShipping,
                                        t('تحویل در کابل', 'Kabul delivery'),
                                      ),
                                      (
                                        StitchSymbols.payments,
                                        t(
                                          'پرداخت هنگام تحویل',
                                          'Pay on delivery',
                                        ),
                                      ),
                                    ].indexed)
                                  Expanded(
                                    child: Container(
                                      decoration: index != 1
                                          ? null
                                          : BoxDecoration(
                                              border: Border.symmetric(
                                                vertical: BorderSide(
                                                  color: V2.of(context).line,
                                                ),
                                              ),
                                            ),
                                      child: Column(
                                        children: [
                                          Icon(
                                            service.$1,
                                            size: 18,
                                            color: V2.of(context).action,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            service.$2,
                                            textAlign: TextAlign.center,
                                            style: V2
                                                .of(context)
                                                .text(
                                                  10,
                                                  weight: FontWeight.w700,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (additional.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 18, bottom: 10),
                        child: heading(
                          t('محصولات بیشتر', 'More products'),
                          '/search',
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: V2.gutter,
                      sliver: V2MedicineGrid(
                        key: const Key('home-discovery'),
                        items: additional,
                        live: online,
                        sliver: true,
                      ),
                    ),
                  ],
                  if (data?.nextPage != null)
                    SliverToBoxAdapter(
                      child: Center(
                        child: data!.loadingMore
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: CircularProgressIndicator(),
                              )
                            : TextButton(
                                key: const Key('home-load-more'),
                                onPressed: ref
                                    .read(homeFeedProvider.notifier)
                                    .loadMore,
                                child: Text(
                                  data.moreFailed
                                      ? t('تلاش دوباره', 'Try again')
                                      : t(
                                          'نمایش محصولات بیشتر',
                                          'See more products',
                                        ),
                                ),
                              ),
                      ),
                    )
                  else if (online && additional.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          t(
                            'تمام محصولات موجود نمایش داده شد',
                            'All available products shown',
                          ),
                          key: const Key('home-discovery-end'),
                          textAlign: TextAlign.center,
                          style: V2.text(12, color: V2.of(context).muted),
                        ),
                      ),
                    ),
                  // Place updates to history below discovery so a new detail
                  // visit cannot push the previously visible row down.
                  if (recent.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: rail(
                          'home-collection-recent',
                          t('تازه مشاهده کردید', 'Recently viewed'),
                          '/search',
                          recent,
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 18)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (_, bounds) =>
          page(((bounds.maxWidth - 390) / 2).clamp(0.0, double.infinity)),
    );
  }
}
