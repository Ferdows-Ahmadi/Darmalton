import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/money.dart';
import '../../presentation/v2/offline_state.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/product_detail_components.dart';
import '../../presentation/v2/product_system.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/tokens.dart';
import 'product_detail_repository.dart';

class MedicineDetailScreen extends ConsumerWidget {
  const MedicineDetailScreen({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(productDetailProvider(id));
    final isOffline = ref.watch(offlineProvider);
    void retry() => ref.invalidate(productDetailProvider(id));
    void back() => context.canPop() ? context.pop() : context.go('/catalogue');
    return MainScaffold(
      destination: CustomerDestination.categories,
      fallbackPath: '/catalogue',
      hasUsableContent: state.asData != null,
      onOfflineRetry: retry,
      showBottomNavigation: false,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            Positioned.fill(
              child: state.when(
                skipLoadingOnRefresh: false,
                loading: () => const _DetailSkeleton(),
                error: (error, _) => _DetailError(error: error, retry: retry),
                data: (data) => !data.live || isOffline
                    ? V2OfflineState(onRetry: retry)
                    : _DetailBody(
                        key: ValueKey(id),
                        data: data,
                        initialId: id,
                        retry: retry,
                      ),
              ),
            ),
            if (state.asData?.value.live != true || isOffline)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 12,
                left: 24,
                child: V2DetailBackButton(onPressed: back),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailBody extends ConsumerStatefulWidget {
  const _DetailBody({
    required this.data,
    required this.initialId,
    required this.retry,
    super.key,
  });
  final ProductDetailData data;
  final String initialId;
  final VoidCallback retry;
  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  late String selectedId;
  int quantity = 1;
  bool busy = false, added = false;
  Medicine get family => widget.data.family;
  Medicine get selected =>
      family.variants.where((m) => m.id == selectedId).firstOrNull ??
      family.variants.first;
  @override
  void initState() {
    super.initState();
    selectedId = widget.initialId;
    Future.microtask(
      () =>
          ref.read(recentlyViewedProvider.notifier).remember(widget.initialId),
    );
  }

  void choose(Medicine m) => setState(() {
    selectedId = m.id;
    quantity = 1;
    added = false;
  });
  Future<void> purchase() async {
    final item = selected;
    if (busy ||
        !widget.data.live ||
        ref.read(offlineProvider) ||
        !item.inStock) {
      return;
    }
    if (item.prescriptionRequired) {
      context.push('/prescription?medicineId=${Uri.encodeComponent(item.id)}');
      return;
    }
    setState(() => busy = true);
    try {
      await ref.read(cartProvider.notifier).add(item, quantity: quantity);
      if (!mounted) return;
      setState(() => added = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          showCloseIcon: true,
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(
            DariStrings.t('محصول به سبد اضافه شد.', 'Product added to cart.'),
          ),
          action: SnackBarAction(
            label: DariStrings.t('مشاهده سبد', 'View cart'),
            onPressed: () => context.push('/cart'),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              DariStrings.t(
                'افزودن ممکن نشد. قیمت و موجودی را تازه‌سازی کنید.',
                'Could not add this item. Refresh price and availability.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = selected;
    final live = widget.data.live && !ref.watch(offlineProvider);
    final canPurchase = live && m.inStock && !busy;
    final related = live
        ? ref.watch(productRelatedProvider(m.categorySlug))
        : null;
    final items =
        related?.asData?.value
            .where((r) => r.familyKey != family.familyKey)
            .take(8)
            .toList() ??
        <Medicine>[];
    return SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: () async {
          widget.retry();
          await ref.read(productDetailProvider(widget.initialId).future);
        },
        child: ListView(
          key: PageStorageKey('detail-${widget.initialId}'),
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            V2ProductGallery(
              key: ValueKey('gallery-${widget.initialId}'),
              medicine: m,
              family: family,
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/catalogue'),
            ),
            Transform.translate(
              offset: const Offset(0, -26),
              child: Container(
                key: const Key('detail-purchase-panel'),
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 18),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCFEFE),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(32),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x180F4550),
                      blurRadius: 26,
                      offset: Offset(0, -5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD8DC),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, box) {
                        final identity = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.displayName,
                              key: const Key('detail-name'),
                              style: V2.text(
                                22,
                                weight: FontWeight.w700,
                                color: V2.ink,
                                height: 1.25,
                              ),
                            ),
                            if (m.manufacturer.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                m.manufacturer,
                                style: V2.text(12, color: V2.muted),
                              ),
                            ],
                          ],
                        );
                        final quantityControl = V2QuantitySelector(
                          quantity: quantity,
                          maximum: m.availableQuantity,
                          onChanged: canPurchase
                              ? (n) => setState(() {
                                  quantity = n;
                                  added = false;
                                })
                              : null,
                        );
                        final compactRow =
                            box.maxWidth >= 330 &&
                            MediaQuery.textScalerOf(context).scale(14) <= 17;
                        if (m.prescriptionRequired) return identity;
                        return compactRow
                            ? Row(
                                children: [
                                  Expanded(child: identity),
                                  const SizedBox(width: 12),
                                  quantityControl,
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  identity,
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: quantityControl,
                                  ),
                                ],
                              );
                      },
                    ),
                    const SizedBox(height: 12),
                    V2VariantSelector(
                      family: family,
                      selected: m,
                      enabled: !busy,
                      onSelected: choose,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            live && m.price != null
                                ? formatV2Afn(
                                    m.price!,
                                    DariStrings.isEnglish ? 'en' : 'fa',
                                  )
                                : DariStrings.t(
                                    'قیمت زنده در دسترس نیست',
                                    'Live price unavailable',
                                  ),
                            key: const Key('detail-price'),
                            style: V2.text(
                              24,
                              height: 1.25,
                              weight: FontWeight.w700,
                              color: V2.ink,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: m.inStock
                                ? const Color(0xFFE5F5EB)
                                : V2.surface,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.circle,
                                size: 7,
                                color: m.inStock ? V2.success : V2.muted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                m.inStock
                                    ? DariStrings.t('موجود', 'In stock')
                                    : DariStrings.t('ناموجود', 'Out of stock'),
                                key: const Key('detail-stock'),
                                style: V2.text(
                                  12,
                                  color: m.inStock ? V2.success : V2.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (m.prescriptionRequired) ...[
                      const SizedBox(height: 10),
                      const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: V2PrescriptionBadge(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('detail-purchase'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        textStyle: V2.text(14, weight: FontWeight.w700),
                      ),
                      onPressed: canPurchase ? purchase : null,
                      icon: AnimatedSwitcher(
                        duration: V2Motion.of(context, V2Motion.quick),
                        child: busy
                            ? const SizedBox.square(
                                key: ValueKey('pending'),
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                m.prescriptionRequired
                                    ? Icons.upload_file_outlined
                                    : added
                                    ? Icons.check
                                    : Icons.add_shopping_cart_outlined,
                                key: ValueKey(added),
                                size: 20,
                              ),
                      ),
                      label: Text(
                        m.prescriptionRequired
                            ? DariStrings.t(
                                'ارسال نسخه برای بررسی',
                                'Upload prescription for review',
                              )
                            : added
                            ? DariStrings.t(
                                'دوباره به سبد اضافه شود',
                                'Add another to cart',
                              )
                            : DariStrings.addToCart,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    V2ProductInformation(medicine: m),
                    if (items.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text(
                        DariStrings.t(
                          'محصولات بیشتر در این دسته',
                          'More in this category',
                        ),
                        style: V2.text(
                          18,
                          weight: FontWeight.w700,
                          color: V2.ink,
                        ),
                      ),
                      const SizedBox(height: 12),
                      V2ProductRail(items: items, live: live),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.error, required this.retry});
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    final missing =
        error is ApiException && (error as ApiException).statusCode == 404;
    final offline =
        error is ApiException && (error as ApiException).statusCode == null;
    if (offline) return V2OfflineState(onRetry: retry);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 40),
        Icon(
          missing
              ? Icons.inventory_2_outlined
              : offline
              ? Icons.wifi_off_outlined
              : Icons.error_outline,
          size: 36,
          color: missing ? V2.action : const Color(0xFFA95050),
        ),
        const SizedBox(height: 16),
        Text(
          missing
              ? DariStrings.t('این محصول پیدا نشد', 'Product not found')
              : offline
              ? DariStrings.t('اتصال اینترنت در دسترس نیست', 'You are offline')
              : DariStrings.t(
                  'دریافت محصول ممکن نشد',
                  'Could not load this product',
                ),
          textAlign: TextAlign.center,
          style: V2.text(20, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 12),
        Text(
          DariStrings.t(
            'دوباره تلاش کنید یا به صفحه قبلی برگردید.',
            'Try again or return to the previous page.',
          ),
          textAlign: TextAlign.center,
          style: V2.text(14),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: Text(DariStrings.t('تلاش دوباره', 'Retry')),
        ),
      ],
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: DariStrings.t('در حال دریافت محصول', 'Loading product'),
    liveRegion: true,
    child: ExcludeSemantics(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const AspectRatio(aspectRatio: 1.34, child: V2Shimmer()),
          const SizedBox(height: 20),
          for (final width in [1.0, .6, .8, .7])
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: width,
                child: const V2Shimmer(height: 22),
              ),
            ),
          const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    ),
  );
}
