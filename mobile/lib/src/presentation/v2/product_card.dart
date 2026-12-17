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

/// Grouped API rows identify their representative SKU by id. Retained, older
/// groups may use a synthetic parent id; display an actual member in that case.
Medicine homeCatalogueBaseVariant(Medicine family) =>
    representativeMedicine(family);

/// Translate only known pack and unit tokens, preserving the exact strength,
/// compound ingredient names, punctuation, ratios and unfamiliar markings.
String pashtoPackMetadata(String raw) {
  const units = {
    'tablet': 'ګولۍ',
    'tablets': 'ګولۍ',
    'capsule': 'کپسول',
    'capsules': 'کپسولونه',
    'syrup': 'شربت',
    'syrups': 'شربتونه',
    'injection': 'پیچکاري',
    'suspension': 'سسپنشن',
    'sachet': 'کڅوړه',
    'sachets': 'کڅوړې',
    'powder': 'پوډر',
    'bottle': 'بوتل',
    'bottles': 'بوتلونه',
    'pack': 'بسته',
    'packs': 'بستې',
    'box': 'بکس',
    'carton': 'کارتن',
    'drop': 'څاڅکی',
    'drops': 'څاڅکي',
    'cream': 'کریم',
    'vial': 'ویال',
    'vials': 'ویالونه',
    'ampoule': 'امپول',
    'ampoules': 'امپولونه',
    'mg': 'ملي ګرامه',
    'ml': 'ملي لیتره',
    'mcg': 'مایکرو ګرامه',
    'g': 'ګرامه',
  };
  return raw
      .replaceAllMapped(RegExp(r'(\d)(?=[A-Za-z])'), (m) => '${m[1]} ')
      .replaceAllMapped(
        RegExp(r'[A-Za-z]+'),
        (m) => units[m[0]!.toLowerCase()] ?? m[0]!,
      )
      .replaceAllMapped(
        RegExp(r'[0-9]'),
        (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
      );
}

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
  if (languageCode == 'ps') {
    return [
      if (rawStrength.isNotEmpty) pashtoPackMetadata(rawStrength),
      if (rawForm.isNotEmpty && unit?.startsWith(rawForm.toLowerCase()) != true)
        pashtoPackMetadata(rawForm),
      if (rawPack.isNotEmpty) pashtoPackMetadata(rawPack),
    ].join(' · ');
  }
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
    this.directoryTile = false,
    this.presentation = ProductCardPresentation.catalogue,
    this.onOpen,
    this.stitchHome,
    super.key,
  });
  final Medicine medicine;
  final StitchHomeCard? stitchHome;
  final ValueChanged<Medicine>? onOpen;
  final bool live;
  final bool directoryTile;
  final ProductCardPresentation presentation;
  @override
  ConsumerState<V2ProductCard> createState() => _V2ProductCardState();
}

class _V2ProductCardState extends ConsumerState<V2ProductCard> {
  void open(Medicine m) {
    if (widget.onOpen != null) {
      widget.onOpen!(m);
    } else {
      context.push('/medicines/${m.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = homeCatalogueBaseVariant(widget.medicine);
    final offline = ref.watch(offlineProvider);
    final live =
        widget.live &&
        !offline &&
        !(m.currentPrice == null && m.lastKnownPrice != null);
    final historical =
        m.lastKnownPrice ?? (widget.live ? m.currentPrice : null);
    final atPharmacy = live && m.pharmacyInStock && !m.inStock;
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
    // Home cards share the first row with the favorite button. Use two short
    // words so English can wrap without implying a physical stock count.
    final unavailable = widget.stitchHome != null && DariStrings.isEnglish
        ? 'Can’t order'
        : DariStrings.unavailable;
    final label = !live && !offline
        ? ''
        : !live
        ? DariStrings.t(
            'برای بررسی موجودی وصل شوید',
            'Connect for availability',
          )
        : atPharmacy
        ? DariStrings.pharmacyStock
        : !m.inStock
        ? unavailable
        : DariStrings.pharmacyStock;
    final stitch = widget.stitchHome;

    final stageRadius = stitch?.radius ?? 16;
    final stage = ClipRRect(
      borderRadius: BorderRadius.circular(stageRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MedicineImage(
            key: ValueKey('card-image-stage-${m.id}'),
            medicine: m,
            backgroundColor: V2
                .of(context)
                .adapt(V2.ice, const Color(0xffe7eaeb)),
            compactFallback: true,
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
          ),
          if (label.isNotEmpty)
            PositionedDirectional(
              key: ValueKey('card-availability-${m.id}'),
              start: stitch == null ? 4 : 6,
              top: stitch == null ? 4 : 6,
              end: 41,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: atPharmacy
                      ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
                      : const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: atPharmacy
                        ? V2
                              .of(context)
                              .adapt(
                                const Color(0xffe5f6ed),
                                V2.of(context).successSurface,
                              )
                        : V2.of(context).tint,
                    borderRadius: BorderRadius.circular(stitch == null ? 8 : 4),
                  ),
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: V2.readingDirection(context),
                    style: V2.text(
                      atPharmacy ? 9 : 9.5,
                      color: atPharmacy
                          ? V2.of(context).success
                          : stitch == null
                          ? V2.of(context).action
                          : V2.of(context).deepTintInk,
                      weight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ),
          PositionedDirectional(
            end: 0,
            top: 0,
            child: V2FavoriteButton(medicine: m, stitchHome: stitch != null),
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
              AspectRatio(
                aspectRatio: widget.directoryTile ? 114 / 112 : 1,
                child: stage,
              )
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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textDirection: V2.readingDirection(context),
                style: V2.text(
                  12,
                  color: V2.of(context).ink,
                  weight: FontWeight.w600,
                  height: stitch == null ? 1.35 : 1.5,
                ),
              ),
            ),
            if (description.isNotEmpty && description != m.displayName)
              Text(
                description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: V2.readingDirection(context),
                style: V2.text(10.5, color: V2.of(context).muted, height: 1.35),
              ),
            if (m.requiresPrescriptionForPurchase)
              Text(
                DariStrings.t('نسخه‌ای', 'Rx', pashto: 'نسخه لازمه ده'),
                key: ValueKey('home-rx-badge-${m.id}'),
                textDirection: V2.readingDirection(context),
                style: V2
                    .of(context)
                    .text(
                      10,
                      color: V2.of(context).muted,
                      weight: FontWeight.w600,
                    ),
              ),
            if (stitch == StitchHomeCard.shelf && offer == null)
              const SizedBox(height: 2),
            if (stitch != null && stitch != StitchHomeCard.shelf)
              const SizedBox(height: 4),
            Text(
              live && price != null
                  ? formatV2Afn(price, lang)
                  : !live && historical != null
                  ? '${DariStrings.t('آخرین قیمت', 'Last price')} · ${formatV2Afn(historical, lang)}'
                  : DariStrings.t('قیمت در دسترس نیست', 'Price unavailable'),
              textDirection: V2.readingDirection(context),
              style: V2.text(
                12,
                color: live ? V2.of(context).ink : V2.of(context).muted,
                weight: live ? FontWeight.w700 : FontWeight.w500,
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
                    textDirection: V2.readingDirection(context),
                    style: V2
                        .text(10, color: V2.of(context).muted)
                        .copyWith(decoration: TextDecoration.lineThrough),
                  ),
                  Text(
                    formatV2Percent(offer.discountPercent, lang),
                    key: ValueKey('card-discount-${m.id}'),
                    textDirection: V2.readingDirection(context),
                    style: V2.text(
                      10,
                      color: V2.of(context).action,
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
    this.onOpen,
    super.key,
  });
  final List<Medicine> items;
  final bool live, sliver;
  final ProductCardPresentation presentation;
  final ValueChanged<Medicine>? onOpen;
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
          onOpen: onOpen,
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
    // The export uses 10 px between catalogue tiles and 8 px on Home rails.
    final spacing = sliver ? 10.0 : gap;
    final rows = (unique.length + columns - 1) ~/ columns;
    Widget row(BuildContext context, int index) => Padding(
      padding: EdgeInsets.only(bottom: index + 1 < rows ? spacing : 0),
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        columnWidths: {
          1: FixedColumnWidth(spacing),
          3: FixedColumnWidth(spacing),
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
                    directoryTile: sliver,
                    live: live,
                    presentation: presentation,
                    onOpen: onOpen,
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
    this.stitchHome,
    this.stitchColumns,
    super.key,
  });
  final List<Medicine> items;
  final StitchHomeCard? stitchHome;
  final int? stitchColumns;
  final bool live;
  final ProductCardPresentation presentation;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final gap = stitchHome == null ? V2MedicineGrid.gap : 10.0;
      final available = box.maxWidth - V2.gutter.horizontal;
      // A partial pack can crop a leading digit from the price or strength.
      // Fit whole cards at rest, including inside a narrower parent viewport.
      final slots = stitchHome == null
          ? V2MedicineGrid.columns
          : ((available + gap) / (116 + gap)).round().clamp(1, 12);
      final width = ((available - (slots - 1) * gap) / slots).clamp(
        1.0,
        double.infinity,
      );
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
