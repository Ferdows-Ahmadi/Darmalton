import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/money.dart';
import '../../presentation/v2/motion.dart' show V2Shimmer;
import '../../presentation/v2/offline_state.dart';

import '../../presentation/v2/product_detail_components.dart';
import '../../presentation/v2/product_system.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/tokens.dart';
import 'product_detail_repository.dart';

/// The backend filters on exact medicine and owner. Discard obsolete owner or
/// variant responses when switching accounts, packs, or returning from review.
final _packApprovalsProvider = FutureProvider.autoDispose
    .family<List<Prescription>, String>((ref, id) async {
      final owner = ref.watch(authProvider.select((auth) => auth.value?.id));
      if (owner == null) return [];
      final response = await ref
          .watch(apiClientProvider)
          .get<Map<String, dynamic>>(
            '/prescriptions/',
            query: {'medicine_id': id},
          );
      return (response.data?['results'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Prescription.fromJson)
          .where(
            (p) =>
                p.hasUsableApproval &&
                (p.expiresAt == null || p.expiresAt!.isAfter(DateTime.now())) &&
                p.authorizedMedicines.any((a) => a.medicineId == id),
          )
          .toList();
    });

class MedicineDetailScreen extends ConsumerWidget {
  const MedicineDetailScreen({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(productDetailProvider(id));
    final isOffline = ref.watch(offlineProvider);
    final retainedData = state.hasValue ? state.value : null;
    void retry() => ref.invalidate(productDetailProvider(id));
    void back() => context.canPop() ? context.pop() : context.go('/catalogue');
    return MainScaffold(
      destination: CustomerDestination.categories,
      fallbackPath: '/catalogue',
      hasUsableContent: state.hasValue,
      onOfflineRetry: retry,
      showBottomNavigation: false,
      child: Scaffold(
        backgroundColor: V2.surface,
        body: Stack(
          children: [
            Positioned.fill(
              child: state.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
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
            if (state.hasError || retainedData?.live != true || isOffline)
              PositionedDirectional(
                top: MediaQuery.paddingOf(context).top + 12,
                start: 24,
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
  final scrollController = ScrollController();
  late String selectedId;
  int quantity = 1;
  bool busy = false, added = false;
  Medicine get family => widget.data.family;
  Medicine? get selected =>
      family.variants.where((m) => m.id == selectedId).firstOrNull;
  @override
  void initState() {
    super.initState();
    selectedId = widget.initialId;
    Future.microtask(
      () =>
          ref.read(recentlyViewedProvider.notifier).remember(widget.initialId),
    );
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _DetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final item = selected;
    if (item != null &&
        item.availableQuantity > 0 &&
        quantity > item.availableQuantity) {
      quantity = item.availableQuantity;
      added = false;
    }
  }

  void choose(Medicine m) => setState(() {
    selectedId = m.id;
    quantity = 1;
    added = false;
  });
  Future<void> purchase(Prescription? approval, int requestedQuantity) async {
    final item = selected;
    if (item == null ||
        requestedQuantity > item.availableQuantity ||
        busy ||
        !widget.data.live ||
        ref.read(offlineProvider) ||
        (!item.inStock || !item.canOrder)) {
      return;
    }
    if (item.requiresPrescriptionForPurchase && approval == null) {
      await context.push(
        '/prescription?medicineId=${Uri.encodeComponent(item.id)}',
      );
      if (mounted) ref.invalidate(_packApprovalsProvider(item.id));
      return;
    }
    setState(() => busy = true);
    try {
      if (approval != null) {
        await ref
            .read(cartProvider.notifier)
            .add(
              item,
              quantity: requestedQuantity,
              prescriptionId: approval.id,
            );
        if (!mounted) return;
        ref.invalidate(_packApprovalsProvider(item.id));
        context.push('/cart');
        return;
      }
      await ref
          .read(cartProvider.notifier)
          .add(item, quantity: requestedQuantity);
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
    if (m == null) {
      return SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/catalogue'),
              ),
            ),
            Expanded(
              child: _DetailError(
                error: const ApiException('Unavailable', statusCode: 404),
                retry: widget.retry,
              ),
            ),
          ],
        ),
      );
    }
    final approvals = live && m.requiresPrescriptionForPurchase
        ? ref.watch(_packApprovalsProvider(m.id))
        : null;
    final approval = approvals?.value?.firstOrNull;
    final authorization = approval?.authorizedMedicines
        .where((a) => a.medicineId == m.id)
        .firstOrNull;
    final stocked = m.availableQuantity > 0;
    final canPurchase = live && m.inStock && m.canOrder && !busy;
    final canChooseQuantity =
        !m.requiresPrescriptionForPurchase || authorization != null;
    final quantityLimit = math.min(
      m.availableQuantity,
      authorization?.remainingQuantity ??
          authorization?.maxQuantity ??
          m.availableQuantity,
    );
    final requestedQuantity = math.min(quantity, math.max(1, quantityLimit));
    final isShowcase =
        m.reviewStandardCheckout && m.sku.startsWith('REVIEW-SHOWCASE-');
    final related =
        live &&
            (isShowcase ||
                m.dispensingStatus == 'non_prescription' &&
                    m.retail?.relatedSkus.isNotEmpty == true)
        ? ref.watch(productRelatedProvider(m))
        : null;
    final items =
        related?.value
            ?.where((r) => r.familyKey != family.familyKey)
            .take(8)
            .toList() ??
        <Medicine>[];
    final t = DariStrings.t;
    final lang = Localizations.localeOf(context).languageCode;
    final price = live && m.currentPrice != null
        ? formatV2Afn(m.currentPrice!, lang)
        : t('قیمت زنده در دسترس نیست', 'Live price unavailable');
    final total = calculateV2Subtotal(
      live ? m.currentPrice : null,
      requestedQuantity,
    );
    final verifiedOffer =
        live &&
        m.pricing?.isCurrentOffer == true &&
        m.pricing?.skuId == m.id &&
        m.pricing?.sellingPrice == m.currentPrice;
    final buttonText = approval != null && quantityLimit == 0
        ? t('مشاهده سبد', 'View cart')
        : !m.canOrder
        ? t('در حال بررسی', 'Under review')
        : live && !stocked
        ? t('ناموجود', 'Out of stock')
        : m.requiresPrescriptionForPurchase && approval == null
        ? t('ارسال نسخه برای بررسی', 'Upload prescription for review')
        : added
        ? t('دوباره به سبد اضافه شود', 'Add another to cart')
        : DariStrings.addToCart;
    void back() => context.canPop() ? context.pop() : context.go('/catalogue');
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final counter = V2QuantitySelector(
      quantity: requestedQuantity,
      maximum: quantityLimit,
      onChanged: canPurchase && quantityLimit > 0
          ? (n) => setState(() {
              quantity = n;
              added = false;
            })
          : null,
    );
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 57,
            child: Row(
              children: [
                V2DetailBackButton(onPressed: back),
                Expanded(
                  child: Text(
                    t('جزئیات محصول', 'Product details'),
                    textAlign: TextAlign.center,
                    style: V2.text(15, weight: FontWeight.w700, color: V2.ink),
                  ),
                ),
                V2DetailFavoriteButton(medicine: m),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                widget.retry();
                await ref.read(productDetailProvider(widget.initialId).future);
              },
              child: ListView(
                key: PageStorageKey('detail-${widget.initialId}'),
                controller: scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 8, bottom: 20),
                children: [
                  V2ProductGallery(
                    key: ValueKey('gallery-${widget.initialId}'),
                    medicine: m,
                    family: family,
                    onBack: back,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 9),
                    child: Column(
                      key: const Key('detail-purchase-panel'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (m.requiresPrescriptionForPurchase)
                                        const V2PrescriptionBadge()
                                      else if (m.dispensingStatus ==
                                          'non_prescription')
                                        _DetailBadge(
                                          t('بدون نسخه', 'Non-prescription'),
                                          const Color(0xffe6f6ec),
                                          V2.success,
                                        ),
                                      _DetailBadge(
                                        stocked
                                            ? t('موجود در انبار', 'In stock')
                                            : t('ناموجود', 'Out of stock'),
                                        V2.ice,
                                        V2.ink,
                                        key: const Key('detail-stock'),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    m.displayName,
                                    key: const Key('detail-name'),
                                    style: V2.text(
                                      18,
                                      weight: FontWeight.w700,
                                      color: V2.ink,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (m.displayGenericName.isNotEmpty &&
                                      m.displayGenericName != m.displayName)
                                    Text(
                                      m.displayGenericName,
                                      style: V2.text(12, color: V2.muted),
                                    ),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        price,
                                        key: const Key('detail-price'),
                                        style: V2.text(
                                          18,
                                          color: V2.action,
                                          weight: FontWeight.bold,
                                        ),
                                      ),
                                      if (verifiedOffer)
                                        Text(
                                          formatV2Afn(
                                            m.pricing!.regularPrice!,
                                            lang,
                                          ),
                                          style: V2
                                              .text(12, color: V2.muted)
                                              .copyWith(
                                                decoration:
                                                    TextDecoration.lineThrough,
                                              ),
                                        ),
                                      if (verifiedOffer)
                                        Text(
                                          formatV2Percent(
                                            m.pricing!.discountPercent,
                                            lang,
                                          ),
                                          style: V2.text(12, color: V2.action),
                                        ),
                                      if (m.retailPackSummary case final pack?)
                                        Text(
                                          pack,
                                          style: V2.text(11, color: V2.muted),
                                        ),
                                    ],
                                  ),
                                  if (m.displayManufacturer.isNotEmpty)
                                    Text(
                                      m.displayManufacturer,
                                      style: V2.text(12, color: V2.muted),
                                    ),
                                ],
                              ),
                            ),
                            if (canChooseQuantity && !largeText)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 8,
                                  top: 6,
                                ),
                                child: counter,
                              ),
                          ],
                        ),
                        if (m.needsDispensingReview &&
                            !m.reviewStandardCheckout)
                          Text(
                            t(
                              'وضعیت عرضه در دست بررسی فارمسست است.',
                              'Dispensing status under pharmacist review.',
                            ),
                            style: V2.text(12),
                          ),
                        if (authorization != null)
                          Text(
                            t(
                              'نسخه تأیید شده · سقف ${v2Count(authorization.maxQuantity)} بسته',
                              'Prescription approved · Up to ${authorization.maxQuantity} packs',
                            ),
                            style: V2.text(12, color: V2.success),
                          ),
                        const SizedBox(height: 16),
                        Text(
                          t('انتخاب غلظت و بسته‌بندی', 'Strength and pack'),
                          style: V2.text(
                            12,
                            weight: FontWeight.bold,
                            color: V2.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        V2VariantSelector(
                          family: family,
                          selected: m,
                          enabled: !busy,
                          stitchGrid: true,
                          onSelected: choose,
                        ),
                        const SizedBox(height: 10),
                        _DetailInfoStrip(medicine: m),
                        const SizedBox(height: 16),
                        V2ProductInformation(medicine: m),
                        const SizedBox(height: 12),
                        ListTile(
                          tileColor: V2.tint,
                          shape: const RoundedRectangleBorder(
                            borderRadius: V2.cardRadius,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          title: Text(
                            t('نسخه داکتر دارید؟', 'Have a prescription?'),
                            style: V2.text(12, weight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            t(
                              'ثبت تصویر نسخه از طریق فرم ارسال نسخه',
                              'Upload a prescription photo using the form',
                            ),
                            style: V2.text(10),
                          ),
                          trailing: FilledButton.icon(
                            onPressed: () => context.push(
                              '/prescription?medicineId=${Uri.encodeComponent(m.id)}',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: V2.ink,
                              shape: const StadiumBorder(),
                              minimumSize: const Size(0, 32),
                              textStyle: V2.text(11, weight: FontWeight.w600),
                            ),
                            icon: const Icon(
                              StitchSymbols.uploadFile,
                              size: 14,
                            ),
                            label: Text(t('ارسال نسخه', 'Upload')),
                          ),
                          onTap: () => context.push(
                            '/prescription?medicineId=${Uri.encodeComponent(m.id)}',
                          ),
                        ),
                        if (items.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isShowcase
                                      ? t(
                                          'وسایل مراقبتی فروشگاه',
                                          'Care supplies in the catalogue',
                                        )
                                      : t('محصولات مرتبط', 'Related products'),
                                  style: V2.text(
                                    14,
                                    weight: FontWeight.bold,
                                    color: V2.ink,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.push(
                                  isShowcase
                                      ? '/search?shopper_category=medical-devices'
                                      : '/categories',
                                ),
                                child: Text(t('مشاهده همه', 'View all')),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (items.isNotEmpty)
                    V2ProductRail(
                      items: items,
                      live: live,
                      stitchHome: StitchHomeCard.shelf,
                    ),
                ],
              ),
            ),
          ),
          Container(
            key: const Key('detail-action-dock'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: V2.line)),
            ),
            child: Row(
              children: [
                if (canChooseQuantity && largeText) counter,
                if (total != null && !largeText)
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t('جمع کل', 'Item subtotal'),
                          style: V2.text(10, color: V2.muted),
                        ),
                        Text(
                          formatV2Afn(total, lang),
                          key: const Key('detail-subtotal'),
                          style: V2.text(
                            14,
                            color: V2.ink,
                            weight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 4,
                  child: FilledButton(
                    key: const Key('detail-purchase'),
                    onPressed: canPurchase && approvals?.isLoading != true
                        ? approval != null && quantityLimit == 0
                              ? () => context.push('/cart')
                              : () => purchase(approval, requestedQuantity)
                        : null,
                    child: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(buttonText, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailBadge extends StatelessWidget {
  const _DetailBadge(this.label, this.fill, this.ink, {super.key});
  final String label;
  final Color fill, ink;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Text(
        label,
        style: V2.text(10, color: ink, weight: FontWeight.w700),
      ),
    ),
  );
}

class _DetailInfoStrip extends StatelessWidget {
  const _DetailInfoStrip({required this.medicine});
  final Medicine medicine;

  @override
  Widget build(BuildContext context) {
    final t = DariStrings.t;
    final items = [
      (
        StitchSymbols.localShipping,
        t('تحویل در ساحات تحت پوشش', 'Delivery in covered areas'),
      ),
      (
        StitchSymbols.verifiedUser,
        !medicine.canOrder
            ? t('وضعیت عرضه در بررسی', 'Dispensing status under review')
            : t('مشخصات بسته', 'Pack information'),
      ),
    ];
    return Row(
      children: [
        for (final (i, (icon, label)) in items.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: V2.line),
              ),
              child: Row(
                children: [
                  Icon(icon, color: V2.action, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: V2.text(
                        11,
                        color: V2.ink,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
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
              : StitchSymbols.error,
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
          icon: const Icon(StitchSymbols.refresh),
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
