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
    final cached = state.isLoading && !state.hasValue
        ? ref.watch(cachedDetailProvider(id)).value
        : null;
    void retry() => ref.invalidate(productDetailProvider(id));
    void back() => context.canPop() ? context.pop() : context.go('/catalogue');
    Widget body(ProductDetailData data) => _DetailBody(
      key: ValueKey(id),
      data: data,
      initialId: id,
      retry: retry,
      checking: state.isLoading && !data.live,
    );
    return MainScaffold(
      destination: CustomerDestination.categories,
      fallbackPath: '/catalogue',
      hasUsableContent: state.hasValue || cached != null,
      onOfflineRetry: retry,
      showBottomNavigation: false,
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        body: Stack(
          children: [
            Positioned.fill(
              child: state.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () =>
                    cached == null ? const _DetailSkeleton() : body(cached),
                error: (error, _) => _DetailError(error: error, retry: retry),
                data: body,
              ),
            ),
            if (state.hasError || (!state.hasValue && cached == null))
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
    required this.checking,
    super.key,
  });
  final ProductDetailData data;
  final bool checking;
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

  void choose(Medicine m) {
    setState(() {
      selectedId = m.id;
      quantity = 1;
      added = false;
    });
    ref.read(recentlyViewedProvider.notifier).remember(m.id);
  }

  Future<void> purchase(
    Prescription? approval,
    int requestedQuantity, {
    bool draft = false,
  }) async {
    final item = selected;
    if (item == null || busy) return;
    if (draft) {
      if (!ref.read(offlineProvider) ||
          !item.canDraftOffline ||
          requestedQuantity != 1 ||
          approval != null) {
        return;
      }
    } else if (requestedQuantity > item.availableQuantity ||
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
            draft || ref.read(offlineProvider)
                ? DariStrings.t(
                    'در سبد ذخیره شد. برای تأیید وصل شوید.',
                    'Saved to cart. Reconnect to verify.',
                  )
                : DariStrings.t(
                    'محصول به سبد اضافه شد.',
                    'Product added to cart.',
                  ),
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
    final offline = ref.watch(offlineProvider);
    final live = widget.data.live && !offline;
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
    final atPharmacy = live && m.pharmacyInStock && !stocked;
    final canPurchase = live && m.inStock && m.canOrder && !busy;
    final draft = offline && m.canDraftOffline;
    final canChooseQuantity =
        canPurchase &&
        (!m.requiresPrescriptionForPurchase || authorization != null);
    final quantityLimit = math.min(
      m.availableQuantity,
      authorization?.remainingQuantity ??
          authorization?.maxQuantity ??
          m.availableQuantity,
    );
    final requestedQuantity = math.min(quantity, math.max(1, quantityLimit));
    final isShowcase = m.isReviewShowcase;
    final related = live ? ref.watch(productRelatedProvider(m)) : null;
    final items =
        related?.value
            ?.where((r) => r.familyKey != family.familyKey)
            .take(8)
            .toList() ??
        <Medicine>[];
    final t = DariStrings.t;
    final lang = Localizations.localeOf(context).languageCode;
    final historical =
        m.lastKnownPrice ?? (widget.data.live ? m.currentPrice : null);
    final price = live && m.currentPrice != null
        ? formatV2Afn(m.currentPrice!, lang)
        : !live && historical != null
        ? '${t('آخرین قیمت', 'Last price')} · ${formatV2Afn(historical, lang)}'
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
    final submitRx =
        live &&
        m.requiresPrescriptionForPurchase &&
        approval == null &&
        !m.needsDispensingReview;
    final buttonText = submitRx
        ? t('ارسال نسخه برای بررسی', 'Upload prescription for review')
        : draft
        ? t('ذخیره در سبد', 'Save to cart')
        : !live
        ? widget.checking
              ? t('بررسی قیمت و موجودی…', 'Checking prices and availability…')
              : t('تلاش دوباره', 'Try again')
        : approval != null && quantityLimit == 0
        ? t('مشاهده سبد', 'View cart')
        : !m.canOrder
        ? t('در حال بررسی', 'Under review')
        : atPharmacy
        ? t('سفارش آنلاین فعال نیست', 'Online ordering unavailable')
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
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  V2DetailBackButton(onPressed: back),
                  const Spacer(),
                  V2DetailFavoriteButton(medicine: m),
                ],
              ),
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
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 9),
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
                                    spacing: 6,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      _DetailBadge(
                                        !live
                                            ? widget.checking
                                                  ? t(
                                                      'بررسی قیمت و موجودی…',
                                                      'Checking prices and availability…',
                                                    )
                                                  : t(
                                                      'برای بررسی موجودی وصل شوید',
                                                      'Connect for availability',
                                                    )
                                            : atPharmacy
                                            ? DariStrings.pharmacyStock
                                            : stocked
                                            ? t('موجود در انبار', 'In stock')
                                            : t('ناموجود', 'Out of stock'),
                                        V2.of(context).panel,
                                        V2.of(context).ink,
                                        key: const Key('detail-stock'),
                                        compact: atPharmacy,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    m.displayName,
                                    key: const Key('detail-name'),
                                    textDirection: V2.readingDirection(context),
                                    style: V2.text(
                                      18,
                                      weight: FontWeight.w700,
                                      color: V2.of(context).ink,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (homeVariantMetadata(m, lang).isNotEmpty)
                                    Text(
                                      homeVariantMetadata(m, lang),
                                      textDirection: V2.readingDirection(
                                        context,
                                      ),
                                      style: V2.of(context).text(13),
                                    ),
                                  if (m.displayGenericName.isNotEmpty &&
                                      m.displayGenericName != m.displayName)
                                    Text(
                                      m.displayGenericName,
                                      textDirection: V2.readingDirection(
                                        context,
                                      ),
                                      style: V2
                                          .of(context)
                                          .text(
                                            12,
                                            color: V2.of(context).muted,
                                          ),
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
                                        textDirection: V2.readingDirection(
                                          context,
                                        ),
                                        style: V2.text(
                                          live ? 18 : 14,
                                          color: live
                                              ? V2.of(context).action
                                              : V2.of(context).muted,
                                          weight: FontWeight.bold,
                                        ),
                                      ),
                                      if (verifiedOffer)
                                        Text(
                                          formatV2Afn(
                                            m.pricing!.regularPrice!,
                                            lang,
                                          ),
                                          textDirection: V2.readingDirection(
                                            context,
                                          ),
                                          style: V2
                                              .text(
                                                12,
                                                color: V2.of(context).muted,
                                              )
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
                                          textDirection: V2.readingDirection(
                                            context,
                                          ),
                                          style: V2.text(
                                            12,
                                            color: V2.of(context).action,
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (m.displayManufacturer.isNotEmpty)
                                    Text(
                                      m.displayManufacturer,
                                      textDirection: V2.readingDirection(
                                        context,
                                      ),
                                      style: V2.text(
                                        12,
                                        color: V2.of(context).muted,
                                      ),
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
                        if (m.needsDispensingReview)
                          Text(
                            t(
                              'وضعیت عرضه در دست بررسی فارمسست است.',
                              'Dispensing status under pharmacist review.',
                            ),
                            textDirection: V2.readingDirection(context),
                            style: V2.of(context).text(12),
                          ),
                        if (authorization != null)
                          Text(
                            t(
                              'نسخه تأیید شده · سقف ${v2Count(authorization.maxQuantity)} بسته',
                              'Prescription approved · Up to ${authorization.maxQuantity} packs',
                              pashto:
                                  'نسخه تایید شوه · تر ${v2Count(authorization.maxQuantity)} بستو پورې',
                            ),
                            textDirection: V2.readingDirection(context),
                            style: V2.text(12, color: V2.of(context).success),
                          ),
                        if (authorization == null &&
                            m.requiresPrescriptionForPurchase) ...[
                          const SizedBox(height: 8),
                          const V2PrescriptionBadge(),
                        ],
                        if (family.variants.length > 1) ...[
                          const SizedBox(height: 16),
                          Text(
                            t('انتخاب غلظت و بسته‌بندی', 'Strength and pack'),
                            textDirection: V2.readingDirection(context),
                            style: V2
                                .of(context)
                                .text(13, weight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          V2VariantSelector(
                            family: family,
                            selected: m,
                            enabled: !busy,
                            live: live,
                            stitchGrid: true,
                            onSelected: choose,
                          ),
                        ],
                        const SizedBox(height: 16),
                        V2ProductInformation(medicine: m),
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
                                      : t(
                                          'محصولات دیگر این دسته',
                                          'Explore this category',
                                          pashto: 'د دې برخې نور محصولات',
                                        ),
                                  textDirection: V2.readingDirection(context),
                                  style: V2.text(
                                    14,
                                    weight: FontWeight.bold,
                                    color: V2.of(context).ink,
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
            decoration: BoxDecoration(
              color: V2.of(context).panel,
              border: Border(top: BorderSide(color: V2.of(context).line)),
            ),
            child: Row(
              children: [
                if (canChooseQuantity && largeText) counter,
                if (total != null && requestedQuantity > 1 && !largeText)
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t('جمع کل', 'Item subtotal'),
                          textDirection: V2.readingDirection(context),
                          style: V2.text(10, color: V2.of(context).muted),
                        ),
                        Text(
                          formatV2Afn(total, lang),
                          key: const Key('detail-subtotal'),
                          textDirection: V2.readingDirection(context),
                          style: V2.text(
                            14,
                            color: V2.of(context).ink,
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
                    key: Key(
                      live
                          ? 'detail-purchase'
                          : draft
                          ? 'detail-draft'
                          : 'detail-reconnect',
                    ),
                    onPressed: !live
                        ? busy || widget.checking
                              ? null
                              : draft
                              ? () => purchase(null, 1, draft: true)
                              : widget.retry
                        : submitRx && approvals?.isLoading != true && !busy
                        ? () async {
                            await context.push(
                              '/prescription?medicineId=${Uri.encodeComponent(m.id)}',
                            );
                            if (mounted) {
                              ref.invalidate(_packApprovalsProvider(m.id));
                            }
                          }
                        : canPurchase && approvals?.isLoading != true
                        ? approval != null && quantityLimit == 0
                              ? () => context.push('/cart')
                              : () => purchase(approval, requestedQuantity)
                        : null,
                    child: busy
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              color: Theme.of(context).colorScheme.onPrimary,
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
  const _DetailBadge(
    this.label,
    this.fill,
    this.ink, {
    this.compact = false,
    super.key,
  });
  final String label;
  final bool compact;
  final Color fill, ink;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 1)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Text(
        label,
        style: V2.text(compact ? 9.5 : 10, color: ink, weight: FontWeight.w700),
      ),
    ),
  );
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
          color: missing
              ? V2.of(context).action
              : V2
                    .of(context)
                    .adapt(const Color(0xffa95050), V2.of(context).danger),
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
          style: V2.text(
            20,
            weight: FontWeight.w700,
            color: V2.of(context).ink,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          DariStrings.t(
            'دوباره تلاش کنید یا به صفحه قبلی برگردید.',
            'Try again or return to the previous page.',
          ),
          textAlign: TextAlign.center,
          style: V2.of(context).text(14),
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
