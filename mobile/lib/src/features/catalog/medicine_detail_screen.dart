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
        backgroundColor: Colors.white,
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
  Future<void> purchase(Prescription? approval) async {
    final item = selected;
    if (item == null ||
        quantity > item.availableQuantity ||
        busy ||
        !widget.data.live ||
        ref.read(offlineProvider) ||
        (!item.inStock || !item.canOrder)) {
      return;
    }
    if (item.prescriptionRequired && approval == null) {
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
            .addApprovedMedicines(approval.id, medicineId: item.id);
        if (!mounted) return;
        ref.invalidate(_packApprovalsProvider(item.id));
        context.push('/cart');
        return;
      }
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
    final approvals = live && m.prescriptionRequired
        ? ref.watch(_packApprovalsProvider(m.id))
        : null;
    final approval = approvals?.value?.firstOrNull;
    final authorization = approval?.authorizedMedicines
        .where((a) => a.medicineId == m.id)
        .firstOrNull;
    final stocked = m.availableQuantity > 0;
    final canPurchase = live && m.inStock && m.canOrder && !busy;
    final related =
        live &&
            m.dispensingStatus == 'non_prescription' &&
            m.retail?.relatedSkus.isNotEmpty == true
        ? ref.watch(productRelatedProvider(m))
        : null;
    final items =
        related?.value
            ?.where((r) => r.familyKey != family.familyKey)
            .take(8)
            .toList() ??
        <Medicine>[];
    final buy = FilledButton.icon(
      key: const Key('detail-purchase'),
      style: FilledButton.styleFrom(
        minimumSize: const Size(double.infinity, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: const StadiumBorder(),
        textStyle: V2.text(14, weight: FontWeight.w700),
      ),
      onPressed: canPurchase && approvals?.isLoading != true
          ? () => purchase(approval)
          : null,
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
                m.prescriptionRequired && approval == null
                    ? Icons.upload_file_outlined
                    : added
                    ? Icons.check
                    : Icons.add_shopping_cart_outlined,
                key: ValueKey(added),
                size: 20,
              ),
      ),
      label: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            approval != null
                ? DariStrings.t(
                    'بررسی بستهٔ تأییدشده در سبد',
                    'Review approved pack in cart',
                  )
                : m.prescriptionRequired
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
          if (!m.prescriptionRequired && canPurchase && m.currentPrice != null)
            Text(
              "${formatV2Afn(m.currentPrice!, DariStrings.isEnglish ? 'en' : 'fa')} · ${DariStrings.t('هر بسته', 'per pack')}",
              style: V2.text(11, color: Colors.white, weight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
    final counter = V2QuantitySelector(
      quantity: quantity,
      maximum: m.availableQuantity,
      onChanged: canPurchase
          ? (n) => setState(() {
              quantity = n;
              added = false;
            })
          : null,
    );
    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRect(
                    key: const Key('detail-scroll-clip'),
                    clipper: _DetailScrollClip(
                      scrollController,
                      MediaQuery.paddingOf(context).top,
                    ),
                    child: RefreshIndicator(
                      onRefresh: () async {
                        widget.retry();
                        await ref.read(
                          productDetailProvider(widget.initialId).future,
                        );
                      },
                      child: ListView(
                        key: PageStorageKey('detail-${widget.initialId}'),
                        controller: scrollController,
                        padding: EdgeInsets.zero,
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          V2ProductGallery(
                            key: ValueKey('gallery-${widget.initialId}'),
                            medicine: m,
                            family: family,
                            onBack: () => context.canPop()
                                ? context.pop()
                                : context.go('/catalogue'),
                          ),
                          Transform.translate(
                            offset: const Offset(0, -3),
                            child: Container(
                              key: const Key('detail-purchase-panel'),
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                17,
                                13,
                                17,
                                7,
                              ),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    m.displayName,
                                    key: const Key('detail-name'),
                                    style: V2.text(
                                      24,
                                      weight: FontWeight.w800,
                                      color: V2.ink,
                                      height: 1.18,
                                    ),
                                  ),
                                  if (m.displayGenericName.isNotEmpty &&
                                      m.displayGenericName != m.displayName)
                                    Text(
                                      m.displayGenericName,
                                      style: V2.text(13, color: V2.body),
                                    ),

                                  const SizedBox(height: 12),
                                  if (m.needsDispensingReview)
                                    Text(
                                      DariStrings.t(
                                        'وضعیت عرضه در دست بررسی فارمسست است.',
                                        'Dispensing status under pharmacist review.',
                                      ),
                                      style: V2.text(12),
                                    ),
                                  V2VariantSelector(
                                    family: family,
                                    selected: m,
                                    enabled: !busy,
                                    onSelected: choose,
                                  ),
                                  const SizedBox(height: 9),
                                  PackSpecifications(medicine: m),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (live &&
                                                m.pricing?.isCurrentOffer ==
                                                    true) ...[
                                              Wrap(
                                                spacing: 6,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    formatV2Afn(
                                                      m.pricing!.regularPrice!,
                                                      DariStrings.isEnglish
                                                          ? 'en'
                                                          : 'fa',
                                                    ),
                                                    style: V2
                                                        .text(
                                                          12,
                                                          color: V2.muted,
                                                        )
                                                        .copyWith(
                                                          decoration:
                                                              TextDecoration
                                                                  .lineThrough,
                                                        ),
                                                  ),
                                                  Text(
                                                    formatV2Percent(
                                                      m
                                                          .pricing!
                                                          .discountPercent,
                                                      Localizations.localeOf(
                                                        context,
                                                      ).languageCode,
                                                    ),
                                                    style: V2.text(
                                                      12,
                                                      color: const Color(
                                                        0xFFBE3543,
                                                      ),
                                                      weight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                            ],
                                            Text(
                                              live && m.currentPrice != null
                                                  ? formatV2Afn(
                                                      m.currentPrice!,
                                                      DariStrings.isEnglish
                                                          ? 'en'
                                                          : 'fa',
                                                    )
                                                  : DariStrings.t(
                                                      'قیمت زنده در دسترس نیست',
                                                      'Live price unavailable',
                                                    ),
                                              key: const Key('detail-price'),
                                              style: V2.text(
                                                21,
                                                height: 1.25,
                                                weight: FontWeight.w700,
                                                color: V2.ink,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: stocked
                                              ? const Color(0xFFE5F5EB)
                                              : V2.surface,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.circle,
                                              size: 7,
                                              color: stocked
                                                  ? V2.success
                                                  : V2.muted,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              stocked
                                                  ? DariStrings.t(
                                                      'موجود',
                                                      'In stock',
                                                    )
                                                  : DariStrings.t(
                                                      'ناموجود',
                                                      'Out of stock',
                                                    ),
                                              key: const Key('detail-stock'),
                                              style: V2.text(
                                                12,
                                                color: stocked
                                                    ? V2.success
                                                    : V2.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (m.prescriptionRequired) ...[
                                    const SizedBox(height: 10),
                                    if (authorization == null)
                                      const Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: V2PrescriptionBadge(),
                                      )
                                    else
                                      Text(
                                        DariStrings.t(
                                          'نسخه تأیید شده · سقف ${v2Count(authorization.maxQuantity)} بسته',
                                          'Prescription approved · Up to ${authorization.maxQuantity} packs',
                                        ),
                                        style: V2.text(
                                          13,
                                          color: V2.ink,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                  const SizedBox(height: 12),
                                ],
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset.zero,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: V2ProductInformation(medicine: m),
                                  ),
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
                                    V2MedicineGrid(items: items, live: live),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                AnimatedBuilder(
                  animation: scrollController,
                  builder: (context, _) {
                    if (!scrollController.hasClients ||
                        scrollController.offset < 82) {
                      return const SizedBox.shrink();
                    }
                    return PositionedDirectional(
                      start: 12,
                      end: 12,
                      top: MediaQuery.paddingOf(context).top + 8,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          V2DetailBackButton(
                            onPressed: () => context.canPop()
                                ? context.pop()
                                : context.go('/catalogue'),
                          ),
                          V2DetailFavoriteButton(medicine: m),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          DecoratedBox(
            key: const Key('detail-action-dock'),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: V2.line)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: LayoutBuilder(
                builder: (context, box) {
                  if (m.prescriptionRequired) return buy;
                  if (box.maxWidth < 255 ||
                      MediaQuery.textScalerOf(context).scale(14) > 21) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [counter, const SizedBox(height: 4), buy],
                    );
                  }
                  return Row(
                    children: [
                      counter,
                      const SizedBox(width: 8),
                      Expanded(child: buy),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailScrollClip extends CustomClipper<Rect> {
  _DetailScrollClip(this.scroll, this.statusInset) : super(reclip: scroll);

  final ScrollController scroll;
  final double statusInset;

  @override
  Rect getClip(Size size) {
    // Keep the gallery edge-to-edge at rest, then protect the system icons.
    final top = scroll.hasClients ? scroll.offset.clamp(0.0, statusInset) : 0.0;
    return Rect.fromLTRB(0, top, size.width, size.height);
  }

  @override
  bool shouldReclip(_DetailScrollClip old) =>
      old.scroll != scroll || old.statusInset != statusInset;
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
