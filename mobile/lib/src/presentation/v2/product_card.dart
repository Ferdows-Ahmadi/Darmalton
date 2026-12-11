import 'package:flutter/material.dart';
import 'stitch_symbols.dart';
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
enum StitchHomeCard {
  shelf(112, 16, 8, 6, 11),
  popular(96, 16, 8, 4, 11),
  economy(80, 12, 6, 4, 10);

  const StitchHomeCard(
    this.stage,
    this.radius,
    this.padding,
    this.gap,
    this.textSize,
  );
  final double stage, radius, padding, gap, textSize;
}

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
    this.stitchHome,
    super.key,
  });
  final Medicine medicine;
  final StitchHomeCard? stitchHome;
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
        !m.requiresPrescriptionForPurchase &&
        m.inStock &&
        m.currentPrice != null;
    final lang = Localizations.localeOf(context).languageCode;
    final price = m.currentPrice;
    final offer =
        live &&
            m.pricing?.isCurrentOffer == true &&
            m.pricing!.skuId == m.id &&
            m.pricing!.sellingPrice == price
        ? m.pricing
        : null;
    final description = homeVariantMetadata(m, lang);
    final label = !live
        ? DariStrings.t(
            'برای بررسی موجودی وصل شوید',
            'Connect for availability',
          )
        : !m.inStock
        ? DariStrings.unavailable
        : m.prescriptionRequired
        ? DariStrings.t('نسخه‌ای', 'Rx')
        : '';
    final tip = canAdd
        ? DariStrings.t('افزودن به سبد', 'Add to cart')
        : live && m.inStock && m.canOrder && m.requiresPrescriptionForPurchase
        ? DariStrings.t('مشاهده روند نسخه', 'View prescription flow')
        : DariStrings.t('مشاهده جزئیات محصول', 'View product details');
    final stitch = widget.stitchHome;
    final compact =
        stitch != null && MediaQuery.textScalerOf(context).scale(11) <= 12.1;
    final stageRadius = stitch?.radius ?? 14;
    final stage = ClipRRect(
      borderRadius: BorderRadius.circular(stageRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MedicineImage(
            key: ValueKey('card-image-stage-${m.id}'),
            medicine: m,
            backgroundColor: V2.ice,
            compactFallback: true,
            padding: EdgeInsets.all(stitch?.padding ?? 2),
          ),
          if (label.isNotEmpty)
            PositionedDirectional(
              key: m.prescriptionRequired
                  ? ValueKey('home-rx-badge-${m.id}')
                  : null,
              start: stitch == null ? 4 : 6,
              top: stitch == null ? 4 : 6,
              end: 41,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: V2.tint,
                    borderRadius: BorderRadius.circular(stitch == null ? 8 : 4),
                  ),
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: V2.text(
                      9.5,
                      color: stitch == null ? V2.action : V2.deepTintInk,
                      weight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ),
          if (stitch == null || stitch == StitchHomeCard.shelf)
            PositionedDirectional(
              end: 0,
              top: 0,
              child: V2FavoriteButton(medicine: m, stitchHome: stitch != null),
            ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: IconButton(
              key: ValueKey('home-add-${m.id}'),
              tooltip: tip,
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                maximumSize: const Size(48, 48),
                alignment: stitch == null
                    ? null
                    : AlignmentDirectional.bottomEnd,
              ),
              onPressed: busy
                  ? null
                  : () {
                      if (widget.onAction != null &&
                          (canAdd ||
                              (live &&
                                  m.inStock &&
                                  m.canOrder &&
                                  m.requiresPrescriptionForPurchase))) {
                        widget.onAction!(m);
                      } else if (canAdd) {
                        add();
                      } else {
                        open(m);
                      }
                    },
              padding: stitch == null
                  ? EdgeInsets.zero
                  : EdgeInsetsDirectional.only(
                      end: stitch == StitchHomeCard.economy ? 4 : 6,
                      bottom: stitch == StitchHomeCard.economy ? 4 : 6,
                    ),
              icon: CircleAvatar(
                radius: stitch == StitchHomeCard.economy
                    ? 10
                    : stitch != null
                    ? 12
                    : 14,
                backgroundColor: m.requiresPrescriptionForPurchase
                    ? V2.action
                    : Colors.white,
                foregroundColor: m.requiresPrescriptionForPurchase
                    ? Colors.white
                    : V2.ink,
                child: busy
                    ? const SizedBox.square(
                        dimension: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        m.requiresPrescriptionForPurchase
                            ? stitch == null
                                  ? Icons.description_outlined
                                  : StitchSymbols.uploadFile
                            : canAdd
                            ? StitchSymbols.add
                            : Icons.info_outline,
                        size: stitch == StitchHomeCard.economy
                            ? 12
                            : stitch != null
                            ? 14
                            : 16,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('product-card-open-${m.id}'),
        borderRadius: BorderRadius.circular(stageRadius),
        onTap: () => open(m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stitch == null)
              AspectRatio(aspectRatio: 1, child: stage)
            else
              SizedBox(height: stitch.stage, child: stage),
            SizedBox(height: stitch?.gap ?? 5),
            Tooltip(
              message: [
                m.displayName,
                description,
              ].where((s) => s.isNotEmpty).join(' · '),
              child: Text(
                m.displayName,
                maxLines: compact ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: V2.text(
                  stitch?.textSize ?? 12,
                  color: V2.ink,
                  weight: stitch == null ? FontWeight.w700 : FontWeight.w600,
                  height: stitch == null ? 1.35 : 1.5,
                ),
              ),
            ),
            if (description.isNotEmpty && !compact)
              Text(
                description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V2.text(10.5, color: V2.muted, height: 1.35),
              ),
            if (stitch == StitchHomeCard.shelf && offer == null)
              const SizedBox(height: 2),
            if (stitch != null && stitch != StitchHomeCard.shelf)
              const SizedBox(height: 4),
            Text(
              live && price != null
                  ? formatV2Afn(price, lang)
                  : DariStrings.t('قیمت در دسترس نیست', 'Price unavailable'),
              style: V2.text(
                stitch?.textSize ?? 12,
                color: stitch == null ? V2.action : V2.ink,
                weight: FontWeight.w700,
                height: 1.5,
              ),
            ),
            if (offer != null)
              Wrap(
                spacing: 4,
                children: [
                  Text(
                    formatV2Afn(offer.regularPrice!, lang),
                    key: ValueKey('card-previous-price-${m.id}'),
                    style: V2
                        .text(10, color: V2.muted)
                        .copyWith(decoration: TextDecoration.lineThrough),
                  ),
                  Text(
                    formatV2Percent(offer.discountPercent, lang),
                    key: ValueKey('card-discount-${m.id}'),
                    style: V2.text(
                      10,
                      color: V2.action,
                      weight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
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
    final unique = items;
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
    this.stitchHome,
    this.stitchColumns,
    super.key,
  });
  final List<Medicine> items;
  final StitchHomeCard? stitchHome;
  final int? stitchColumns;
  final bool live;
  final ProductCardPresentation presentation;
  final ProductCardActionAccent actionAccent;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = stitchHome == null
          ? V2MedicineGrid.cardWidth(box.maxWidth - 28)
          : 116.0;
      final gap = stitchHome == null ? 8.0 : 10.0;
      if (stitchColumns case final columns?) {
        final spacing = columns == 4 ? 8.0 : 10.0;
        return Padding(
          padding: V2.gutter,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i += columns) ...[
                if (i != 0) SizedBox(height: spacing),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var j = 0; j < columns; j++) ...[
                      if (j != 0) SizedBox(width: spacing),
                      Expanded(
                        child: i + j >= items.length
                            ? const SizedBox.shrink()
                            : V2ProductCard(
                                medicine: items[i + j],
                                live: live,
                                presentation: presentation,
                                actionAccent: actionAccent,
                                stitchHome: stitchHome,
                              ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      }
      if (items.isEmpty) return const SizedBox.shrink();
      // Shelves contain a small bounded set. Let the tallest actual pack set the row
      // height, including wrapped AFN prices, rather than guessing font metrics.
      return Padding(
        padding: stitchHome == null ? EdgeInsets.zero : V2.gutter,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: 1,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: stitchHome == null
                ? V2.gutter
                : const EdgeInsets.only(bottom: 4),
            child: SizedBox(
              width: items.length * width + (items.length - 1) * gap,
              child: Table(
                defaultVerticalAlignment:
                    TableCellVerticalAlignment.intrinsicHeight,
                columnWidths: {
                  for (int j = 0; j < items.length - 1; j++)
                    2 * j + 1: FixedColumnWidth(gap),
                },
                children: [
                  TableRow(
                    children: [
                      for (int i = 0; i < items.length; i++) ...[
                        if (i != 0) const SizedBox.shrink(),
                        V2ProductCard(
                          medicine: items[i],
                          live: live,
                          presentation: presentation,
                          actionAccent: actionAccent,
                          stitchHome: stitchHome,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
