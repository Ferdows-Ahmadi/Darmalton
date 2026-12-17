import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';
import '../../core/strings.dart';
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/tokens.dart';
import '../catalog/home_category_presentation.dart';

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
const homeRailProductLimit = 6;

bool homeHasCataloguePhoto(Medicine medicine) {
  final displayed = homeCatalogueBaseVariant(medicine);
  final path = Uri.tryParse(displayed.retailImage)?.path ?? '';
  return path.isNotEmpty && !path.endsWith('/medicine-fallback.svg');
}

/// Bounded category previews remain retained by the Home provider scope. The
/// existing listing accepts one category, so each shelf uses one real slug.
class HomeCollectionRepository {
  HomeCollectionRepository(this.api);
  final ApiClient api;
  final _previews = <(String, int), Future<List<Medicine>>>{};

  Future<List<Medicine>> category(String slug, {int limit = 10}) =>
      _previews.putIfAbsent((slug, limit), () async {
        try {
          return await _category(slug, limit: limit);
        } catch (_) {
          _previews.remove((slug, limit));
          rethrow;
        }
      });

  Future<List<Medicine>> offers({int limit = homeRailProductLimit}) async {
    final products = <String, Medicine>{};
    var number = 1;
    for (var requests = 0; requests < 3; requests++) {
      final response = await api.get<Map<String, dynamic>>(
        '/medicines/',
        query: {
          'offers': true,
          'family_listing': true,
          'include_variants': false,
          'ordering': 'name',
          'page': number,
        },
        skipAuthorization: true,
      );
      final json = response.data!;
      for (final row in json['results'] as List) {
        final grouped = Medicine.fromJson(
          Map<String, dynamic>.from(row as Map),
        );
        final m = representativeMedicine(grouped);
        if (m.id != grouped.id) continue;
        final q = m.pricing;
        if (q?.isCurrentOffer == true &&
            q!.skuId == m.id &&
            m.currentPrice == q.sellingPrice &&
            m.inStock &&
            !m.prescriptionRequired &&
            (m.retail != null || homeHasCataloguePhoto(m))) {
          products.putIfAbsent(grouped.familyKey, () => m);
        }
      }
      if (products.length >= limit) break;
      final next = Uri.tryParse(json['next'] as String? ?? '');
      final page = int.tryParse(next?.queryParameters['page'] ?? '');
      if (page == null || page <= number) break;
      number = page;
    }
    return products.values.take(limit).toList(growable: false);
  }

  Future<List<Medicine>> _category(String slug, {required int limit}) async {
    final products = <String, Medicine>{};
    var number = 1;
    for (var requests = 0; requests < 3; requests++) {
      final response = await api.get<Map<String, dynamic>>(
        '/medicines/',
        query: {
          'category': slug,
          'ordering': 'name',
          'family_listing': true,
          'include_variants': false,
          'page': number,
        },
        skipAuthorization: true,
      );
      final json = response.data!;
      for (final row in json['results'] as List) {
        final medicine = Medicine.fromJson(
          Map<String, dynamic>.from(row as Map),
        );
        if (!medicine.prescriptionRequired &&
            medicine.categorySlug == slug &&
            (medicine.retail != null || homeHasCataloguePhoto(medicine))) {
          products.putIfAbsent(medicine.familyKey, () => medicine);
        }
      }
      if (products.length >= limit) break;
      // Extract only a forward page number; never visit an arbitrary next URL.
      final next = Uri.tryParse(json['next'] as String? ?? '');
      final page = int.tryParse(next?.queryParameters['page'] ?? '');
      if (page == null || page <= number) break;
      number = page;
    }
    return products.values.take(limit).toList(growable: false);
  }
}

final homeCollectionRepositoryProvider = Provider((ref) {
  ref.watch(pricingRevisionProvider);
  return HomeCollectionRepository(ref.watch(apiClientProvider));
});

final homeCollectionsProvider = FutureProvider<List<Medicine>>((ref) async {
  ref.watch(pricingRevisionProvider);
  final categories = await ref.watch(categoriesProvider.future);
  final available = categories.map((category) => category.slug).toSet();
  final repository = ref.watch(homeCollectionRepositoryProvider);
  Future<List<Medicine>> firstPreview(Set<String> slugs, int limit) async {
    for (final slug in slugs.where(available.contains)) {
      final products = await repository.category(slug, limit: limit);
      if (products.isNotEmpty) return products;
    }
    return [];
  }

  final previews = await Future.wait([
    firstPreview(homeSupplementCategories, homeRailProductLimit),
    firstPreview(homeIronCategories, 1),
  ]);
  return previews.expand((products) => products).toList();
});

/// A photographed collection projection from the same authoritative listing
/// used for the full collection. Fetch only one bounded preview page.
final homeWellnessPreviewProvider =
    FutureProvider.family<List<Medicine>, String>((ref, collection) async {
      ref.watch(pricingRevisionProvider);
      final response = await ref
          .watch(apiClientProvider)
          .get<Map<String, dynamic>>(
            '/medicines/',
            skipAuthorization: true,
            query: {
              'collection': collection,
              'retail_image': true,
              'in_stock': true,
              'family_listing': true,
              'include_variants': false,
              'page_size': 18,
            },
          );
      return [
        for (final row in response.data!['results'] as List)
          Medicine.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    });

class HomeCategoryShelf {
  const HomeCategoryShelf({required this.category, required this.products});
  final Category category;
  final List<Medicine> products;
  String get title => homeCategoryLabel(category);

  String get listingLocation =>
      '/search?category=${Uri.encodeQueryComponent(category.slug)}';
}

/// Real catalogue categories, capped previews and exact filtered destinations.
/// No fabricated popularity/personalization or duplicate general filler shelf.
final homeAdditionalShelvesProvider = FutureProvider<List<HomeCategoryShelf>>((
  ref,
) async {
  ref.watch(pricingRevisionProvider);
  final categories = await ref.watch(categoriesProvider.future);
  final repository = ref.watch(homeCollectionRepositoryProvider);
  final bySlug = {for (final category in categories) category.slug: category};
  Future<HomeCategoryShelf?> categoryShelf(String slug) async {
    final category = bySlug[slug];
    if (category == null) return null;
    final products = await repository.category(slug);
    return products.isEmpty
        ? null
        : HomeCategoryShelf(category: category, products: products);
  }

  final primary = await Future.wait([categoryShelf('dietary-supplement')]);
  // Prefer a real vitamin category only when its photographed preview exists.
  // Otherwise the existing exact iron category supplies a genuine third shelf;
  // no medicines are borrowed from a different category to fill either one.
  final third =
      await categoryShelf('vitamins') ?? await categoryShelf('iron-supplement');
  final secondary = await Future.wait([
    categoryShelf('herbal-and-nutracatical-dietary-suppelments'),
    categoryShelf('nutrition-and-dietary-supplements'),
  ]);
  return [
    ...primary.whereType<HomeCategoryShelf>(),
    ?third,
    ...secondary.whereType<HomeCategoryShelf>(),
  ];
});

/// Count only rendered nonempty medicine shelves. The hero is independent.
class HomeShelfRhythm {
  HomeShelfRhythm({this.shelvesPerBlock = 3})
    : assert(shelvesPerBlock == 3 || shelvesPerBlock == 5);
  final int shelvesPerBlock;
  int _rendered = 0;
  bool addShelf() => ++_rendered % shelvesPerBlock == 0;
}

/// A promotion can refresh the displayed SKU's own quote only.
List<Medicine> homeInlineDiscountProducts(
  Iterable<Medicine> products,
  Iterable<Medicine> verifiedDiscounts,
) {
  final discounts = {
    for (final offer in verifiedDiscounts)
      if (offer.pricing?.isCurrentOffer == true &&
          offer.pricing!.skuId == offer.id &&
          offer.currentPrice == offer.pricing!.sellingPrice &&
          offer.inStock)
        offer.id: offer,
  };
  return [
    for (final product in groupMedicineFamilies(products))
      discounts[homeCatalogueBaseVariant(product).id] ?? product,
  ];
}

List<Medicine> homeFamilyPhotoProducts(Iterable<Medicine> products) {
  return groupMedicineFamilies(products)
      .where((m) {
        final exact = homeCatalogueBaseVariant(m);
        return !exact.prescriptionRequired &&
            exact.canOrder &&
            homeHasCataloguePhoto(exact);
      })
      .toList(growable: false);
}

bool homeOverlaps(Medicine medicine, Iterable<Medicine> others) => others.any(
  (other) =>
      (medicine.familyCode.isNotEmpty &&
          medicine.familyCode == other.familyCode) ||
      medicine.variants.any(
        (variant) => other.variants.any((v) => variant.id == v.id),
      ),
);

/// Put genuine alternatives first while retaining deterministic catalogue
/// order inside each group. Promotions are never removed from a general shelf.
List<Medicine> homeVaryLeadingProducts(
  Iterable<Medicine> products, {
  Iterable<Medicine> awayFrom = const [],
  bool categoryVariety = false,
}) {
  final rows = homeFamilyPhotoProducts(products);
  final avoid = awayFrom.toList(growable: false);
  final alternatives = rows.where((m) => !homeOverlaps(m, avoid)).toList();
  final repeated = rows.where((m) => homeOverlaps(m, avoid));
  if (!categoryVariety || alternatives.length < 3) {
    return [...alternatives, ...repeated];
  }
  final categories = <String>{};
  final leading = <Medicine>[];
  for (final row in alternatives) {
    if (categories.add(row.categorySlug)) leading.add(row);
    if (leading.length == 3) break;
  }
  final leadingIds = leading.map((m) => m.id).toSet();
  return [
    ...leading,
    ...alternatives.where((m) => !leadingIds.contains(m.id)),
    ...repeated,
  ];
}

/// Category shelves never combine unsupported category unions. Discovery uses
/// the retained catalogue order, appending recent/collection entries so routine
/// updates do not move already visible products to a different logical index.
class HomeRailSelection {
  HomeRailSelection({
    required Iterable<Medicine> products,
    required Iterable<Medicine> collections,
    Iterable<Medicine> recent = const [],
    Iterable<Medicine> promoted = const [],
    Iterable<Medicine> inlineDiscounts = const [],
  }) {
    featured = homeInlineDiscountProducts(
      homeVaryLeadingProducts(
        products,
        awayFrom: promoted,
        categoryVariety: promoted.isNotEmpty,
      ),
      inlineDiscounts,
    ).take(homeRailProductLimit).toList();
    for (final slug in homeSupplementCategories) {
      final eligible = homeCategoryProducts(collections, {slug});
      if (eligible.isEmpty) continue;
      supplementCategory = slug;
      supplements = homeInlineDiscountProducts(
        homeFamilyPhotoProducts(eligible),
        inlineDiscounts,
      ).take(homeRailProductLimit).toList();
      break;
    }
    final excluded = [...featured, ...supplements];
    discovery = homeInlineDiscountProducts(
      homeFamilyPhotoProducts([...products, ...recent, ...collections])
          .where((m) => !homeOverlaps(m, excluded))
          .where((m) => !homeSupplementCategories.contains(m.categorySlug)),
      inlineDiscounts,
    ).take(homeRailProductLimit).toList();
  }
  late final List<Medicine> featured, discovery;
  List<Medicine> supplements = const [];
  String? supplementCategory;
  String? get supplementListingLocation => supplementCategory == null
      ? null
      : '/search?category=${Uri.encodeQueryComponent(supplementCategory!)}';
}

bool homeBroadRailPreviewsReady(Iterable<Medicine> products) {
  final shelves = HomeRailSelection(products: products, collections: const []);
  return shelves.featured.length == homeRailProductLimit &&
      shelves.discovery.length == homeRailProductLimit;
}

List<Medicine> homeCategoryProducts(
  Iterable<Medicine> products,
  Set<String> categories,
) => products
    .where((m) => categories.contains(m.categorySlug))
    .where((m) => m.retail != null || homeHasCataloguePhoto(m))
    .toList(growable: false);

double homeMeasuredTextHeight(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width);
  final height = painter.height;
  painter.dispose();
  return height;
}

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
        final copyWidth = box.maxWidth * (scale > 1.3 ? .49 : .45);
        final titleHeight = homeMeasuredTextHeight(
          context,
          title,
          V2.of(context).text(17, weight: FontWeight.w700, height: 1.25),
          copyWidth,
        );
        final subtitleHeight = homeMeasuredTextHeight(
          context,
          subtitle,
          V2.of(context).text(12, height: 1.4),
          copyWidth,
        );
        final ctaHeight = math.max(
          40.0,
          homeMeasuredTextHeight(
                context,
                DariStrings.t('مشاهده همه', 'Explore'),
                V2.of(context).text(12, weight: FontWeight.w700),
                copyWidth - 39,
              ) +
              10,
        );
        final bannerHeight = math.max(
          box.maxWidth / 2.55,
          titleHeight + 5 + subtitleHeight + 7 + ctaHeight + 26,
        );
        return Material(
          borderRadius: V2.campaignRadius,
          clipBehavior: Clip.antiAlias,
          color: V2.of(context).surface,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: bannerHeight,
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
                        width: copyWidth,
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
                                color: V2.of(context).ink,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              subtitle,
                              textAlign: TextAlign.start,
                              style: V2.text(
                                12,
                                color: V2.of(context).action,
                                height: 1.4,
                              ),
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
                                          12,
                                          weight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Icon(
                                      StitchSymbols.arrowForward,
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
