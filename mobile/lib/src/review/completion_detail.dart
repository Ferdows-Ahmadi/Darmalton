import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/strings.dart';
import '../core/widgets.dart' show MedicineImage;
import '../features/catalog/product_detail_repository.dart';
import '../presentation/v2/money.dart';
import '../presentation/v2/motion.dart';
import '../presentation/v2/product_detail_components.dart'
    show V2VariantSelector, hasDetailMetadata;
import '../presentation/v2/product_system.dart' show V2PrescriptionBadge;
import '../presentation/v2/tokens.dart';

/// An immediate calculation from a verified unit amount, never a server quote.
/// Decimal strings remain exact even when values exceed JavaScript precision.
String? completionItemSubtotal(String? unitPrice, int quantity) {
  final cents = PriceQuote.moneyMinor(unitPrice);
  if (cents == null || quantity < 1) return null;
  final total = cents * BigInt.from(quantity);
  return '${total ~/ BigInt.from(100)}.'
      '${(total % BigInt.from(100)).toString().padLeft(2, '0')}';
}

/// Review-only Product Detail. The normal application route is untouched.
/// The caller owns the existing Cart/Rx navigation and authorization boundary.
class CompletionDetail extends StatefulWidget {
  const CompletionDetail({
    required this.data,
    required this.initialId,
    required this.onBack,
    required this.onRetry,
    this.onPurchase,
    this.favoriteAction,
    this.relatedContent,
    super.key,
  });

  final ProductDetailData data;
  final String initialId;
  final VoidCallback onBack, onRetry;
  final Future<void> Function(Medicine medicine, int quantity)? onPurchase;
  final Widget Function(Medicine)? favoriteAction;
  final Widget? relatedContent;

  @override
  State<CompletionDetail> createState() => _CompletionDetailState();
}

class _CompletionDetailState extends State<CompletionDetail> {
  late String selectedId = widget.initialId;
  int quantity = 1;
  bool busy = false, priceChanged = false;

  Medicine? get selected => widget.data.family.variants
      .where((medicine) => medicine.id == selectedId)
      .firstOrNull;

  @override
  void didUpdateWidget(covariant CompletionDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialId != widget.initialId) {
      selectedId = widget.initialId;
      quantity = 1;
      priceChanged = false;
      return;
    }
    final previous = oldWidget.data.family.variants
        .where((medicine) => medicine.id == selectedId)
        .firstOrNull;
    final current = selected;
    if (previous != null && current != null) {
      if (previous.currentPrice != current.currentPrice) priceChanged = true;
      if (current.availableQuantity > 0 &&
          quantity > current.availableQuantity) {
        quantity = current.availableQuantity;
        priceChanged = true;
      }
    }
  }

  void choose(Medicine medicine) => setState(() {
    selectedId = medicine.id;
    quantity = 1;
    priceChanged = false;
  });

  Future<void> purchase(Medicine medicine) async {
    if (busy || !widget.data.live || !medicine.inStock || priceChanged) return;
    setState(() => busy = true);
    try {
      await widget.onPurchase?.call(medicine, quantity);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final medicine = selected;
    final live = widget.data.live;
    final buyEnabled =
        medicine != null &&
        live &&
        medicine.inStock &&
        !priceChanged &&
        !busy &&
        widget.onPurchase != null;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(medicine),
            Expanded(
              child: medicine == null
                  ? Center(
                      child: Text(
                        DariStrings.t(
                          'این گونهٔ محصول در دسترس نیست.',
                          'This exact product is unavailable.',
                        ),
                        style: V2.text(15),
                      ),
                    )
                  : ListView(
                      key: const PageStorageKey('completion-detail-content'),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: [
                        _CompletionGallery(
                          key: ValueKey('completion-gallery-${medicine.id}'),
                          medicine: medicine,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          medicine.displayName,
                          key: const Key('completion-detail-name'),
                          style: V2.text(
                            22,
                            weight: FontWeight.w700,
                            color: V2.ink,
                            height: 1.35,
                          ),
                        ),
                        if (hasDetailMetadata(medicine.manufacturer)) ...[
                          const SizedBox(height: 3),
                          Text(
                            medicine.manufacturer,
                            style: V2.text(13, color: V2.muted),
                          ),
                        ],
                        if (medicine.genericName.isNotEmpty &&
                            medicine.genericName != medicine.displayName) ...[
                          const SizedBox(height: 3),
                          Text(
                            medicine.genericName,
                            style: V2.text(13, color: V2.body),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _availability(medicine, live),
                            if (medicine.prescriptionRequired)
                              const V2PrescriptionBadge(),
                          ],
                        ),
                        const SizedBox(height: 14),
                        V2VariantSelector(
                          family: widget.data.family,
                          selected: medicine,
                          enabled: !busy,
                          onSelected: choose,
                        ),
                        const SizedBox(height: 14),
                        _purchaseSummary(medicine, live),
                        if (medicine.displayDescription.trim().isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Text(
                            DariStrings.t(
                              'دربارهٔ محصول',
                              'About this product',
                            ),
                            style: V2.text(
                              16,
                              weight: FontWeight.w700,
                              color: V2.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(medicine.displayDescription, style: V2.text(14)),
                        ],
                        if (medicine.storageInstructions.trim().isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            DariStrings.t('نگهداری', 'Storage'),
                            style: V2.text(
                              16,
                              weight: FontWeight.w700,
                              color: V2.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            medicine.storageInstructions,
                            style: V2.text(14),
                          ),
                        ],
                        if (widget.relatedContent != null) ...[
                          const SizedBox(height: 20),
                          widget.relatedContent!,
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: medicine == null
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: V2.line)),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: FilledButton.icon(
                  key: const Key('completion-detail-purchase'),
                  style: FilledButton.styleFrom(
                    backgroundColor: V2.action,
                    minimumSize: const Size(double.infinity, 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: buyEnabled ? () => purchase(medicine) : null,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          medicine.prescriptionRequired
                              ? Icons.description_outlined
                              : Icons.add_shopping_cart_outlined,
                        ),
                  label: Text(
                    medicine.prescriptionRequired
                        ? DariStrings.t(
                            'ارسال نسخه برای بررسی',
                            'Upload prescription for review',
                          )
                        : DariStrings.t('افزودن به سبد', 'Add to cart'),
                    textAlign: TextAlign.center,
                    style: V2.text(
                      14,
                      color: Colors.white,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _header(Medicine? medicine) => SizedBox(
    width: double.infinity,
    height: 62,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Image.asset(
          'assets/branding/darmalton-wordmark.png',
          width: 118,
          height: 40,
          fit: BoxFit.contain,
        ),
        PositionedDirectional(
          start: 10,
          top: 7,
          child: IconButton(
            key: const Key('completion-detail-back'),
            tooltip: DariStrings.t('بازگشت', 'Back'),
            onPressed: widget.onBack,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.arrow_back_rounded, color: V2.ink),
          ),
        ),
        if (medicine != null && widget.favoriteAction != null)
          PositionedDirectional(
            end: 10,
            top: 7,
            child: widget.favoriteAction!(medicine),
          ),
      ],
    ),
  );

  Widget _availability(Medicine medicine, bool live) {
    final stocked = live && medicine.availableQuantity > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: stocked ? const Color(0xFFE5F5EB) : V2.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            stocked ? Icons.check_circle_outline : Icons.info_outline,
            size: 14,
            color: stocked ? V2.success : V2.muted,
          ),
          const SizedBox(width: 4),
          Text(
            !live
                ? DariStrings.t('موجودی تأیید نشده', 'Availability unverified')
                : stocked
                ? DariStrings.t('موجود', 'In stock')
                : DariStrings.t('ناموجود', 'Out of stock'),
            style: V2.text(
              12,
              color: stocked ? V2.success : V2.muted,
              weight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _purchaseSummary(Medicine medicine, bool live) {
    final unit = live ? medicine.currentPrice : null;
    final total = completionItemSubtotal(unit, quantity);
    final language = DariStrings.isEnglish ? 'en' : 'fa';
    final offer = live && medicine.pricing?.isCurrentOffer == true;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F9F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: V2.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DariStrings.t('قیمت هر بسته', 'Unit price'),
                      style: V2.text(12, color: V2.muted),
                    ),
                    if (offer)
                      Wrap(
                        spacing: 6,
                        children: [
                          Text(
                            formatV2Afn(
                              medicine.pricing!.regularPrice!,
                              language,
                            ),
                            style: V2
                                .text(12, color: V2.muted)
                                .copyWith(
                                  decoration: TextDecoration.lineThrough,
                                  decorationThickness: 1.5,
                                ),
                          ),
                          Text(
                            '${_count(medicine.pricing!.discountPercent)}${DariStrings.isEnglish ? '%' : '٪'}',
                            style: V2.text(
                              12,
                              color: V2.danger,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    Text(
                      unit == null
                          ? DariStrings.t(
                              'قیمت نیاز به تازه‌سازی دارد',
                              'Refresh required for price',
                            )
                          : formatV2Afn(unit, language),
                      key: const Key('completion-unit-price'),
                      style: V2.text(
                        20,
                        weight: FontWeight.w700,
                        color: V2.ink,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _quantity(medicine, live),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: V2.line),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 3,
            children: [
              Text(
                DariStrings.t('جمع این محصول', 'Item subtotal'),
                style: V2.text(14, weight: FontWeight.w500, color: V2.ink),
              ),
              Text(
                total == null ? '—' : formatV2Afn(total, language),
                key: const Key('completion-item-subtotal'),
                style: V2.text(
                  21,
                  weight: FontWeight.w700,
                  color: V2.ink,
                  height: 1.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            DariStrings.t(
              'قیمت و موجودی در سبد دوباره بررسی می‌شود.',
              'Price and availability are rechecked in Cart.',
            ),
            style: V2.text(11, color: V2.muted),
          ),
          if (unit == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: widget.onRetry,
                icon: const Icon(Icons.refresh, size: 17),
                label: Text(DariStrings.t('تازه‌سازی', 'Refresh')),
              ),
            ),
          if (priceChanged)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text(
                  DariStrings.t(
                    'قیمت یا موجودی تغییر کرده است. بررسی کنید.',
                    'Price or availability changed. Please review.',
                  ),
                  style: V2.text(12, color: const Color(0xFF87551F)),
                ),
                TextButton(
                  onPressed: () => setState(() => priceChanged = false),
                  child: Text(DariStrings.t('بررسی شد', 'Reviewed')),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _quantity(Medicine medicine, bool live) {
    final enabled = live && medicine.inStock && !busy;
    return Column(
      children: [
        Text(
          DariStrings.t('تعداد بسته', 'Quantity'),
          style: V2.text(12, color: V2.muted),
        ),
        const SizedBox(height: 3),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFE4F1F2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('completion-quantity-minus'),
                  tooltip: DariStrings.t('کاهش تعداد', 'Decrease quantity'),
                  onPressed: enabled && quantity > 1
                      ? () => setState(() => quantity--)
                      : null,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.remove, size: 20),
                  color: V2.action,
                ),
                AnimatedSwitcher(
                  duration: V2Motion.of(context, V2Motion.quick),
                  child: Text(
                    _count(quantity),
                    key: ValueKey(quantity),
                    style: V2.text(16, color: V2.ink, weight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  key: const Key('completion-quantity-plus'),
                  tooltip: DariStrings.t('افزایش تعداد', 'Increase quantity'),
                  onPressed: enabled && quantity < medicine.availableQuantity
                      ? () => setState(() => quantity++)
                      : null,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.add, size: 20),
                  color: V2.action,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _count(int value) => DariStrings.isEnglish
    ? '$value'
    : '$value'.replaceAllMapped(
        RegExp('[0-9]'),
        (match) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(match[0]!)],
      );

class _CompletionGallery extends StatefulWidget {
  const _CompletionGallery({required this.medicine, super.key});
  final Medicine medicine;

  @override
  State<_CompletionGallery> createState() => _CompletionGalleryState();
}

class _CompletionGalleryState extends State<_CompletionGallery> {
  int page = 0;
  final pages = PageController();
  List<String> get images => {
    if (widget.medicine.imageUrl.isNotEmpty) widget.medicine.imageUrl,
    ...widget.medicine.imageUrls.where((image) => image.isNotEmpty),
  }.toList();

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void zoom(String url, int index) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.white,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _ExactPicture(
                      medicine: widget.medicine,
                      url: url,
                      index: index,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 8,
                child: IconButton(
                  tooltip: DariStrings.t('بستن', 'Close'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final urls = images;
    return Column(
      children: [
        Container(
          height: 208,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F9F8),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: V2.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: urls.isEmpty
              ? MedicineImage(
                  medicine: widget.medicine,
                  compactFallback: true,
                  backgroundColor: const Color(0xFFF7F9F8),
                )
              : Stack(
                  children: [
                    PageView.builder(
                      key: const Key('completion-detail-gallery'),
                      controller: pages,
                      itemCount: urls.length,
                      onPageChanged: (value) => setState(() => page = value),
                      itemBuilder: (_, index) => InkWell(
                        onTap: () => zoom(urls[index], index),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: _ExactPicture(
                            medicine: widget.medicine,
                            url: urls[index],
                            index: index,
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      end: 8,
                      bottom: 8,
                      child: IconButton.filledTonal(
                        tooltip: DariStrings.t(
                          'بزرگ‌نمایی تصویر',
                          'Zoom image',
                        ),
                        onPressed: () => zoom(urls[page], page),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: .92),
                          foregroundColor: V2.action,
                        ),
                        icon: const Icon(Icons.zoom_in, size: 20),
                      ),
                    ),
                  ],
                ),
        ),
        if (urls.length > 1) ...[
          const SizedBox(height: 7),
          Text(
            '${_count(page + 1)} / ${_count(urls.length)}',
            key: const Key('completion-gallery-position'),
            style: V2.text(11, color: V2.muted),
          ),
        ],
      ],
    );
  }
}

class _ExactPicture extends StatefulWidget {
  const _ExactPicture({
    required this.medicine,
    required this.url,
    required this.index,
  });
  final Medicine medicine;
  final String url;
  final int index;

  @override
  State<_ExactPicture> createState() => _ExactPictureState();
}

class _ExactPictureState extends State<_ExactPicture> {
  int attempt = 0;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        '${widget.medicine.displayName}, '
        '${DariStrings.t('تصویر', 'image')} ${_count(widget.index + 1)}',
    child: CachedNetworkImage(
      key: ValueKey('${widget.url}-$attempt'),
      imageUrl: widget.url,
      memCacheWidth: 1200,
      fit: BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      fadeInDuration: V2Motion.of(context, V2Motion.quick),
      placeholder: (_, _) => const Center(
        child: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      errorWidget: (_, _, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.image_not_supported_outlined,
              color: V2.muted,
              size: 30,
            ),
            TextButton.icon(
              onPressed: () => setState(() => attempt++),
              icon: const Icon(Icons.refresh, size: 16),
              label: Text(DariStrings.t('تلاش دوباره', 'Retry image')),
            ),
          ],
        ),
      ),
    ),
  );
}
