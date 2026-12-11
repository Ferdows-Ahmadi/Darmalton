import 'package:flutter/material.dart';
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
import 'stitch_discovery.dart';

class V2HomeScreen extends ConsumerWidget {
  const V2HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = Localizations.localeOf(context).languageCode;
    final t = DariStrings.t;
    final feed = ref.watch(homeFeedProvider);
    final data = feed.value;
    final feedItems = data?.items ?? const <Medicine>[];
    final online = !ref.watch(offlineProvider) && data?.cached != true;
    final cart = ref.watch(
      cartProvider.select((s) => s.value?.items.length ?? 0),
    );
    final user = ref.watch(authProvider.select((s) => s.value?.id));
    final unread = user == null ? 0 : ref.watch(unreadCountProvider).value ?? 0;
    final supplements =
        ref.watch(homeWellnessPreviewProvider('daily-supplements')).value ??
        const <Medicine>[];
    final offers = online
        ? (ref.watch(homeOffersProvider).value ?? const <Medicine>[])
              .map(VerifiedHomeOffer.fromMedicine)
              .whereType<VerifiedHomeOffer>()
              .map((o) => o.exactSku)
              .toList()
        : const <Medicine>[];
    final reserved = offers.map((m) => m.id).toSet();
    final items = feedItems
        .where((m) => !reserved.contains(homeCatalogueBaseVariant(m).id))
        .toList();
    final cms = online
        ? (ref.watch(promotionalBannersProvider).value ??
                  const <PromotionalBanner>[])
              .where((b) => bannerAppLocation(b.actionUrl) != null)
              .toList()
        : const <PromotionalBanner>[];
    final recent =
        ref.watch(homeRecentProductsProvider).value ?? const <Medicine>[];
    Future<void> refresh() async {
      ref.invalidate(homeOffersProvider);
      ref.invalidate(homeWellnessPreviewProvider('daily-supplements'));
      ref.invalidate(homeRecentProductsProvider);
      ref.invalidate(promotionalBannersProvider);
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
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text(formatV2Count(count, language)),
        backgroundColor: V2.tint,
        textColor: V2.selectedInk,
        child: Icon(icon, size: 22, color: V2.onAction),
      ),
    );
    Widget heading(String title, String route) => Padding(
      padding: V2.gutter,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: V2.text(15, weight: FontWeight.w700, color: V2.ink),
            ),
          ),
          TextButton(
            onPressed: () => open(route),
            child: Text(
              t('مشاهده همه', 'View all'),
              style: V2.text(11, color: V2.action, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    Widget rail(String key, String title, String route, List<Medicine> list) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(title, route),
            V2ProductRail(
              key: PageStorageKey(key),
              items: list.take(9).toList(),
              live: online,
              presentation: ProductCardPresentation.homeDiscovery,
            ),
          ],
        );
    Widget service(
      String label,
      IconData icon,
      String route, {
      bool primary = false,
    }) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: TextButton.icon(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 42),
            backgroundColor: primary ? V2.action : V2.ice,
            foregroundColor: primary ? V2.onAction : V2.selectedInk,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: Icon(icon, size: 16),
          label: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          onPressed: () => open(route),
        ),
      ),
    );
    return MainScaffold(
      destination: CustomerDestination.home,
      onOfflineRetry: refresh,
      hasUsableContent: feedItems.isNotEmpty,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 48,
          titleSpacing: 14,
          centerTitle: false,
          backgroundColor: V2.brand,
          title: const V2Wordmark(
            onBrandSurface: true,
            key: Key('home-wordmark'),
          ),
          actions: [
            action(
              'notification-button',
              t('اعلان‌ها', 'Notifications'),
              Icons.notifications_none,
              '/notifications',
              unread,
            ),
            action(
              'header-cart',
              t('سبد خرید', 'Cart'),
              Icons.shopping_bag_outlined,
              '/cart',
              cart,
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(49),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 7),
              child: Material(
                color: V2.input,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: V2.line),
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
                              const Icon(
                                Icons.search,
                                size: 18,
                                color: V2.muted,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  t(
                                    'جستجوی دوا، ویتامین یا مراقبت پوست…',
                                    'Search medicines, vitamins or skin care…',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: V2.text(12, color: V2.muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: t('ارسال تصویر نسخه', 'Upload prescription'),
                      icon: const Icon(
                        Icons.photo_camera_outlined,
                        color: V2.action,
                        size: 19,
                      ),
                      onPressed: () => open('/prescription'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            key: const PageStorageKey('v2-home-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 8, bottom: 18),
            children: [
              if (!online && items.isEmpty && feed.hasError)
                V2OfflineState(onRetry: refresh)
              else ...[
                const EditorialHero(),
                const SizedBox(height: 12),
                const DepartmentPhotos(),
                Padding(
                  padding: V2.gutter,
                  child: Row(
                    children: [
                      service(
                        t('ارسال نسخه', 'Prescription'),
                        Icons.upload_file_outlined,
                        '/prescription',
                        primary: true,
                      ),
                      service(
                        t('تخفیف‌ها', 'Offers'),
                        Icons.percent,
                        '/search?offers=true',
                      ),
                      service(
                        t('تحویل', 'Delivery'),
                        Icons.local_shipping_outlined,
                        '/addresses',
                      ),
                    ],
                  ),
                ),
                if (data?.cached == true)
                  Padding(
                    padding: V2.gutter,
                    child: Text(
                      t(
                        'موجودی و قیمت‌ها پس از اتصال به‌روز می‌شوند.',
                        'Reconnect to update prices and availability.',
                      ),
                      style: V2.text(12),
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
                    items.take(6).toList(),
                  ),
                if (items.length > 6) ...[
                  heading(
                    t('از فهرست دواخانه', 'From the pharmacy'),
                    '/search',
                  ),
                  Padding(
                    padding: V2.gutter,
                    child: V2MedicineGrid(
                      items: items.skip(6).take(6).toList(),
                      live: online,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Padding(
                  padding: V2.gutter,
                  child: ListTile(
                    tileColor: V2.tint,
                    shape: const RoundedRectangleBorder(
                      borderRadius: V2.cardRadius,
                    ),
                    title: Text(
                      t('خدمات نسخه داکتر', 'Prescription service'),
                      style: V2.text(11, color: V2.action),
                    ),
                    subtitle: Text(
                      t(
                        'ارسال عکس نسخه برای بررسی',
                        'Send a prescription for review',
                      ),
                      style: V2.text(14, weight: FontWeight.w700),
                    ),
                    trailing: const Icon(
                      Icons.upload_file_outlined,
                      color: V2.ink,
                    ),
                    onTap: () => open('/prescription'),
                  ),
                ),
                if (supplements.isNotEmpty)
                  rail(
                    'home-collection-supplements',
                    t('ویتامین‌ها و مکمل‌ها', 'Vitamins and supplements'),
                    '/collections/daily-supplements',
                    supplements,
                  ),
                if (cms.isNotEmpty)
                  Padding(
                    padding: V2.gutter,
                    child: PromotionCarousel(banners: cms),
                  ),
                const SizedBox(height: 12),
                Padding(
                  padding: V2.gutter,
                  child: Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => open('/search?shopper_category=baby-care'),
                      child: Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t('مراقبت خانواده', 'Family care'),
                                    style: V2.text(
                                      11,
                                      color: V2.action,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    t(
                                      'مراقبت برای مادر و طفل',
                                      'Care for mother and baby',
                                    ),
                                    style: V2.text(
                                      15,
                                      color: V2.ink,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    t('مشاهده محصولات', 'Explore products'),
                                    style: V2.text(11, color: V2.muted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 115,
                            height: 96,
                            child: Image.asset(
                              'assets/stitch/family-banner.webp',
                              fit: BoxFit.cover,
                              cacheWidth: 360,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (offers.isNotEmpty)
                  rail(
                    'home-collection-offers',
                    t('پیشنهادهای اقتصادی', 'Current offers'),
                    '/search?offers=true',
                    offers,
                  ),
                if (recent.isNotEmpty)
                  rail(
                    'home-collection-recent',
                    t('تازه مشاهده کردید', 'Recently viewed'),
                    '/search',
                    recent,
                  ),
                const SizedBox(height: 12),
                Padding(
                  padding: V2.gutter,
                  child: OutlinedButton.icon(
                    onPressed: () => open('/categories'),
                    icon: const Icon(Icons.grid_view, size: 16),
                    label: Text(
                      t('همه دسته‌بندی‌ها', 'Browse all departments'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
