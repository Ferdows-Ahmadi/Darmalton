import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MedicineImage;
import 'product_system.dart';
import 'tokens.dart';
import 'money.dart';
import 'medicine_metadata.dart';

/// Identifies Home and catalog placements of the shared exact-pack card.
enum ProductCardPresentation { catalogue, homeDiscovery, categoryRow }

/// The alternate accent is an explicit component-review choice only.
enum ProductCardActionAccent { cobalt, brandTeal }

/// Grouped API rows identify their representative SKU by id. Retained, older
/// groups may use a synthetic parent id; display an actual member in that case.
Medicine homeCatalogueBaseVariant(Medicine family) =>
    representativeMedicine(family);

/// Exact SKU metadata is localized only for display. Compound strengths, pack
/// counts, decimal values, ratios and the original product form are preserved.
String homeVariantMetadata(Medicine variant, String languageCode) {
  final retail = variant.retail;
  if (retail != null) {
    return [
      retail.label(retail.strength, languageCode),
      retail.label(retail.pack, languageCode),
    ].where((value) => value.isNotEmpty).join(' · ');
  }
  final english = languageCode == 'en';
  final rawStrength = variant.strength.trim().replaceAllMapped(
    RegExp(r'(\d)(?=[A-Za-z])'),
    (m) => '${m[1]} ',
  );
  final rawForm = variant.dosageForm.trim();
  var rawPack = variant.packSize.trim().replaceAllMapped(
    RegExp(r'(\d)(?=[A-Za-z])'),
    (m) => '${m[1]} ',
  );
  // A single pack containing a stated count does not need an extra container
  // phrase. Only this explicit structured pattern is shortened; unknown pack
  // attributes and conflicting form data remain as supplied.
  final singlePack = RegExp(
    r'^1\s+pack\s+(\d+)\s+(tablets?|capsules?|sachets?)$',
    caseSensitive: false,
  ).firstMatch(rawPack);
  if (singlePack != null) {
    final count = singlePack[1]!;
    final unit = singlePack[2]!.toLowerCase().replaceFirst(RegExp(r's$'), '');
    rawPack = '$count $unit${count == '1' ? '' : 's'}';
  }
  final match = RegExp(
    english
        ? r'^(\d+)\s+(tablets?|capsules?|ampoules?|sachets?|bottles?|suspensions?|syrups?|powders?|packs?|drops?|vials?)$'
        : r'^(\d+)\s*(tablets?|capsules?|ampoules?|sachets?|bottles?|suspensions?|syrups?|powders?|packs?|drops?|vials?)$',
    caseSensitive: false,
  ).firstMatch(rawPack);
  final unit = match?.group(2)?.toLowerCase();
  final form = english
      ? rawForm
      : dariMedicineMetadata(
          variant.dosageFormDari.trim().isNotEmpty
              ? variant.dosageFormDari.trim()
              : rawForm,
        );
  final packAlreadyNamesForm =
      form.isNotEmpty &&
      unit != null &&
      (english
          ? unit.startsWith(rawForm.toLowerCase())
          : form == dariMedicineMetadata(unit));
  return [
    if (rawStrength.isNotEmpty)
      english ? rawStrength : dariMedicineStrength(variant),
    if (form.isNotEmpty && !packAlreadyNamesForm) form,
    if (rawPack.isNotEmpty) english ? rawPack : dariMedicineMetadata(rawPack),
  ].join(' · ');
}

class V2ProductCard extends ConsumerStatefulWidget {
  const V2ProductCard({
    required this.medicine,
    this.live = true,
    this.presentation = ProductCardPresentation.catalogue,
    this.actionAccent = ProductCardActionAccent.brandTeal,
    this.onOpen,
    this.onAction,
    super.key,
  });
  final Medicine medicine;
  final ValueChanged<Medicine>? onOpen, onAction;
  final bool live;
  final ProductCardPresentation presentation;
  final ProductCardActionAccent actionAccent;
  @override
  ConsumerState<V2ProductCard> createState() => _V2ProductCardState();
}

class _V2ProductCardState extends ConsumerState<V2ProductCard> {
  bool busy = false;

  void open(Medicine m) {
    if (widget.onOpen != null) {
      widget.onOpen!(m);
    } else {
      context.push('/medicines/${m.id}');
    }
  }

  Future<void> add() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final sku = homeCatalogueBaseVariant(widget.medicine);
      await ref.read(cartProvider.notifier).add(sku);
      if (!mounted || homeCatalogueBaseVariant(widget.medicine).id != sku.id) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          showCloseIcon: true,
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
                'افزودن ممکن نشد. موجودی را بررسی و دوباره تلاش کنید.',
                'Could not add this item. Check availability and try again.',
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
    final m = homeCatalogueBaseVariant(widget.medicine);
    final live = widget.live && !ref.watch(offlineProvider);
    final canAdd =
        live &&
        m.canOrder &&
        !m.prescriptionRequired &&
        m.inStock &&
        m.currentPrice != null;
    return LayoutBuilder(
      builder: (context, box) =>
          widget.presentation == ProductCardPresentation.categoryRow
          ? _categoryCard(context, box, m, live, canAdd)
          : _homeCard(context, box, m, live, canAdd),
    );
  }

  Widget _categoryCard(
    BuildContext context,
    BoxConstraints box,
    Medicine m,
    bool live,
    bool canAdd,
  ) {
    final language = Localizations.localeOf(context).languageCode;
    final details = homeVariantMetadata(m, language);
    final imageWidth = (box.maxWidth * .32).clamp(84.0, 131.0);
    final form =
        m.retail?.label(m.retail!.form, language) ?? m.displayDosageForm;
    final identity = [
      details,
      if (form.isNotEmpty &&
          !details.toLowerCase().contains(form.toLowerCase()) &&
          !details.toLowerCase().contains(
            form.toLowerCase().replaceFirst(RegExp(r's$'), ''),
          ))
        form,
    ].where((v) => v.isNotEmpty).join(' · ');
    final review = m.needsDispensingReview && !m.canOrder;
    return Material(
      color: Colors.white,
      elevation: 1,
      shadowColor: const Color(0x231c3f80),
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('product-card-open-${m.id}'),
        onTap: () => open(m),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(7, 7, 8, 7),
          child: Row(
            children: [
              SizedBox(
                width: imageWidth,
                height: imageWidth * .81,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: MedicineImage(
                    medicine: m,
                    compactFallback: true,
                    backgroundColor: const Color(0xfff6f8ff),
                    padding: const EdgeInsets.all(2),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _cardTitle(m),
                      style: V2.text(
                        16,
                        weight: FontWeight.w800,
                        color: V2.ink,
                        height: 1.16,
                      ),
                    ),
                    if (identity.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          identity,
                          style: V2.text(12, color: V2.body, height: 1.23),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _homeAvailability(m, live),
                          style: V2.text(
                            11,
                            weight: FontWeight.w600,
                            color: m.inStock && live ? V2.success : V2.muted,
                          ),
                        ),
                        if (m.prescriptionRequired) const V2PrescriptionBadge(),
                        if (review)
                          Text(
                            DariStrings.t(
                              'در انتظار بررسی فارمسست',
                              'Awaiting pharmacist review',
                            ),
                            style: V2.text(11, color: V2.muted),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _HomeCompactPriceGroup(
                            medicineId: m.id,
                            price: _cardPrice(m, live, false, language),
                            quote: _verifiedCardOffer(m, live),
                          ),
                        ),
                        _action(m, canAdd, homeCompact: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _homeCard(
    BuildContext context,
    BoxConstraints box,
    Medicine medicine,
    bool live,
    bool canAdd,
  ) {
    final width = box.maxWidth;
    final language = Localizations.localeOf(context).languageCode;
    final metadata = homeVariantMetadata(medicine, language);
    return Material(
      color: Colors.white,
      elevation: 1,
      shadowColor: const Color(0x241c3f80),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: Color(0xffe1e8f5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('product-card-open-${medicine.id}'),
        onTap: () => open(medicine),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: ValueKey('card-image-stage-${medicine.id}'),
                height: _homeImageHeight(width),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: MedicineImage(
                          medicine: medicine,
                          backgroundColor: const Color(0xfff5f8ff),
                          compactFallback: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 1,
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      end: -6,
                      top: -4,
                      child: V2FavoriteButton(medicine: medicine),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      MediaQuery.textScalerOf(context).scale(13.25) * 2.4,
                ),
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: _medicineTitle(medicine, _homeTitleStyle),
                ),
              ),
              ...[
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        MediaQuery.textScalerOf(context).scale(11.5) * 2.4,
                  ),
                  child: Tooltip(
                    message: metadata,
                    child: Semantics(
                      label: metadata,
                      excludeSemantics: true,
                      child: Text(
                        metadata,
                        maxLines:
                            MediaQuery.textScalerOf(context).scale(12) <= 15
                            ? 3
                            : null,
                        overflow:
                            MediaQuery.textScalerOf(context).scale(12) <= 15
                            ? TextOverflow.ellipsis
                            : null,
                        textAlign: TextAlign.start,
                        style: _homeMetadataStyle,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                medicine.needsDispensingReview && !medicine.canOrder
                    ? DariStrings.t(
                        'در انتظار بررسی فارمسست',
                        'Awaiting pharmacist review',
                      )
                    : _homeAvailability(medicine, live),
                style: _homeMetadataStyle.copyWith(
                  color: medicine.inStock && live ? V2.success : V2.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (box.hasBoundedHeight) const Spacer(),
              const SizedBox(height: 6),
              _footer(medicine, live, canAdd, width - 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footer(Medicine m, bool live, bool canAdd, double inner) {
    final language = Localizations.localeOf(context).languageCode;
    final price = _cardPrice(m, live, true, language);
    final pricing = _HomeCompactPriceGroup(
      medicineId: m.id,
      price: price,
      quote: _verifiedCardOffer(m, live),
    );
    final key = ValueKey('card-footer-${m.id}');
    final action = _action(m, canAdd, homeCompact: true);
    if (_stackCardAction(context, price, inner)) {
      return Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pricing,
          Align(alignment: AlignmentDirectional.centerEnd, child: action),
        ],
      );
    }
    return Row(
      key: key,
      children: [
        Expanded(child: pricing),
        const SizedBox(width: 2),
        action,
      ],
    );
  }

  Widget _medicineTitle(Medicine medicine, TextStyle style) => Row(
    children: [
      Expanded(
        child: Semantics(
          label: medicine.displayName,
          excludeSemantics: true,
          child: Text(
            _cardTitle(medicine),
            maxLines: MediaQuery.textScalerOf(context).scale(12) <= 15
                ? 2
                : null,
            overflow: MediaQuery.textScalerOf(context).scale(12) <= 15
                ? TextOverflow.ellipsis
                : null,
            textAlign: TextAlign.start,
            style: style,
          ),
        ),
      ),
      if (medicine.prescriptionRequired) ...[
        const SizedBox(width: 3),
        _HomePrescriptionIndicator(
          key: ValueKey('home-rx-badge-${medicine.id}'),
        ),
      ],
    ],
  );

  Widget _action(
    Medicine m,
    bool canAdd, {
    bool homeCompact = false,
  }) => SizedBox(
    width: 44,
    height: 44,
    child: IconButton(
      key: ValueKey('home-add-${m.id}'),
      tooltip:
          m.prescriptionRequired &&
              m.canOrder &&
              m.inStock &&
              widget.live &&
              !ref.watch(offlineProvider)
          ? DariStrings.t('مشاهده روند نسخه', 'View prescription flow')
          : canAdd
          ? DariStrings.t('افزودن به سبد', 'Add to cart')
          : DariStrings.t('مشاهده جزئیات محصول', 'View product details'),
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        maximumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: busy
          ? null
          : () {
              if (widget.onAction != null &&
                  (canAdd ||
                      (m.inStock &&
                          m.canOrder &&
                          m.prescriptionRequired &&
                          widget.live &&
                          !ref.read(offlineProvider)))) {
                widget.onAction!(m);
              } else if (canAdd) {
                add();
              } else {
                open(m);
              }
            },
      icon: _CardActionSurface(
        key: ValueKey('home-action-surface-${m.id}'),
        busy: busy,
        unavailable:
            !widget.live ||
            ref.watch(offlineProvider) ||
            !m.inStock ||
            !m.canOrder,
        compact: homeCompact,
        accent: widget.actionAccent,
        child: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(
                m.prescriptionRequired && m.inStock && m.canOrder && widget.live
                    ? Icons.description_outlined
                    : canAdd
                    ? Icons.add_shopping_cart_outlined
                    : Icons.info_outline_rounded,
                size: 20,
                color: Colors.white,
              ),
      ),
    ),
  );
}

// Shared typography and image proportions follow the Home card.
TextStyle get _homeTitleStyle =>
    V2.text(13.25, weight: FontWeight.w700, color: V2.ink, height: 1.2);
TextStyle get _homeMetadataStyle => V2.text(11.5, color: V2.muted, height: 1.2);
TextStyle get _homeAmountStyle =>
    V2.text(17.5, weight: FontWeight.w800, color: V2.ink, height: 1.25);
TextStyle get _homeCurrencyStyle =>
    V2.text(11.5, weight: FontWeight.w700, color: V2.ink, height: 1.25);
TextStyle get _homePriceLabelStyle =>
    _homeMetadataStyle.copyWith(fontWeight: FontWeight.w600);
double _homeImageHeight(double width) => math.min((width - 12) * .78, 126);

class _HomePrescriptionIndicator extends StatelessWidget {
  const _HomePrescriptionIndicator({super.key});
  String get description =>
      DariStrings.t('نیاز به نسخه', 'Prescription required');
  @override
  Widget build(BuildContext context) => Tooltip(
    message: description,
    excludeFromSemantics: true,
    child: Semantics(
      label: description,
      excludeSemantics: true,
      child: SizedBox(
        width: 17,
        height: 17,
        child: const Icon(
          Icons.description_outlined,
          color: V2.action,
          size: 16,
        ),
      ),
    ),
  );
}

class _CardActionSurface extends StatefulWidget {
  const _CardActionSurface({
    required this.child,
    required this.busy,
    required this.unavailable,
    required this.compact,
    required this.accent,
    super.key,
  });
  final Widget child;
  final bool busy, unavailable, compact;
  final ProductCardActionAccent accent;
  @override
  State<_CardActionSurface> createState() => _CardActionSurfaceState();
}

class _CardActionSurfaceState extends State<_CardActionSurface> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => pressed = true),
    onPointerUp: (_) => setState(() => pressed = false),
    onPointerCancel: (_) => setState(() => pressed = false),
    child: Container(
      width: widget.compact ? 32 : 40,
      height: widget.compact ? 32 : 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: widget.busy
            ? const Color(0xFF4773BB)
            : widget.unavailable
            ? const Color(0xFF7C879B)
            : (pressed ? const Color(0xFF073EA5) : V2.action),
        borderRadius: BorderRadius.circular(20),
      ),
      child: widget.child,
    ),
  );
}

PriceQuote? _verifiedCardOffer(Medicine exact, bool live) {
  final quote = exact.pricing;
  return live &&
          quote?.isCurrentOffer == true &&
          quote!.skuId == exact.id &&
          exact.currentPrice == quote.sellingPrice
      ? quote
      : null;
}

TextStyle _previousPriceStyle(bool home) => V2
    .text(home ? 11 : 11.5, color: V2.body, height: 1.2)
    .copyWith(
      decoration: TextDecoration.lineThrough,
      decorationColor: V2.body,
      decorationThickness: 1.6,
    );

class _DiscountPill extends StatelessWidget {
  const _DiscountPill({
    required this.text,
    required this.home,
    this.horizontalPadding = 4,
    super.key,
  });
  final String text;
  final bool home;
  final double horizontalPadding;
  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final fontSize = home ? 10.5 : 11.5;
    final height = scale.scale(fontSize) * 1.5 + 2;
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: const Color(0xFFCC3038),
        borderRadius: BorderRadius.circular(6),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: V2.text(
          fontSize,
          weight: FontWeight.w700,
          color: Colors.white,
          height: 1,
        ),
      ),
    );
  }
}

/// Put a genuine offer beside its selling price where normal-sized copy fits.
/// Larger text or unusually long amounts retain the complete values on two
/// levels instead of compressing text or clipping the price.
class _HomeCompactPriceGroup extends StatelessWidget {
  const _HomeCompactPriceGroup({
    required this.medicineId,
    required this.price,
    required this.quote,
  });
  final String medicineId, price;
  final PriceQuote? quote;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final offer = quote;
      final selling = _homePriceText(price);
      if (offer == null) return selling;
      final language = Localizations.localeOf(context).languageCode;
      final spacing = _homeOfferSpacing(
        context,
        offer,
        price,
        language,
        constraints.maxWidth,
      );
      final previous = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: formatV2Afn(offer.regularPrice!, language),
            excludeSemantics: true,
            child: Text(
              formatV2Afn(offer.regularPrice!, language).split('\u00a0').first,
              key: ValueKey('card-previous-price-$medicineId'),
              maxLines: 1,
              softWrap: false,
              textDirection: TextDirection.ltr,
              style: _previousPriceStyle(true),
            ),
          ),
          SizedBox(width: spacing.oldToDiscount),
          _DiscountPill(
            key: ValueKey('card-discount-$medicineId'),
            text: formatV2Percent(offer.discountPercent, language),
            home: true,
            horizontalPadding: spacing.pillPadding,
          ),
        ],
      );
      if (_homeOfferFitsInline(
        context,
        offer,
        price,
        language,
        constraints.maxWidth,
      )) {
        return Row(
          key: ValueKey('card-inline-offer-$medicineId'),
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            previous,
            SizedBox(width: spacing.priceGap),
            selling,
          ],
        );
      }
      return Column(
        key: ValueKey('card-stacked-offer-$medicineId'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The rail normally widens for long prices. This remains defensive
          // for a card embedded directly into another constrained surface.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: previous,
          ),
          const SizedBox(height: 3),
          selling,
        ],
      );
    },
  );
}

({double oldToDiscount, double pillPadding, double priceGap}) _homeOfferSpacing(
  BuildContext context,
  PriceQuote quote,
  String price,
  String language,
  double width,
) {
  if (_offerLineWidth(context, quote, language) +
          4 +
          _homePriceWidth(context, price) <=
      width) {
    return (oldToDiscount: 3, pillPadding: 4, priceGap: 4);
  }
  // A three-digit selling amount can need a little less offer-only padding at
  // three-across widths. Preserve both monetary font sizes and the full pill.
  return (oldToDiscount: 1, pillPadding: 3, priceGap: 2);
}

bool _homeOfferFitsInline(
  BuildContext context,
  PriceQuote quote,
  String price,
  String language,
  double width,
) {
  if (!price.contains('\u00a0')) return false;
  final spacing = _homeOfferSpacing(context, quote, price, language, width);
  return _offerLineWidth(
            context,
            quote,
            language,
            oldToDiscount: spacing.oldToDiscount,
            pillPadding: spacing.pillPadding,
          ) +
          spacing.priceGap +
          _homePriceWidth(context, price) <=
      width;
}

double _offerLineWidth(
  BuildContext context,
  PriceQuote quote,
  String language, {
  double oldToDiscount = 3,
  double pillPadding = 4,
}) {
  double measure(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  return measure(
        formatV2Afn(quote.regularPrice!, language).split('\u00a0').first,
        _previousPriceStyle(true),
      ) +
      oldToDiscount +
      2 * pillPadding +
      measure(
        formatV2Percent(quote.discountPercent, language),
        V2.text(10.5, weight: FontWeight.w700, height: 1),
      );
}

bool _stackCardAction(BuildContext context, String price, double inner) =>
    !price.contains('\u00a0') || _homePriceWidth(context, price) + 46 > inner;

String _homeAvailability(Medicine medicine, bool live) => !live
    ? DariStrings.t('برای موجودی وصل شوید', 'Connect for availability')
    : medicine.availableQuantity > 0
    ? DariStrings.t('موجود در انبار', 'In stock')
    : DariStrings.unavailable;

TextSpan _homeMoneySpan(String text) {
  final split = text.lastIndexOf('\u00a0');
  return TextSpan(
    style: _homeAmountStyle,
    children: [
      TextSpan(text: text.substring(0, split)),
      TextSpan(text: text.substring(split), style: _homeCurrencyStyle),
    ],
  );
}

double _homePriceWidth(BuildContext context, String text) {
  if (!text.contains('\u00a0')) return 0;
  final painter = TextPainter(
    text: TextSpan(
      style: DefaultTextStyle.of(context).style,
      children: [_homeMoneySpan(text)],
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

Widget _homePriceText(String text) => Semantics(
  label: text,
  excludeSemantics: true,
  child: text.contains('\u00a0')
      ? FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text.rich(
            _homeMoneySpan(text),
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.start,
          ),
        )
      : Text(text, style: _homePriceLabelStyle),
);

// Presentation whitespace permits wrapping at existing punctuation without
// editing the catalogue name.
String _cardTitle(Medicine m) =>
    m.displayName.replaceAllMapped(RegExp(r',(?=\S)'), (_) => ', ');

String _cardPrice(Medicine m, bool live, bool home, String language) {
  final priced = homeCatalogueBaseVariant(m);
  return live && priced.currentPrice != null
      ? formatV2Afn(priced.currentPrice!, language)
      : DariStrings.t('قیمت زنده ناموجود', 'Price unavailable');
}

/// Three equal columns with natural row height for wrapped names, prices and
/// accessibility text. Paginated screens build only the visible rows.
class V2MedicineGrid extends StatelessWidget {
  const V2MedicineGrid({
    required this.items,
    this.live = true,
    this.sliver = false,
    this.presentation = ProductCardPresentation.catalogue,
    this.actionAccent = ProductCardActionAccent.brandTeal,
    this.onOpen,
    this.onAction,
    super.key,
  });
  final List<Medicine> items;
  final bool live, sliver;
  final ProductCardPresentation presentation;
  final ProductCardActionAccent actionAccent;
  final ValueChanged<Medicine>? onOpen, onAction;
  static const columns = 3;
  static const gap = 8.0;
  static double cardWidth(double width) =>
      (width - gap * (columns - 1)) / columns;

  @override
  Widget build(BuildContext context) {
    final unique = groupMedicineFamilies(items);
    if (presentation == ProductCardPresentation.categoryRow) {
      Widget buildRow(BuildContext context, int i) => Padding(
        padding: EdgeInsets.only(bottom: i + 1 < unique.length ? gap : 0),
        child: V2ProductCard(
          key: ValueKey(unique[i].id),
          medicine: unique[i],
          live: live,
          presentation: presentation,
          actionAccent: actionAccent,
          onOpen: onOpen,
          onAction: onAction,
        ),
      );
      if (sliver) {
        return SliverList.builder(
          itemCount: unique.length,
          itemBuilder: buildRow,
        );
      }
      return ListView.builder(itemCount: unique.length, itemBuilder: buildRow);
    }
    final rows = (unique.length + columns - 1) ~/ columns;
    Widget row(BuildContext context, int index) => Padding(
      padding: EdgeInsets.only(bottom: index + 1 < rows ? gap : 0),
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        columnWidths: const {
          1: FixedColumnWidth(gap),
          3: FixedColumnWidth(gap),
        },
        children: [
          TableRow(
            children: [
              for (var column = 0; column < columns; column++) ...[
                if (column > 0) const SizedBox.shrink(),
                if (index * columns + column < unique.length)
                  V2ProductCard(
                    key: ValueKey(unique[index * columns + column].id),
                    medicine: unique[index * columns + column],
                    live: live,
                    presentation: presentation,
                    actionAccent: actionAccent,
                    onOpen: onOpen,
                    onAction: onAction,
                  )
                else
                  const SizedBox.shrink(),
              ],
            ],
          ),
        ],
      ),
    );
    if (sliver) return SliverList.builder(itemCount: rows, itemBuilder: row);
    return LayoutBuilder(
      builder: (_, constraints) => ListView.builder(
        itemBuilder: row,
        itemCount: rows,
        padding: EdgeInsets.zero,
        primary: false,
        shrinkWrap: !constraints.hasBoundedHeight,
        physics: constraints.hasBoundedHeight
            ? null
            : const NeverScrollableScrollPhysics(),
      ),
    );
  }
}

/// Section gutter for Home's shared three-column grid.
class V2ProductRail extends StatelessWidget {
  const V2ProductRail({
    required this.items,
    this.live = true,
    this.presentation = ProductCardPresentation.catalogue,
    this.actionAccent = ProductCardActionAccent.brandTeal,
    super.key,
  });
  final List<Medicine> items;
  final bool live;
  final ProductCardPresentation presentation;
  final ProductCardActionAccent actionAccent;
  @override
  Widget build(BuildContext context) => Padding(
    padding: V2.gutter,
    child: V2MedicineGrid(
      items: items,
      live: live,
      presentation: presentation,
      actionAccent: actionAccent,
    ),
  );
}
