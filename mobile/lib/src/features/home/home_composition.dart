import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import 'home_sections.dart';

/// Home-only search geometry; the complete 54 dp row remains a touch target.
class HomeDiscoverySearch extends StatelessWidget {
  const HomeDiscoverySearch({this.controlKey, super.key});

  /// Measures the painted field, excluding the larger transparent hit padding.
  final Key? controlKey;
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: () => context.push('/search'),
      label: DariStrings.t(
        'جستجوی دوا و محصولات صحی',
        'Search medicines and health products',
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push('/search'),
          child: SizedBox(
            key: const Key('home-search'),
            height: 54,
            child: Center(
              child: Container(
                key: controlKey,
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: V2.of(context).panel,
                  border: Border.all(color: V2.of(context).line),
                  boxShadow: const [V2.panelShadow],
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Icon(
                      StitchSymbols.search,
                      size: 22,
                      color: V2.of(context).ink,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        DariStrings.t(
                          'جستجوی دوا و محصولات صحی',
                          'Search medicines and health products',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V2.text(
                          13,
                          color: V2.of(context).body,
                          height: 1.2,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 19,
                      color: V2.of(context).body,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeDiscoveryHeading extends StatelessWidget {
  const HomeDiscoveryHeading(this.title, {this.onAll, this.note, super.key});
  final String title;
  final String? note;
  final VoidCallback? onAll;
  @override
  Widget build(BuildContext context) => Padding(
    padding: V2.gutter,
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: V2.text(
                  19,
                  weight: FontWeight.w700,
                  color: V2.of(context).ink,
                  height: 1.2,
                ),
              ),
              if (note != null)
                Text(
                  note!,
                  style: V2.text(11, color: V2.of(context).muted, height: 1.2),
                ),
            ],
          ),
        ),
        if (onAll != null)
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsetsDirectional.only(start: 8),
              minimumSize: const Size(64, 44),
            ),
            onPressed: onAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DariStrings.seeAll,
                  style: V2.text(
                    11.5,
                    weight: FontWeight.w600,
                    color: V2.of(context).action,
                    height: 1.2,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  StitchSymbols.arrowForward,
                  size: 15,
                  color: V2.of(context).action,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Home discovery colors belong to collection artwork, never medical statuses.
class HomeCollectionPair extends StatelessWidget {
  const HomeCollectionPair({
    required this.products,
    required this.onSupplements,
    required this.onIron,
    super.key,
  });
  final List<Medicine> products;
  final VoidCallback onSupplements, onIron;

  @override
  Widget build(BuildContext context) {
    final supplements = homeCategoryProducts(
      products,
      homeSupplementCategories,
    );
    final iron = homeCategoryProducts(products, homeIronCategories);
    final tiles = [
      if (supplements.isNotEmpty)
        _CollectionTile(
          key: const Key('home-supplement-collection'),
          title: DariStrings.t('مکمل‌های غذایی', 'Daily supplements'),
          subtitle: DariStrings.t('مرور محصولات', 'Browse products'),
          onTap: onSupplements,
          photo: 'assets/stitch/home-care.webp',
          color: const Color(0xFF4C55B5),
          ink: V2.of(context).panel,
          actionColor: const Color(0xFF233B81),
        ),
      if (iron.isNotEmpty)
        _CollectionTile(
          key: const Key('home-iron-collection'),
          title: DariStrings.t('مکمل‌های آهن', 'Iron supplements'),
          subtitle: DariStrings.t('مرور محصولات', 'Browse products'),
          onTap: onIron,
          photo: 'assets/stitch/home-care.webp',
          color: const Color(0xFFFFC9C8),
          ink: V2.of(context).ink,
          actionColor: V2.of(context).action,
          copyEndSpace: 72,
        ),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: V2.gutter,
      child: LayoutBuilder(
        builder: (context, box) {
          final enlarged = MediaQuery.textScalerOf(context).scale(14) > 18;
          final tileWidth = tiles.length == 1
              ? box.maxWidth
              : (box.maxWidth - 10) / 2;
          var titleBand = 0.0, subtitleBand = 0.0;
          if (!enlarged) {
            for (final tile in tiles) {
              final copyWidth = tile.copyEndSpace == null
                  ? tileWidth * .7
                  : tileWidth - tile.copyEndSpace!;
              final titleHeight = homeMeasuredTextHeight(
                context,
                tile.title,
                V2.of(context).text(14, weight: FontWeight.w700, height: 1.25),
                copyWidth,
              );
              final subtitleHeight = homeMeasuredTextHeight(
                context,
                tile.subtitle,
                V2.of(context).text(11, height: 1.25),
                copyWidth,
              );
              if (titleHeight > titleBand) titleBand = titleHeight;
              if (subtitleHeight > subtitleBand) subtitleBand = subtitleHeight;
            }
          }
          return enlarged
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      tiles[i],
                    ],
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: tiles[i].withCopyBands(titleBand, subtitleBand),
                      ),
                    ],
                  ],
                );
        },
      ),
    );
  }
}

class _CollectionTile extends StatelessWidget {
  const _CollectionTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.color,
    required this.ink,
    required this.photo,
    required this.actionColor,
    this.copyEndSpace,
    this.titleBand,
    this.subtitleBand,
    super.key,
  });
  final String title, subtitle;
  final String photo;
  final Color color, ink, actionColor;
  final double? copyEndSpace;
  final VoidCallback onTap;
  final double? titleBand, subtitleBand;

  _CollectionTile withCopyBands(double titleHeight, double subtitleHeight) =>
      _CollectionTile(
        key: key,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
        color: color,
        ink: ink,
        photo: photo,
        actionColor: actionColor,
        copyEndSpace: copyEndSpace,
        titleBand: titleHeight,
        subtitleBand: subtitleHeight,
      );

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, box) {
          final rtl = Directionality.of(context) == TextDirection.rtl;
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: 122 + (scale - 1) * 55),
            child: Stack(
              children: [
                // Both assets contain no text or branded packaging. The entire
                // artwork moves with locale; copy remains live and localized.
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: Transform.flip(
                      flipX: rtl,
                      child: Image.asset(photo, fit: BoxFit.cover),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: SizedBox(
                    width: copyEndSpace == null
                        ? box.maxWidth * .7
                        : box.maxWidth - copyEndSpace!,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: titleBand,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: Text(
                              title,
                              style: V2.text(
                                14,
                                weight: FontWeight.w700,
                                color: ink,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          height: subtitleBand,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: Text(
                              subtitle,
                              style: V2.text(11, color: ink, height: 1.25),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: actionColor,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  DariStrings.t('مشاهده', 'Explore'),
                                  style: V2.text(
                                    11.5,
                                    weight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (copyEndSpace == null ||
                                  box.maxWidth >= 160) ...[
                                const SizedBox(width: 3),
                                const Icon(
                                  StitchSymbols.arrowForward,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class HomeServiceStrip extends StatelessWidget {
  const HomeServiceStrip({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.support = false,
    super.key,
  });
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool support;

  @override
  Widget build(BuildContext context) => Padding(
    padding: V2.gutter,
    child: Material(
      color: support ? const Color(0xFFD3EEFF) : const Color(0xFFC5F2E9),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: V2.of(context).panel.withValues(alpha: .8),
                child: Icon(icon, color: V2.of(context).action, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: V2.text(
                        14,
                        weight: FontWeight.w700,
                        color: V2.of(context).ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: V2.text(
                        11.5,
                        color: V2.of(context).body,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                StitchSymbols.arrowForward,
                size: 20,
                color: V2.of(context).action,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
