import 'strings.dart';
import 'pricing.dart';
export 'pricing.dart';

class User {
  const User({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.role,
    this.preferredLanguage = 'fa',
    this.phone,
    this.avatarRevision,
    this.emailVerified = false,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as String,
    email: json['email'] as String,
    firstName: json['first_name'] as String? ?? '',
    lastName: json['last_name'] as String? ?? '',
    role: json['role'] as String? ?? 'CUSTOMER',
    preferredLanguage:
        const {'en', 'fa', 'ps'}.contains(json['preferred_language'])
        ? json['preferred_language'] as String
        : 'fa',
    emailVerified: json['email_verified_at'] != null,
    phone: json['phone'] as String?,
    avatarRevision: json['avatar_revision'] as String?,
  );

  final String id;
  final String email;
  final String firstName;
  final String lastName;
  final String role;
  final String preferredLanguage;
  final String? phone;
  final String? avatarRevision;
  final bool emailVerified;

  String get displayName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? email : name;
  }
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.nameDari,
    this.namePashto = '',
    required this.slug,
    this.imageUrl = '',
    this.displayOrder = 0,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    name: json['name'] as String,
    nameDari: json['name_dari'] as String? ?? '',
    namePashto: json['name_pashto'] as String? ?? '',
    slug: json['slug'] as String,
    imageUrl: json['image_url'] as String? ?? '',
    displayOrder: json['display_order'] as int? ?? 0,
  );

  final String id;
  final String name;
  final String nameDari;
  final String namePashto;
  final String slug;
  final String imageUrl;
  final int displayOrder;

  String get displayName => DariStrings.localized(name, nameDari, namePashto);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'name_dari': nameDari,
    'name_pashto': namePashto,
    'slug': slug,
    'image_url': imageUrl,
    'display_order': displayOrder,
  };
}

class PromotionalBanner {
  const PromotionalBanner({
    required this.id,
    required this.title,
    required this.titleDari,
    this.titlePashto = '',
    required this.imageUrl,
    required this.altText,
    required this.altTextDari,
    this.altTextPashto = '',
    required this.actionUrl,
    required this.displayOrder,
  });

  factory PromotionalBanner.fromJson(Map<String, dynamic> json) =>
      PromotionalBanner(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        titleDari: json['title_dari'] as String? ?? '',
        titlePashto: json['title_pashto'] as String? ?? '',
        imageUrl: switch (json['mobile_image_url']) {
          final String url when url.trim().isNotEmpty => url.trim(),
          _ => json['image_url'] as String? ?? '',
        },
        altText: json['alt_text'] as String? ?? '',
        altTextDari: json['alt_text_dari'] as String? ?? '',
        altTextPashto: json['alt_text_pashto'] as String? ?? '',
        actionUrl: json['action_url'] as String? ?? '',
        displayOrder: json['display_order'] as int? ?? 0,
      );

  final String id;
  final String title;
  final String titleDari;
  final String titlePashto;
  final String imageUrl;
  final String altText;
  final String altTextDari;
  final String altTextPashto;
  final String actionUrl;
  final int displayOrder;

  PromotionalBanner copyWith({String? imageUrl}) => PromotionalBanner(
    id: id,
    title: title,
    titleDari: titleDari,
    titlePashto: titlePashto,
    imageUrl: imageUrl ?? this.imageUrl,
    altText: altText,
    altTextDari: altTextDari,
    altTextPashto: altTextPashto,
    actionUrl: actionUrl,
    displayOrder: displayOrder,
  );

  String get semanticLabel {
    if (DariStrings.isPashto) {
      return altTextPashto.isNotEmpty
          ? altTextPashto
          : DariStrings.localized(title, titleDari, titlePashto);
    }
    if (DariStrings.isEnglish) {
      return altText.isNotEmpty ? altText : title;
    }
    return altTextDari.isNotEmpty ? altTextDari : titleDari;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'title_dari': titleDari,
    'title_pashto': titlePashto,
    'image_url': imageUrl,
    'alt_text': altText,
    'alt_text_dari': altTextDari,
    'alt_text_pashto': altTextPashto,
    'action_url': actionUrl,
    'display_order': displayOrder,
  };
}

List<PromotionalBanner> normalizePromotionalBanners(
  Iterable<PromotionalBanner> banners,
) {
  final result = banners.where((item) => item.imageUrl.isNotEmpty).toList()
    ..sort((left, right) {
      final byOrder = left.displayOrder.compareTo(right.displayOrder);
      return byOrder != 0 ? byOrder : left.id.compareTo(right.id);
    });
  return result.take(10).toList(growable: false);
}

class HealthArticle {
  const HealthArticle({
    required this.id,
    required this.slug,
    required this.title,
    required this.titleDari,
    this.titlePashto = '',
    required this.summary,
    required this.summaryDari,
    this.summaryPashto = '',
    required this.body,
    required this.bodyDari,
    this.bodyPashto = '',
    required this.imageUrl,
    required this.altText,
    required this.altTextDari,
    this.altTextPashto = '',
    required this.authorSource,
    required this.displayOrder,
  });
  factory HealthArticle.fromJson(Map<String, dynamic> json) => HealthArticle(
    id: json['id'] as String,
    slug: json['slug'] as String? ?? '',
    title: json['title'] as String? ?? '',
    titleDari: json['title_dari'] as String? ?? '',
    titlePashto: json['title_pashto'] as String? ?? '',
    summary: json['summary'] as String? ?? '',
    summaryDari: json['summary_dari'] as String? ?? '',
    summaryPashto: json['summary_pashto'] as String? ?? '',
    body: json['body'] as String? ?? '',
    bodyDari: json['body_dari'] as String? ?? '',
    bodyPashto: json['body_pashto'] as String? ?? '',
    imageUrl: json['image_url'] as String? ?? '',
    altText: json['alt_text'] as String? ?? '',
    altTextDari: json['alt_text_dari'] as String? ?? '',
    altTextPashto: json['alt_text_pashto'] as String? ?? '',
    authorSource: json['author_source'] as String? ?? '',
    displayOrder: json['display_order'] as int? ?? 0,
  );
  final String id,
      slug,
      title,
      titleDari,
      titlePashto,
      summary,
      summaryDari,
      summaryPashto,
      body,
      bodyDari,
      bodyPashto,
      imageUrl,
      altText,
      altTextDari,
      altTextPashto,
      authorSource;
  final int displayOrder;
  String get displayTitle =>
      DariStrings.localized(title, titleDari, titlePashto);
  String get displaySummary =>
      DariStrings.localized(summary, summaryDari, summaryPashto);
  String get displayBody => DariStrings.localized(body, bodyDari, bodyPashto);
  String get semanticLabel => DariStrings.isPashto
      ? (altTextPashto.isNotEmpty ? altTextPashto : displayTitle)
      : DariStrings.isEnglish && altText.isNotEmpty
      ? altText
      : (altTextDari.isNotEmpty ? altTextDari : displayTitle);
  Map<String, dynamic> toJson() => {
    'id': id,
    'slug': slug,
    'title': title,
    'title_dari': titleDari,
    'title_pashto': titlePashto,
    'summary': summary,
    'summary_dari': summaryDari,
    'summary_pashto': summaryPashto,
    'body': body,
    'body_dari': bodyDari,
    'body_pashto': bodyPashto,
    'image_url': imageUrl,
    'alt_text': altText,
    'alt_text_dari': altTextDari,
    'alt_text_pashto': altTextPashto,
    'author_source': authorSource,
    'display_order': displayOrder,
  };
}

List<HealthArticle> normalizeHealthArticles(Iterable<HealthArticle> articles) {
  final rows =
      articles
          .where(
            (item) =>
                item.displayTitle.isNotEmpty && item.displayBody.isNotEmpty,
          )
          .toList()
        ..sort((left, right) {
          final order = left.displayOrder.compareTo(right.displayOrder);
          return order != 0 ? order : left.id.compareTo(right.id);
        });
  return rows.take(12).toList(growable: false);
}

class MedicineRetail {
  const MedicineRetail(
    this.name,
    this.strength,
    this.pack,
    this.imageUrl,
    this.relatedSkus, [
    this.ingredients = const [],
    this.thumbnailUrl,
    this.detailImageUrl,
    this.form = const {},
    this.variantLabel = const {},
    this.generic = const {},
    this.description,
    this.use,
    this.storage,
    this.galleryUrls = const [],
  ]);
  final Map<String, String> name, strength, pack;
  final String? imageUrl, thumbnailUrl, detailImageUrl;
  final Map<String, String> form, variantLabel, generic;
  final Map<String, String>? description, use, storage;
  final List<String> relatedSkus, ingredients;
  final List<String> galleryUrls;

  factory MedicineRetail.fromJson(Map<String, dynamic> json) {
    Map<String, String> localized(String field) =>
        Map<String, String>.from(json[field] as Map? ?? const {});
    const rejectedKinds = {'fallback', 'owner-directed prelaunch pack artwork'};
    // Older cached projections omitted image_kind. Reject the two withdrawn
    // revisions by source checksum; a future sourced replacement is unaffected.
    const withdrawnRevisions = {
      '1f067b15ccf829c237ba5518a60d1aee1152937b0145f91e6aadcb4da723ed90',
      '814936d0da3cf38bfd193d517332089664873a44636f242a99bd33a77fdc6ecd',
    };
    final unavailable =
        rejectedKinds.contains(json['image_kind']) ||
        ['thumbnail_url', 'image_url', 'detail_image_url'].any((k) {
          final value = json[k];
          return value is String &&
              value.contains('?') &&
              withdrawnRevisions.contains(
                Uri.tryParse(value)?.queryParameters['v'],
              );
        });
    return MedicineRetail(
      localized('name'),
      localized('strength'),
      localized('pack'),
      unavailable ? null : json['image_url'] as String?,
      List<String>.from(json['related_skus'] as List? ?? const []),
      List<String>.from(
        (json['source_detail'] as Map?)?['ingredients'] as List? ?? const [],
      ),
      unavailable ? null : json['thumbnail_url'] as String?,
      unavailable ? null : json['detail_image_url'] as String?,
      localized('form'),
      localized('variant_label'),
      localized('generic_name'),
      json.containsKey('description') ? localized('description') : null,
      json.containsKey('use') ? localized('use') : null,
      json.containsKey('storage') ? localized('storage') : null,
      unavailable
          ? const []
          : List<String>.from(json['gallery_urls'] as List? ?? const []),
    );
  }

  String display(Map<String, String> values) =>
      label(values, DariStrings.languageCode);
  Map<String, dynamic> toJson() => {
    'name': name,
    'strength': strength,
    'pack': pack,
    'image_url': imageUrl,
    'thumbnail_url': thumbnailUrl,
    'detail_image_url': detailImageUrl,
    'form': form,
    'variant_label': variantLabel,
    'generic_name': generic,
    if (description != null) 'description': description,
    if (use != null) 'use': use,
    if (storage != null) 'storage': storage,
    'related_skus': relatedSkus,
    if (galleryUrls.isNotEmpty) 'gallery_urls': galleryUrls,
    if (ingredients.isNotEmpty) 'source_detail': {'ingredients': ingredients},
  };

  String label(Map<String, String> field, String language) =>
      field[language]?.trim().isNotEmpty == true
      ? field[language]!.trim()
      : field['en']?.trim() ?? '';
}

class Medicine {
  const Medicine({
    required this.id,
    required this.brandName,
    required this.brandNameDari,
    required this.genericName,
    required this.strength,
    required this.dosageForm,
    required this.dosageFormDari,
    required this.packSize,
    required this.categoryName,
    required this.categoryNameDari,
    required this.manufacturer,
    required this.description,
    required this.descriptionDari,
    required this.imageUrl,
    required this.prescriptionRequired,
    required this.availableQuantity,
    this.pharmacyInStock = false,
    this.lastKnownPrice,
    this.lastKnownAt,
    this.wasDraftEligible = false,
    required this.price,
    this.sku = '',
    this.manufacturerDari = '',
    this.genericNameDari = '',
    this.manufacturerPashto = '',
    this.dosageFormPashto = '',
    this.categoryNamePashto = '',
    this.descriptionPashto = '',
    this.genericNamePashto = '',
    this.brandNamePashto = '',
    this.categorySlug = '',
    this.categoryId = '',
    this.shopperCategory = '',
    this.storageInstructions = '',
    this.imageUrls = const [],
    this.familyCode = '',
    this.familyVariants = const [],
    this.retail,
    this.dispensingStatus,
    this.pricing,
  });

  factory Medicine.fromJson(Map<String, dynamic> json) {
    final pricing = PriceQuote.tryParse(
      json['pricing'],
      json['id'] as String,
      json['price'] as String?,
    );
    return Medicine(
      id: json['id'] as String,
      brandName: json['brand_name'] as String,
      brandNamePashto: json['brand_name_pashto'] as String? ?? '',
      genericNamePashto: json['generic_name_pashto'] as String? ?? '',
      descriptionPashto: json['description_pashto'] as String? ?? '',
      categoryNamePashto:
          (json['category'] as Map<String, dynamic>?)?['name_pashto']
              as String? ??
          '',
      dosageFormPashto:
          (json['dosage_form'] as Map<String, dynamic>?)?['name_pashto']
              as String? ??
          '',
      manufacturerPashto:
          (json['manufacturer'] as Map<String, dynamic>?)?['name_pashto']
              as String? ??
          '',
      brandNameDari: json['brand_name_dari'] as String? ?? '',
      genericName: json['generic_name'] as String? ?? '',
      genericNameDari: json['generic_name_dari'] as String? ?? '',
      strength: json['strength'] as String? ?? '',
      dosageForm:
          (json['dosage_form'] as Map<String, dynamic>?)?['name'] as String? ??
          '',
      dosageFormDari:
          (json['dosage_form'] as Map<String, dynamic>?)?['name_dari']
              as String? ??
          '',
      packSize: json['pack_size'] as String? ?? '',
      categoryName:
          (json['category'] as Map<String, dynamic>?)?['name'] as String? ?? '',
      categoryNameDari:
          (json['category'] as Map<String, dynamic>?)?['name_dari']
              as String? ??
          '',
      manufacturer:
          (json['manufacturer'] as Map<String, dynamic>?)?['name'] as String? ??
          '',
      manufacturerDari:
          (json['manufacturer'] as Map<String, dynamic>?)?['name_dari']
              as String? ??
          '',
      description: json['description'] as String? ?? '',
      descriptionDari: json['description_dari'] as String? ?? '',
      imageUrl: json['image_url'] as String? ?? '',
      prescriptionRequired: json['prescription_required'] as bool? ?? false,
      availableQuantity: json['available_quantity'] as int? ?? 0,
      pharmacyInStock: json['pharmacy_in_stock'] == true,
      lastKnownPrice: _savedPrice(json),
      lastKnownAt: DateTime.tryParse(
        json['_price_seen_at'] as String? ?? '',
      )?.toUtc(),
      wasDraftEligible: json['_draft_eligible'] == true,
      price: json['pricing'] != null && pricing == null
          ? null
          : json['price'] as String?,
      pricing: pricing,
      sku: json['sku'] as String? ?? '',
      categoryId: (json['category'] as Map?)?['id']?.toString() ?? '',
      shopperCategory: json['shopper_category'] as String? ?? '',
      categorySlug:
          (json['category'] as Map<String, dynamic>?)?['slug'] as String? ?? '',
      storageInstructions: json['storage_instructions'] as String? ?? '',
      imageUrls: (json['images'] as List? ?? const [])
          .map((image) => (image as Map)['image_url'] as String? ?? '')
          .where((url) => url.isNotEmpty)
          .toList(growable: false),
      retail: json['retail'] is Map<String, dynamic>
          ? MedicineRetail.fromJson(json['retail'] as Map<String, dynamic>)
          : null,
      dispensingStatus: json['dispensing_status'] as String?,
      familyCode: json['family_code'] as String? ?? '',
      familyVariants: (json['family_variants'] as List? ?? const [])
          .map((v) => Medicine.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'brand_name': brandName,
    'brand_name_dari': brandNameDari,
    'brand_name_pashto': brandNamePashto,
    'generic_name': genericName,
    'generic_name_dari': genericNameDari,
    'generic_name_pashto': genericNamePashto,
    'strength': strength,
    'dosage_form': {
      'name': dosageForm,
      'name_dari': dosageFormDari,
      'name_pashto': dosageFormPashto,
    },
    'pack_size': packSize,
    'category': {
      'name': categoryName,
      'name_dari': categoryNameDari,
      'name_pashto': categoryNamePashto,
      'slug': categorySlug,
      'id': categoryId,
    },
    'manufacturer': {
      'name': manufacturer,
      'name_dari': manufacturerDari,
      'name_pashto': manufacturerPashto,
    },
    'shopper_category': shopperCategory,
    'description': description,
    'description_dari': descriptionDari,
    'description_pashto': descriptionPashto,
    'image_url': imageUrl,
    'prescription_required': prescriptionRequired,
    'available_quantity': availableQuantity,
    if (pharmacyInStock) 'pharmacy_in_stock': true,
    if (lastKnownPrice != null) '_last_price': lastKnownPrice,
    if (lastKnownAt != null) '_price_seen_at': lastKnownAt!.toIso8601String(),
    if (wasDraftEligible) '_draft_eligible': true,
    'price': price,
    'pricing': pricing?.toJson(),
    'sku': sku,
    'storage_instructions': storageInstructions,
    'images': imageUrls.map((url) => {'image_url': url}).toList(),
    if (retail != null) 'retail': retail!.toJson(),
    if (dispensingStatus != null) 'dispensing_status': dispensingStatus,
    'family_code': familyCode,
    'family_variants': familyVariants.map((v) => v.toJson()).toList(),
  };

  static String? _savedPrice(Map<String, dynamic> data) {
    final price = data['_last_price'];
    final seen = data['_price_seen_at'];
    if (price is! String ||
        seen is! String ||
        DateTime.tryParse(seen) == null) {
      return null;
    }
    return (PriceQuote.moneyMinor(price) ?? BigInt.zero) > BigInt.zero
        ? price
        : null;
  }

  // A cached selling amount is a historical display hint, never a price quote,
  // physical availability, promotion, inventory count or permission to sell.
  Map<String, dynamic> toCacheJson() {
    final saved = currentPrice ?? lastKnownPrice;
    final when = currentPrice == null
        ? lastKnownAt
        : pricing?.serverTime ?? DateTime.now().toUtc();
    return {
      ...toJson(),
      'available_quantity': 0,
      'pharmacy_in_stock': false,
      'price': null,
      'pricing': null,
      '_last_price': saved,
      '_price_seen_at': when?.toIso8601String(),
      '_draft_eligible': canDraftOffline,
      'family_variants': familyVariants.map((v) => v.toCacheJson()).toList(),
    };
  }

  final String? lastKnownPrice;
  final DateTime? lastKnownAt;
  final bool wasDraftEligible;
  bool get canDraftOffline =>
      dispensingStatus == 'non_prescription' &&
      !prescriptionRequired &&
      (inStock || (wasDraftEligible && lastKnownPrice != null));

  final String id;
  final String brandName;
  final String brandNameDari;
  final String genericName;
  final String strength;
  final String dosageForm;
  final String dosageFormDari;
  final String packSize;
  final String categoryName;
  final String categoryNameDari;
  final String manufacturer;
  final String description;
  final String descriptionDari;
  final String imageUrl;
  final bool prescriptionRequired;
  final int availableQuantity;
  // A live local availability report never grants a cart quantity or a price.
  final bool pharmacyInStock;
  final String? price;
  final PriceQuote? pricing;
  String? get currentPrice =>
      pricing == null ||
          (pricing!.isFresh && (!pricing!.eligible || pricing!.isCurrentOffer))
      ? price
      : null;
  final String sku;
  final String categorySlug;
  final String categoryId, shopperCategory;
  final String storageInstructions;
  final List<String> imageUrls;
  final MedicineRetail? retail;
  final String? dispensingStatus;
  String get retailImage => retail == null
      ? imageUrl
      : (retail!.thumbnailUrl ?? retail!.imageUrl ?? '');
  String get detailImage => retail == null
      ? imageUrl
      : (retail!.detailImageUrl ?? retail!.imageUrl ?? '');
  String? get retailPackSummary {
    final item = retail;
    if (item == null) return null;
    final language = DariStrings.languageCode;
    return [
      item.label(item.strength, language),
      item.label(item.pack, language),
    ].where((value) => value.isNotEmpty).join(' · ');
  }

  bool get needsDispensingReview => dispensingStatus == null
      ? retail != null
      : !const {'prescription', 'non_prescription'}.contains(dispensingStatus);
  bool get canOrder => !needsDispensingReview;
  bool get requiresPrescriptionForPurchase =>
      prescriptionRequired || dispensingStatus == 'prescription';

  bool get isReviewShowcase =>
      const bool.fromEnvironment('DARMALTON_EMULATOR_REVIEW') &&
      sku.startsWith('REVIEW-SHOWCASE-');
  final String familyCode;
  final String brandNamePashto;
  final String genericNamePashto;
  final String descriptionPashto;
  final String categoryNamePashto;
  final String dosageFormPashto;
  final String manufacturerPashto;
  final String manufacturerDari, genericNameDari;
  String get displayManufacturer =>
      DariStrings.localized(manufacturer, manufacturerDari, manufacturerPashto);
  String get displayGenericName =>
      retail != null && retail!.display(retail!.generic).isNotEmpty
      ? retail!.display(retail!.generic)
      : DariStrings.localized(genericName, genericNameDari, genericNamePashto);
  final List<Medicine> familyVariants;
  List<Medicine> get variants =>
      familyVariants.isEmpty ? [this] : familyVariants;
  String get familyKey => familyCode.isEmpty ? 'sku:$id' : 'family:$familyCode';

  bool get inStock => availableQuantity > 0 && currentPrice != null;
  String get displayName {
    final labels = retail;
    final name = labels?.label(labels.name, DariStrings.languageCode) ?? '';
    if (name.isNotEmpty) return name;
    return DariStrings.localized(brandName, brandNameDari, brandNamePashto);
  }

  String get displayDescription => retail?.description != null
      ? retail!.display(retail!.description!)
      : DariStrings.localized(description, descriptionDari, descriptionPashto);
  String get displayDosageForm =>
      retail != null && retail!.display(retail!.form).isNotEmpty
      ? retail!.display(retail!.form)
      : DariStrings.localized(dosageForm, dosageFormDari, dosageFormPashto);
  String get displayCategory =>
      DariStrings.localized(categoryName, categoryNameDari, categoryNamePashto);
}

int compareMedicineSku(Medicine a, Medicine b) {
  final bySku = a.sku.compareTo(b.sku);
  return bySku == 0 ? a.id.compareTo(b.id) : bySku;
}

/// Retained grouped payloads identify the representative by ID. Historical
/// synthetic parents have no selectable ID, so use the same stable SKU order.
Medicine representativeMedicine(Medicine row) {
  if (row.familyVariants.isEmpty) return row;
  return row.familyVariants.where((v) => v.id == row.id).firstOrNull ??
      row.familyVariants.reduce(
        (a, b) => compareMedicineSku(a, b) <= 0 ? a : b,
      );
}

/// Keep the backend's family order. Older flat caches and saved SKU lists
/// use the same representative rule within their own eligible rows.
List<Medicine> groupMedicineFamilies(Iterable<Medicine> rows) {
  final membership = <String, String>{
    for (final row in rows)
      for (final member in row.familyVariants) member.id: row.familyKey,
  };
  final groups = <String, List<Medicine>>{};
  for (final row in rows) {
    final key = membership[row.id] ?? row.familyKey;
    groups.putIfAbsent(key, () => []).add(row);
  }
  return groups.values.map((group) {
    if (group.length == 1) return group.single;
    final representative = group
        .map(representativeMedicine)
        .reduce((a, b) => compareMedicineSku(a, b) <= 0 ? a : b);
    final members = {
      for (final row in group)
        for (final m in row.variants) m.id: m,
      representative.id: representative,
    };
    return Medicine.fromJson({
      ...representative.toJson(),
      'family_code': group
          .firstWhere(
            (m) => m.familyCode.isNotEmpty,
            orElse: () => representative,
          )
          .familyCode,
      'family_variants': [
        for (final m in (members.values.toList()..sort(compareMedicineSku)))
          {...m.toJson(), 'family_variants': []},
      ],
    });
  }).toList();
}

class CartAuthorization {
  const CartAuthorization(
    this.status,
    this.limit,
    this.remaining,
    this.expiresAt,
  );
  factory CartAuthorization.fromJson(Map<String, dynamic> j) =>
      CartAuthorization(
        j['status'] as String? ?? '',
        j['max_quantity'] as int? ?? 0,
        j['remaining_quantity'] as int? ?? 0,
        DateTime.tryParse(j['expires_at'] as String? ?? ''),
      );
  final String status;
  final int limit, remaining;
  final DateTime? expiresAt;
  bool get approved =>
      status == 'APPROVED' &&
      (expiresAt == null || expiresAt!.isAfter(DateTime.now()));
}

class ExactPackSnapshot {
  const ExactPackSnapshot(this.fields);
  final Map<String, dynamic> fields;
  static ExactPackSnapshot? parse(dynamic value) =>
      value is Map<String, dynamic> ? ExactPackSnapshot(value) : null;
  String field(String key) => fields[key] as String? ?? '';
  String localized(String en, String fa) => DariStrings.localized(
    field(en),
    field(fa),
    field(fa.replaceFirst('_fa', '_ps')),
  );
  String get name => localized('name_en', 'name_fa');
  String get strength => localized('strength', 'strength_fa');
  String get form => localized('dosage_form', 'dosage_form_fa');
  String get size => localized('pack_size', 'pack_size_fa');
  String get sku => field('sku');
  String get thumbnail => field('thumbnail_url');
  String get metadata =>
      [strength, size].where((s) => s.isNotEmpty).join(' · ');
}

class CartItem {
  const CartItem({
    required this.id,
    required this.medicine,
    required this.quantity,
    required this.availableQuantity,
    required this.unitPrice,
    required this.lineTotal,
    this.prescriptionId,
    this.pricing,
    this.authorization,
  });

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
    id: json['id'] as String,
    medicine: Medicine.fromJson(json['medicine'] as Map<String, dynamic>),
    quantity: json['quantity'] as int,
    availableQuantity: json['available_quantity'] as int? ?? 0,
    unitPrice: json['unit_price'] as String?,
    lineTotal: json['line_total'] as String?,
    prescriptionId: json['prescription'] as String?,
    authorization: json['authorization'] is Map<String, dynamic>
        ? CartAuthorization.fromJson(
            json['authorization'] as Map<String, dynamic>,
          )
        : null,
    pricing: PriceQuote.tryParse(
      json['pricing'],
      (json['medicine'] as Map)['id'] as String,
      json['unit_price'] as String?,
    ),
  );

  final String id;
  final Medicine medicine;
  final int quantity;
  final int availableQuantity;
  final String? unitPrice;
  final String? lineTotal;
  final String? prescriptionId;
  final PriceQuote? pricing;
  final CartAuthorization? authorization;
  bool get requiresPrescription =>
      medicine.requiresPrescriptionForPurchase ||
      (medicine.prescriptionRequired && prescriptionId != null);
}

class Cart {
  const Cart({
    required this.id,
    required this.items,
    required this.subtotal,
    this.branchId = '',
    this.pricingVersion = '',
    this.reviewRequired = false,
    this.quoteExpiresAt,
    this.serverTime,
  });

  factory Cart.fromJson(Map<String, dynamic> json) => Cart(
    id: json['id'] as String,
    items: (json['items'] as List<dynamic>? ?? [])
        .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    subtotal: json['subtotal'] as String? ?? '0.00',
    branchId: json['branch_id'] as String? ?? '',
    pricingVersion: json['pricing_version'] as String? ?? '',
    reviewRequired: json['review_required'] == true,
    quoteExpiresAt: DateTime.tryParse(
      json['quote_expires_at'] as String? ?? '',
    ),
    serverTime: DateTime.tryParse(json['server_time'] as String? ?? ''),
  );

  final String id;
  final List<CartItem> items;
  final String subtotal;
  final String branchId, pricingVersion;
  final bool reviewRequired;
  final DateTime? quoteExpiresAt, serverTime;
}

class Address {
  const Address({
    required this.id,
    required this.label,
    required this.recipientName,
    required this.recipientPhone,
    required this.province,
    required this.city,
    required this.district,
    required this.streetAddress,
    required this.landmark,
    required this.deliveryInstructions,
    required this.isDefault,
    this.countryCode = '',
    this.latitude,
    this.longitude,
  });

  factory Address.fromJson(Map<String, dynamic> json) => Address(
    id: json['id'] as String,
    label: json['label'] as String? ?? '',
    recipientName: json['recipient_name'] as String,
    recipientPhone: json['recipient_phone'] as String,
    province: json['province'] as String,
    city: json['city'] as String,
    district: json['district'] as String? ?? '',
    streetAddress: json['street_address'] as String,
    landmark: json['landmark'] as String? ?? '',
    deliveryInstructions: json['delivery_instructions'] as String? ?? '',
    isDefault: json['is_default'] as bool? ?? false,
    countryCode: json['country_code'] as String? ?? '',
    latitude: double.tryParse('${json['latitude'] ?? ''}'),
    longitude: double.tryParse('${json['longitude'] ?? ''}'),
  );

  final String id;
  final String label;
  final String recipientName;
  final String recipientPhone;
  final String province;
  final String city;
  final String district;
  final String streetAddress;
  final String landmark;
  final String deliveryInstructions;
  final bool isDefault;
  final String countryCode;
  final double? latitude;
  final double? longitude;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'recipient_name': recipientName,
    'recipient_phone': recipientPhone,
    'province': province,
    'city': city,
    'district': district,
    'street_address': streetAddress,
    'landmark': landmark,
    'delivery_instructions': deliveryInstructions,
    'is_default': isDefault,
    'country_code': countryCode,
    'latitude': latitude,
    'longitude': longitude,
  };
}

class OrderStatus {
  const OrderStatus({
    required this.toStatus,
    required this.createdAt,
    required this.note,
  });

  factory OrderStatus.fromJson(Map<String, dynamic> json) => OrderStatus(
    toStatus: json['to_status'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    note: json['note'] as String? ?? '',
  );

  final String toStatus;
  final DateTime createdAt;
  final String note;
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.medicineName,
    required this.strength,
    required this.dosageForm,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.medicineId,
    this.pack,
  });

  factory OrderItem.fromJson(Map<String, dynamic> json) => OrderItem(
    id: json['id'] as String,
    pack: ExactPackSnapshot.parse(json['pack']),
    medicineName: json['medicine_name'] as String,
    strength: json['strength'] as String? ?? '',
    dosageForm: json['dosage_form'] as String? ?? '',
    quantity: json['quantity'] as int,
    unitPrice: json['unit_price'] as String,
    lineTotal: json['line_total'] as String,
    medicineId: json['medicine_id'] as String?,
  );

  final String id;
  final String medicineName;
  final String strength;
  final String dosageForm;
  final int quantity;
  final String unitPrice;
  final String lineTotal;
  final String? medicineId;
  final ExactPackSnapshot? pack;
  String get displayName =>
      pack?.name.isNotEmpty == true ? pack!.name : medicineName;
}

class Order {
  const Order({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.paymentMethod,
    this.transferInstructions = '',
    this.deliveryMethod = 'STANDARD',
    required this.paymentStatus,
    required this.currencyCode,
    required this.subtotal,
    required this.deliveryFee,
    required this.discountTotal,
    required this.grandTotal,
    required this.deliveryAddress,
    required this.items,
    required this.placedAt,
    required this.statusHistory,
    this.prescriptionId,
    this.grossSubtotal,
    this.prescriptionStatusSnapshot = '',
  });

  factory Order.fromJson(Map<String, dynamic> json) => Order(
    id: json['id'] as String,
    orderNumber: json['order_number'] as String,
    status: json['status'] as String,
    transferInstructions: json['transfer_instructions'] as String? ?? '',
    deliveryMethod: json['delivery_method'] as String? ?? 'STANDARD',
    paymentMethod: json['payment_method'] as String? ?? 'CASH_ON_DELIVERY',
    paymentStatus: json['payment_status'] as String? ?? 'UNPAID',
    currencyCode: json['currency_code'] as String? ?? 'AFN',
    grossSubtotal: json['gross_subtotal'] as String?,
    subtotal: json['subtotal'] as String? ?? '0.00',
    deliveryFee: json['delivery_fee'] as String? ?? '0.00',
    discountTotal: json['discount_total'] as String? ?? '0.00',
    grandTotal: json['grand_total'] as String,
    deliveryAddress: Map<String, String>.from(
      (json['delivery_address'] as Map<String, dynamic>? ?? const {}).map(
        (key, value) => MapEntry(key, value?.toString() ?? ''),
      ),
    ),
    items: (json['items'] as List<dynamic>? ?? [])
        .map((item) => OrderItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    placedAt: DateTime.parse(json['placed_at'] as String),
    statusHistory: (json['status_history'] as List<dynamic>? ?? [])
        .map((item) => OrderStatus.fromJson(item as Map<String, dynamic>))
        .toList(),
    prescriptionId: json['prescription_id'] as String?,
    prescriptionStatusSnapshot:
        json['prescription_status_snapshot'] as String? ?? '',
  );

  final String id;
  final String orderNumber;
  final String status;
  final String paymentMethod, transferInstructions, deliveryMethod;
  final String paymentStatus;
  final String currencyCode;
  final String subtotal;
  final String? grossSubtotal;
  int get packCount => items.fold(0, (sum, i) => sum + i.quantity);
  final String deliveryFee;
  final String discountTotal;
  final String grandTotal;
  final Map<String, String> deliveryAddress;
  final List<OrderItem> items;
  final DateTime placedAt;
  final List<OrderStatus> statusHistory;
  final String? prescriptionId;
  final String prescriptionStatusSnapshot;
}

String readableStatus(String status) => status
    .split('_')
    .map((word) => '${word[0]}${word.substring(1).toLowerCase()}')
    .join(' ');

class AuthorizedMedicine {
  const AuthorizedMedicine({
    required this.id,
    required this.medicineId,
    required this.medicineName,
    required this.maxQuantity,
    required this.instructions,
    this.pack,
    this.remainingQuantity,
  });

  factory AuthorizedMedicine.fromJson(Map<String, dynamic> json) =>
      AuthorizedMedicine(
        id: json['id'] as String,
        medicineId: json['medicine_id'] as String,
        medicineName: json['medicine_name'] as String,
        pack: ExactPackSnapshot.parse(json['pack']),
        remainingQuantity: json['remaining_quantity'] as int?,
        maxQuantity: json['max_quantity'] as int,
        instructions: json['instructions'] as String? ?? '',
      );

  final String id;
  final String medicineId;
  final String medicineName;
  final int maxQuantity;
  final int? remainingQuantity;
  final ExactPackSnapshot? pack;
  final String instructions;
}

class PrescriptionHistory {
  const PrescriptionHistory({
    required this.status,
    required this.action,
    required this.note,
    required this.createdAt,
  });

  factory PrescriptionHistory.fromJson(Map<String, dynamic> json) =>
      PrescriptionHistory(
        status: json['to_status'] as String,
        action: json['action'] as String,
        note: json['customer_visible_note'] as String? ?? '',
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String status;
  final String action;
  final String note;
  final DateTime createdAt;
}

class Prescription {
  const Prescription({
    required this.id,
    required this.patientName,
    required this.status,
    required this.customerVisibleNote,
    required this.clarificationRequest,
    required this.customerResponse,
    required this.createdAt,
    required this.canCancel,
    required this.canRespond,
    required this.canAddToCart,
    required this.authorizedMedicines,
    required this.history,
    this.expiresAt,
    this.authorizationStatus,
  });

  factory Prescription.fromJson(Map<String, dynamic> json) => Prescription(
    id: json['id'] as String,
    patientName: json['patient_name'] as String? ?? '',
    status: json['status'] as String,
    authorizationStatus: json['authorization_status'] as String?,
    customerVisibleNote: json['customer_visible_note'] as String? ?? '',
    clarificationRequest: json['clarification_request'] as String? ?? '',
    customerResponse: json['customer_response'] as String? ?? '',
    createdAt: DateTime.parse(json['created_at'] as String),
    canCancel: json['can_cancel'] as bool? ?? false,
    canRespond: json['can_respond'] as bool? ?? false,
    canAddToCart: json['can_add_to_cart'] as bool? ?? false,
    expiresAt: json['expires_at'] == null
        ? null
        : DateTime.parse(json['expires_at'] as String),
    authorizedMedicines: (json['authorized_medicines'] as List<dynamic>? ?? [])
        .map(
          (item) => AuthorizedMedicine.fromJson(item as Map<String, dynamic>),
        )
        .toList(),
    history: (json['history'] as List<dynamic>? ?? [])
        .map(
          (item) => PrescriptionHistory.fromJson(item as Map<String, dynamic>),
        )
        .toList(),
  );

  final String id;
  final String patientName;
  final String status;
  final String customerVisibleNote;
  final String clarificationRequest;
  final String customerResponse;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool canCancel;
  final bool canRespond;
  final bool canAddToCart;
  final String? authorizationStatus;
  String get effectiveStatus => authorizationStatus ?? status;
  bool get hasUsableApproval => effectiveStatus == 'APPROVED' && canAddToCart;
  final List<AuthorizedMedicine> authorizedMedicines;
  final List<PrescriptionHistory> history;
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    required this.titleEn,
    required this.messageEn,
    this.titlePs = '',
    this.messagePs = '',
    required this.createdAt,
    required this.isRead,
    this.prescriptionId,
    this.orderId,
    this.supportId,
    this.eventStatus = '',
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        kind: json['kind'] as String,
        title: json['title'] as String,
        message: json['message'] as String,
        titlePs: json['title_ps'] as String? ?? '',
        messagePs: json['message_ps'] as String? ?? '',
        titleEn: json['title_en'] as String? ?? '',
        messageEn: json['message_en'] as String? ?? '',
        prescriptionId: json['prescription_id'] as String?,
        orderId: json['order_id'] as String?,
        supportId: json['support_id'] as String?,
        eventStatus: json['event_status'] as String? ?? '',
        createdAt: DateTime.parse(json['created_at'] as String),
        isRead: json['read_at'] != null,
      );

  final String id;
  final String kind;
  final String title;
  final String message;
  final String titlePs, messagePs;
  final String titleEn;
  final String messageEn;
  final String? prescriptionId;
  final String? orderId;
  final String? supportId;
  final String eventStatus;
  final DateTime createdAt;
  final bool isRead;

  String get displayTitle => DariStrings.localized(titleEn, title, titlePs);
  String get displayMessage =>
      DariStrings.localized(messageEn, message, messagePs);

  String get destination => orderId != null
      ? '/orders/$orderId'
      : prescriptionId != null
      ? '/prescription'
      : '/catalogue';
}

String prescriptionStatusLabel(String status) => switch (status) {
  'SUBMITTED' => DariStrings.t('ارسال‌شده', 'Submitted'),
  'UNDER_REVIEW' => DariStrings.t('در حال بررسی', 'Under review'),
  'CLARIFICATION_REQUESTED' => DariStrings.t(
    'نیازمند توضیح',
    'Clarification requested',
  ),
  'APPROVED' => DariStrings.t('تأییدشده', 'Approved'),
  'REJECTED' => DariStrings.t('ردشده', 'Rejected'),
  'USED' => DariStrings.t('استفاده‌شده', 'Used'),
  'EXPIRED' => DariStrings.t('منقضی‌شده', 'Expired'),
  'CANCELLED' => DariStrings.t('لغوشده', 'Cancelled'),
  _ => readableStatus(status),
};
