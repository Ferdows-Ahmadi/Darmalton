import '../catalog/category_directory_design.dart';
import '../../core/strings.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart' show ManufacturerOption;
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/campaign.dart';

class V2CategoryShortcuts extends StatelessWidget {
  const V2CategoryShortcuts({required this.categories, super.key});
  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final bySlug = {for (final category in categories) category.slug: category};
    final prioritized = <Category>[
      for (final slug in [
        'antibiotic',
        'dietary-supplement',
        'personal-care',
        'medical-devices',
        'pain-relief',
        'calcium-channel-blockers-ccbs',
        'baby-care',
      ])
        if (bySlug.containsKey(slug)) bySlug[slug]!,
      ...categories,
    ];
    final seen = <DirectoryGroup>{};
    final shortcuts = [
      for (final category in prioritized)
        if (seen.add(categoryGroup(category.slug)))
          (
            switch (category.slug) {
              'antibiotic' => DirectoryGroup.medicines.label,
              'dietary-supplement' => DirectoryGroup.vitamins.label,
              'calcium-channel-blockers-ccbs' => DirectoryGroup.heart.label,
              'personal-care' => shopperLabel('personal-care'),
              'medical-devices' => shopperLabel('medical-devices'),
              'pain-relief' => DariStrings.t('تسکین درد', 'Pain relief'),
              _ => categoryGroup(category.slug).label,
            },
            categoryGroup(category.slug),
            switch (category.slug) {
              'antibiotic' => '/search?shopper_category=medicines',
              'dietary-supplement' =>
                '/search?shopper_category=vitamins-supplements',
              _ => Uri(
                path: '/search',
                queryParameters: {'category': category.slug},
              ).toString(),
            },
            category.slug,
          ),
    ].take(4).toList();
    if (shortcuts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: V2.gutter,
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
          final columns = (box.maxWidth / (58 * scale)).floor().clamp(
            1,
            shortcuts.length,
          );
          final width = box.maxWidth / columns;
          return Wrap(
            alignment: WrapAlignment.start,
            runSpacing: 7,
            children: [
              for (final shortcut in shortcuts)
                SizedBox(
                  width: width,
                  child: InkWell(
                    onTap: () => context.push(shortcut.$3),
                    borderRadius: V2.cardRadius,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          DirectoryArt(
                            shortcut.$2,
                            size: 59,
                            slug: shortcut.$4,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            shortcut.$1,
                            textAlign: TextAlign.center,
                            style: V2
                                .of(context)
                                .text(
                                  11,
                                  weight: FontWeight.w600,
                                  height: 1.25,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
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
        final name = DariStrings.localized(b.name, b.nameDari, b.namePashto);
        final fallback = Text(
          name.isEmpty ? '–' : name.characters.first.toUpperCase(),
          style: V2.text(
            24,
            weight: FontWeight.w700,
            color: V2.of(context).ink,
          ),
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
                  decoration: BoxDecoration(
                    color: V2
                        .of(context)
                        .adapt(const Color(0xFFF3F2EE), V2.of(context).ice),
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
                  style: V2.text(
                    12,
                    weight: FontWeight.w600,
                    color: V2.of(context).ink,
                  ),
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
                  style: V2.text(
                    14,
                    weight: FontWeight.w600,
                    color: V2.of(context).ink,
                  ),
                ),
                Text(
                  a.displaySummary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V2.text(12, color: V2.of(context).muted),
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
              artwork: 'assets/stitch/home-care.webp',
              ratio: 1.25,
              title: DariStrings.t('مراقبت روزانه', 'Everyday care'),
              cta: DariStrings.t('مشاهده', 'Explore'),
            ),
            onTap: onCatalogue,
          ),
          V2Campaign(
            data: V2CampaignData(
              artwork: 'assets/stitch/home-family.webp',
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
