import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart' show ManufacturerOption;
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/category_identity.dart';
import '../../presentation/v2/campaign.dart';
import '../catalog/home_category_presentation.dart';

class V2CategoryShortcuts extends StatelessWidget {
  const V2CategoryShortcuts({required this.categories, super.key});
  final List<Category> categories;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final visible = <Category>[];
      final shortcutIds = <String>{};
      for (final category in categories.where(homeCategoryHasLocalizedLabel)) {
        // The live catalogue contains two Iron supplement records. Keep their
        // routes in Categories while showing the family only once here.
        final shortcutId = category.slug == 'iron-supplements'
            ? 'iron-supplement'
            : category.slug;
        if (shortcutIds.add(shortcutId)) visible.add(category);
        if (visible.length == 5) break;
      }
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      // Six equal cells occupy the inset viewport exactly, including five gaps.
      final width = (c.maxWidth - 32 - 5 * 4) / 6;
      return SizedBox(
        height: 44 + 30 * scale,
        child: Padding(
          padding: V2.gutter,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.zero,
            itemCount: visible.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 4),
            itemBuilder: (_, i) {
              final item = i == 0 ? null : visible[i - 1];
              final label = item == null
                  ? DariStrings.t('همه', 'More')
                  : homeCategoryLabel(item);
              var labelSize = 10.0;
              if (DariStrings.isEnglish) {
                // Fit the longest complete word; spaces remain the wrap points.
                // Keep the approved cells and vertical rhythm unchanged.
                final inherited = DefaultTextStyle.of(context).style;
                for (final word in label.split(RegExp(r'\s+'))) {
                  final painter = TextPainter(
                    text: TextSpan(
                      text: word,
                      style: inherited.merge(V2.text(10, height: 1.25)),
                    ),
                    textDirection: TextDirection.ltr,
                    textScaler: MediaQuery.textScalerOf(context),
                  )..layout();
                  if (painter.width > width) {
                    final fitted = 10 * (width - .5) / painter.width;
                    if (fitted < labelSize) labelSize = fitted;
                  }
                  painter.dispose();
                }
              }
              return SizedBox(
                width: width,
                child: InkWell(
                  borderRadius: V2.cardRadius,
                  onTap: () => context.push(
                    item == null
                        ? '/categories'
                        : '/search?category=${Uri.encodeQueryComponent(item.id)}',
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: categoryAccent(
                            item?.slug ?? '',
                          ).withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          item == null
                              ? Icons.grid_view
                              : homeCategoryIcon(item.slug),
                          color: categoryAccent(item?.slug ?? ''),
                          size: 22,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: V2.text(labelSize, color: V2.ink, height: 1.25),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

class V2BrandRail extends StatelessWidget {
  const V2BrandRail({required this.brands, super.key});
  final List<ManufacturerOption> brands;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 68 + 42 * MediaQuery.textScalerOf(context).scale(12) / 12,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: V2.gutter,
      itemCount: brands.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) {
        final b = brands[i];
        final name = DariStrings.isEnglish || b.nameDari.isEmpty
            ? b.name
            : b.nameDari;
        final fallback = Text(
          name.isEmpty ? '–' : name.characters.first.toUpperCase(),
          style: V2.text(24, weight: FontWeight.w700, color: V2.ink),
        );
        return SizedBox(
          width: 92,
          child: InkWell(
            borderRadius: V2.cardRadius,
            onTap: () => context.push(
              '/search?manufacturer=${Uri.encodeQueryComponent(b.id)}',
            ),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3F2EE),
                    shape: BoxShape.circle,
                  ),
                  child: b.logoUrl.isEmpty
                      ? fallback
                      : CachedNetworkImage(
                          imageUrl: b.logoUrl,
                          fit: BoxFit.contain,
                          errorWidget: (_, _, _) => fallback,
                        ),
                ),
                const SizedBox(height: 6),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: V2.text(12, weight: FontWeight.w600, color: V2.ink),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class V2ArticleRail extends StatelessWidget {
  const V2ArticleRail({required this.articles, super.key});
  final List<HealthArticle> articles;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 140 + 90 * MediaQuery.textScalerOf(context).scale(14) / 14,
    child: ListView.separated(
      padding: V2.gutter,
      scrollDirection: Axis.horizontal,
      itemCount: articles.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) {
        final a = articles[i];
        return SizedBox(
          width: 230,
          child: InkWell(
            onTap: () => context.push('/health-articles/${a.slug}', extra: a),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: V2.cardRadius,
                  child: CachedNetworkImage(
                    imageUrl: a.imageUrl,
                    height: 124,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => const SizedBox(
                      height: 124,
                      child: Icon(Icons.article_outlined),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  a.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V2.text(14, weight: FontWeight.w600, color: V2.ink),
                ),
                Text(
                  a.displaySummary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V2.text(12, color: V2.muted),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Mixed editorial rhythm collapses to readable full-width artwork at 320/large text.
class V2EditorialPair extends StatelessWidget {
  const V2EditorialPair({
    required this.onCatalogue,
    required this.onSupplements,
    super.key,
  });
  final VoidCallback onCatalogue, onSupplements;
  @override
  Widget build(BuildContext context) => Padding(
    padding: V2.gutter,
    child: LayoutBuilder(
      builder: (context, c) {
        final cards = [
          V2Campaign(
            data: V2CampaignData(
              artwork: 'assets/home/v2/wellness.webp',
              ratio: 1.25,
              title: DariStrings.t('مراقبت روزانه', 'Everyday care'),
              cta: DariStrings.t('مشاهده', 'Explore'),
            ),
            onTap: onCatalogue,
          ),
          V2Campaign(
            data: V2CampaignData(
              artwork: 'assets/home/v2/catalogue.webp',
              ratio: 1.25,
              title: DariStrings.t('مکمل‌های غذایی', 'Daily supplements'),
              cta: DariStrings.t('مشاهده', 'Explore'),
            ),
            onTap: onSupplements,
          ),
        ];
        if (c.maxWidth < 330 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
            children: [cards[0], const SizedBox(height: 12), cards[1]],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        );
      },
    ),
  );
}
