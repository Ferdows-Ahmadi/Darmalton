import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';
import '../../presentation/v2/product_card.dart';
import 'home_composition.dart';
import 'home_sections.dart';

/// Validated presentation of the backend's exact-SKU promotion quote.
/// This is never a source of authoritative selling prices.
class VerifiedHomeOffer {
  VerifiedHomeOffer._({
    required this.exactSku,
    required this.promotionId,
    required this.priceQuoteId,
    required this.originalPrice,
    required this.sellingPrice,
    required this.discountPercent,
    required this.validFrom,
    required this.validUntil,
  });

  /// Reject incomplete/stale offers and family-level or mismatched price claims.
  /// Monetary comparison uses integer minor units, never floating-point money.
  /// Displayed integer percentages round down from final rounded prices,
  /// matching the implemented backend contract; inconsistent claims are hidden.
  static VerifiedHomeOffer? tryCreate({
    required Medicine exactSku,
    required String skuId,
    required String promotionId,
    required String priceQuoteId,
    required String originalPrice,
    required String sellingPrice,
    required String currencyCode,
    required int discountPercent,
    required bool eligible,
    required DateTime validFrom,
    required DateTime validUntil,
    required DateTime evaluatedAt,
  }) {
    final original = _minorUnits(originalPrice);
    final selling = _minorUnits(sellingPrice);
    final liveSelling = _minorUnits(exactSku.price);
    final imagePath = Uri.tryParse(exactSku.retailImage)?.path ?? '';
    if (!eligible ||
        currencyCode != 'AFN' ||
        promotionId.trim().isEmpty ||
        priceQuoteId.trim().isEmpty ||
        skuId != exactSku.id ||
        exactSku.sku.isEmpty ||
        exactSku.familyVariants.isNotEmpty ||
        !exactSku.inStock ||
        (exactSku.retail == null &&
            (imagePath.isEmpty ||
                imagePath.endsWith('/static/medicine-fallback.svg'))) ||
        original == null ||
        selling == null ||
        selling <= BigInt.zero ||
        original <= selling ||
        liveSelling != selling ||
        discountPercent < 1 ||
        discountPercent > 99 ||
        ((original - selling) * BigInt.from(100)) ~/ original !=
            BigInt.from(discountPercent) ||
        !validFrom.isUtc ||
        !validUntil.isUtc ||
        !validUntil.isAfter(validFrom) ||
        evaluatedAt.isBefore(validFrom) ||
        !evaluatedAt.isBefore(validUntil)) {
      return null;
    }
    return VerifiedHomeOffer._(
      exactSku: exactSku,
      promotionId: promotionId,
      priceQuoteId: priceQuoteId,
      originalPrice: originalPrice,
      sellingPrice: sellingPrice,
      discountPercent: discountPercent,
      validFrom: validFrom,
      validUntil: validUntil,
    );
  }

  final Medicine exactSku;
  final String promotionId, priceQuoteId, originalPrice, sellingPrice;
  final int discountPercent;
  final DateTime validFrom, validUntil;

  bool isValidAt(DateTime now) =>
      !now.isBefore(validFrom) && now.isBefore(validUntil);

  static VerifiedHomeOffer? fromMedicine(Medicine medicine) {
    final quote = medicine.pricing;
    if (quote?.isCurrentOffer != true ||
        quote!.skuId != medicine.id ||
        medicine.currentPrice != quote.sellingPrice) {
      return null;
    }
    return tryCreate(
      exactSku: medicine,
      skuId: quote.skuId,
      promotionId: quote.promotionId!,
      priceQuoteId: quote.pricingVersion,
      originalPrice: quote.regularPrice!,
      sellingPrice: quote.sellingPrice!,
      currencyCode: quote.currencyCode,
      discountPercent: quote.discountPercent,
      eligible: quote.eligible,
      validFrom: quote.startsAt!,
      validUntil: quote.quoteExpiresAt!.isBefore(quote.endsAt!)
          ? quote.quoteExpiresAt!
          : quote.endsAt!,
      evaluatedAt: quote.serverTimeNow,
    );
  }

  static BigInt? _minorUnits(String? amount) {
    if (amount == null) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(amount.trim());
    if (match == null) return null;
    return BigInt.parse(match[1]!) * BigInt.from(100) +
        BigInt.parse((match[2] ?? '').padRight(2, '0'));
  }
}

final homeOffersProvider = FutureProvider<List<Medicine>>((ref) async {
  ref.watch(pricingRevisionProvider);
  if (ref.watch(offlineProvider)) return const [];
  return ref.watch(homeCollectionRepositoryProvider).offers();
});

/// Real offers use the shared medicine cards, exact-SKU actions and terminal
/// filtered listing. Unverified or offline cached promotions occupy no space.
class HomeOffersSection extends StatelessWidget {
  const HomeOffersSection({
    required this.offers,
    required this.onOpenSku,
    this.onSeeAll,
    this.live = false,
    this.now,
    super.key,
  });
  final List<VerifiedHomeOffer?> offers;
  final ValueChanged<Medicine> onOpenSku;
  final VoidCallback? onSeeAll;
  final bool live;
  final DateTime? now;
  @override
  Widget build(BuildContext context) {
    final at = now ?? DateTime.now().toUtc();
    final valid = live
        ? offers
              .whereType<VerifiedHomeOffer>()
              .where(
                (o) => o.exactSku.pricing != null
                    ? o.exactSku.pricing!.isCurrentOffer
                    : o.isValidAt(at),
              )
              .toList()
        : <VerifiedHomeOffer>[];
    final products = groupMedicineFamilies(valid.map((o) => o.exactSku));
    if (products.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            child: HomeDiscoveryHeading(
              DariStrings.t('تخفیف‌ها', 'Offers'),
              onAll: onSeeAll,
            ),
          ),
        ),
        const SizedBox(height: 3),
        V2ProductRail(
          key: const PageStorageKey('home-collection-offers'),
          items: products,
          live: live,

          presentation: ProductCardPresentation.homeDiscovery,
        ),
      ],
    );
  }
}
