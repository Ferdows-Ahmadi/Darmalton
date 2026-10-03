import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/tokens.dart';

/// Lower Home collections use explicit backend categories, never inferred
/// indications, customer age, sales popularity or a medicine's name.
const homeSupplementCategories = {
  'dietary-supplement',
  'nutrition-and-dietary-supplements',
};
const homeIronCategories = {'iron-supplement', 'iron-supplements'};
const homeOtherSupplementCategories = {
  'herbal-and-nutracatical-dietary-suppelments',
  'netritional-and-mineral-suppelment-tonics',
};

bool homeHasCataloguePhoto(Medicine medicine) {
  final displayed = homeCatalogueBaseVariant(medicine) ?? medicine;
  final path = Uri.tryParse(displayed.imageUrl)?.path ?? '';
  return path.isNotEmpty && !path.endsWith('/medicine-fallback.svg');
}

final homeCollectionsProvider = FutureProvider<List<Medicine>>((ref) async {
  final api = ref.watch(apiClientProvider);
  final collections = await Future.wait([
    for (final category in {
      ...homeSupplementCategories,
      ...homeIronCategories,
      ...homeOtherSupplementCategories,
    })
      api.get<Map<String, dynamic>>(
        '/medicines/',
        query: {
          'category': category,
          'ordering': 'name',
          'family_listing': true,
        },
        skipAuthorization: true,
      ),
  ]);
  // These are previews, not an alternate catalogue/import. "See all" keeps
  // the existing paginated category/search route for the entire selection.
  return {
    for (final response in collections)
      for (final row in response.data!['results'] as List)
        (row as Map)['id'] as String: Medicine.fromJson(
          Map<String, dynamic>.from(row),
        ),
  }.values.where(homeHasCataloguePhoto).toList(growable: false);
});

List<Medicine> homeCategoryProducts(
  Iterable<Medicine> products,
  Set<String> categories,
) => products
    .where((m) => categories.contains(m.categorySlug))
    .where(homeHasCataloguePhoto)
    .toList(growable: false);

/// Text-free editorial photos leave clear space on the right in the source.
/// Flip only this background for LTR; the bounded live copy stays at locale start.
class HomeEditorialBanner extends StatelessWidget {
  const HomeEditorialBanner({
    required this.artwork,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });
  final String artwork, title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: V2.gutter,
    child: LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final english = Directionality.of(context) == TextDirection.ltr;
        return Material(
          borderRadius: V2.campaignRadius,
          clipBehavior: Clip.antiAlias,
          color: V2.surface,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxWidth / 2.55),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: Transform.flip(
                        flipX: english,
                        child: Image.asset(
                          artwork,
                          fit: BoxFit.cover,
                          alignment: Alignment.centerLeft,
                          cacheWidth: 1200,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        13,
                        14,
                        0,
                        12,
                      ),
                      child: SizedBox(
                        width: box.maxWidth * (scale > 1.3 ? .49 : .45),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              title,
                              textAlign: TextAlign.start,
                              style: V2.text(
                                17,
                                weight: FontWeight.w700,
                                color: V2.ink,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              subtitle,
                              textAlign: TextAlign.start,
                              style: V2.text(10, color: V2.action, height: 1.4),
                            ),
                            const SizedBox(height: 7),
                            Align(
                              alignment: english
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 40,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: V2.action,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        DariStrings.t('مشاهده همه', 'Explore'),
                                        style: V2.text(
                                          10,
                                          weight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Icon(
                                      Icons.arrow_forward,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
