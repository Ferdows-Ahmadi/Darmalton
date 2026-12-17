import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import 'category_identity_resolution.dart';
import 'home_category_presentation.dart';

Map<String, String> get listingSortLabels => {
  'name': DariStrings.t('نام محصول', 'Product name'),
  'price': DariStrings.t('قیمت: کم به زیاد', 'Price: low to high'),
  '-price': DariStrings.t('قیمت: زیاد به کم', 'Price: high to low'),
};

CatalogueQuery copyListingQuery(
  CatalogueQuery q, {
  String? search,
  String? category,
  String? shopperCategory,
  String? manufacturer,
  String? ordering,
  bool? inStock,
  bool? prescriptionRequired,
  double? minPrice,
  double? maxPrice,
  bool clearPrice = false,
  bool clearStock = false,
  bool clearPrescription = false,
}) => CatalogueQuery(
  collection: q.collection,
  shopperCategory: shopperCategory ?? q.shopperCategory,
  offers: q.offers,
  search: search ?? q.search,
  category: category ?? q.category,
  manufacturer: manufacturer ?? q.manufacturer,
  ordering: ordering ?? q.ordering,
  inStock: clearStock ? null : inStock ?? q.inStock,
  prescriptionRequired: clearPrescription
      ? null
      : prescriptionRequired ?? q.prescriptionRequired,
  minPrice: clearPrice ? null : minPrice ?? q.minPrice,
  maxPrice: clearPrice ? null : maxPrice ?? q.maxPrice,
);

double? listingPrice(String value) {
  var normalized = value.trim().replaceAll('٫', '.');
  for (var i = 0; i < 10; i++) {
    normalized = normalized
        .replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i')
        .replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  return double.tryParse(normalized);
}

class ListingFilters extends ConsumerStatefulWidget {
  const ListingFilters({
    required this.query,
    this.fixedPrescription,
    super.key,
  });
  final bool? fixedPrescription;
  final CatalogueQuery query;
  @override
  ConsumerState<ListingFilters> createState() => _ListingFiltersState();
}

class _ListingFiltersState extends ConsumerState<ListingFilters> {
  late String category = widget.query.category,
      manufacturer = widget.query.manufacturer;
  late bool stock = widget.query.inStock == true;
  late bool? prescription = widget.query.prescriptionRequired;
  late final minimum = TextEditingController(
    text: widget.query.minPrice?.toString() ?? '',
  );
  late final maximum = TextEditingController(
    text: widget.query.maxPrice?.toString() ?? '',
  );
  final form = GlobalKey<FormState>();
  String t(String fa, String en) => DariStrings.tForLanguage(
    Localizations.localeOf(context).languageCode,
    fa,
    en,
  );

  @override
  void dispose() {
    minimum.dispose();
    maximum.dispose();
    super.dispose();
  }

  String? validate(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final number = listingPrice(value);
    if (number == null || !number.isFinite || number < 0) {
      return t('قیمت معتبر وارد کنید', 'Enter a valid price');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    final brands = ref.watch(manufacturersProvider);
    final resolvedCategory = resolveCategoryIdentity(
      categories.value ?? [],
      category,
    );
    final categoryValue = resolvedCategory?.slug ?? category;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t('فیلتر محصولات', 'Filter products'),
                style: V2.text(
                  22,
                  weight: FontWeight.w700,
                  color: V2.of(context).ink,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey('category-$categoryValue'),
                initialValue: categoryValue,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t('دسته‌بندی', 'Category'),
                ),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(t('همه دسته‌ها', 'All categories')),
                  ),
                  if (category.isNotEmpty && resolvedCategory == null)
                    DropdownMenuItem(
                      value: categoryValue,
                      child: Text(
                        unresolvedCategoryLabel(
                          Localizations.localeOf(context).languageCode,
                          loading: categories.isLoading,
                        ),
                      ),
                    ),
                  for (final c in categories.value ?? [])
                    DropdownMenuItem(
                      value: c.slug,
                      child: Text(
                        homeCategoryLabel(c),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => category = value ?? ''),
              ),
              if (categories.hasError)
                TextButton(
                  onPressed: () => ref.invalidate(categoriesProvider),
                  child: Text(
                    t('تلاش دوباره برای دسته‌ها', 'Retry categories'),
                  ),
                ),
              if (categories.isLoading) const LinearProgressIndicator(),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('brand-$manufacturer'),
                initialValue: manufacturer,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t('تولیدکننده', 'Manufacturer'),
                ),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(t('همه برندها', 'All manufacturers')),
                  ),
                  if (manufacturer.isNotEmpty &&
                      !(brands.value ?? []).any((b) => b.id == manufacturer))
                    DropdownMenuItem(
                      value: manufacturer,
                      child: Text(
                        t('تولیدکننده انتخاب‌شده', 'Selected manufacturer'),
                      ),
                    ),
                  for (final b in brands.value ?? [])
                    DropdownMenuItem(
                      value: b.id,
                      child: Text(
                        DariStrings.localized(b.name, b.nameDari, b.namePashto),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => manufacturer = value ?? ''),
              ),
              if (brands.hasError)
                TextButton(
                  onPressed: () => ref.invalidate(manufacturersProvider),
                  child: Text(
                    t('تلاش دوباره برای برندها', 'Retry manufacturers'),
                  ),
                ),
              if (brands.isLoading) const LinearProgressIndicator(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('فقط محصولات موجود', 'In-stock products only')),
                value: stock,
                onChanged: (value) => setState(() => stock = value),
              ),
              if (widget.fixedPrescription == null) ...[
                Text(
                  t('نیاز به نسخه', 'Prescription'),
                  style: V2.of(context).text(14, weight: FontWeight.w600),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final value in <bool?>[null, false, true])
                      ChoiceChip(
                        label: Text(
                          value == null
                              ? t('همه', 'All')
                              : value
                              ? t('نسخه‌ای', 'Rx')
                              : t('بدون نسخه', 'OTC'),
                        ),
                        selected: prescription == value,
                        onSelected: (_) => setState(() => prescription = value),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('listing-min-price'),
                controller: minimum,
                validator: validate,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: t('حداقل قیمت', 'Minimum price'),
                  suffixText: DariStrings.afn,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('listing-max-price'),
                controller: maximum,
                validator: (value) {
                  final error = validate(value);
                  if (error != null) return error;
                  final min = listingPrice(minimum.text),
                      max = listingPrice(value ?? '');
                  if (min != null && max != null && max < min) {
                    return t(
                      'حداکثر باید از حداقل کمتر نباشد',
                      'Maximum must be at least the minimum',
                    );
                  }
                  return null;
                },
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: t('حداکثر قیمت', 'Maximum price'),
                  suffixText: DariStrings.afn,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('listing-apply'),
                onPressed: () {
                  if (!form.currentState!.validate()) return;
                  Navigator.pop(
                    context,
                    CatalogueQuery(
                      offers: widget.query.offers,
                      search: widget.query.search,
                      category: category,
                      shopperCategory: widget.query.shopperCategory,
                      manufacturer: manufacturer,
                      inStock: stock ? true : null,
                      prescriptionRequired: prescription,
                      minPrice: listingPrice(minimum.text),
                      maxPrice: listingPrice(maximum.text),
                      ordering: widget.query.ordering,
                    ),
                  );
                },
                child: Text(t('اعمال فیلترها', 'Apply filters')),
              ),
              TextButton(
                onPressed: () => setState(() {
                  category = manufacturer = '';
                  stock = false;
                  prescription = widget.fixedPrescription;
                  minimum.clear();
                  maximum.clear();
                }),
                child: Text(t('پاک کردن فیلترها', 'Reset filters')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
