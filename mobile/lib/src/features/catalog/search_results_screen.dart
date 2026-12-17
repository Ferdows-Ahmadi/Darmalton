import 'category_directory_design.dart';
import '../home/stitch_discovery.dart';
import '../home/published_content.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_settings.dart';
import '../../core/providers.dart';
import '../../core/customer_navigation.dart' show openCustomerLocation;
import '../../core/pricing_session.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/offline_state.dart';
import '../../presentation/v2/motion.dart';
import 'catalog_search_header.dart';
import '../../presentation/v2/tokens.dart';

import 'category_identity_resolution.dart';
import 'home_category_presentation.dart';
import 'listing_controller.dart';
import 'listing_filters.dart';

class SearchResultsScreen extends ConsumerStatefulWidget {
  const SearchResultsScreen({
    this.directory = false,
    this.initialCategory = '',
    this.initialShopperCategory = '',
    this.initialQuery = '',
    this.initialManufacturer = '',
    this.initialPrescriptionRequired,
    this.initialOffers = false,
    this.collection = '',
    this.collectionTitle = '',
    this.collectionDescription = '',
    super.key,
  });
  final bool directory;
  final String initialShopperCategory;
  final String initialCategory, initialQuery, initialManufacturer;
  final bool? initialPrescriptionRequired;
  final bool initialOffers;
  final String collection, collectionTitle, collectionDescription;
  @override
  ConsumerState<SearchResultsScreen> createState() =>
      _SearchResultsScreenState();
}

class _SearchResultsScreenState extends ConsumerState<SearchResultsScreen> {
  late final _search = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final ListingController _listing;
  String t(String fa, String en, {String? pashto}) => DariStrings.tForLanguage(
    Localizations.localeOf(context).languageCode,
    fa,
    en,
    pashto: pashto,
  );

  @override
  void initState() {
    super.initState();
    _listing = ListingController(
      ref.read(listingRepositoryProvider),
      onConnection: (online) {
        if (!mounted) return;
        if (online) {
          ref.read(offlineProvider.notifier).markOnline();
        } else {
          ref.read(offlineProvider.notifier).markOffline();
        }
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _listing.search(
        CatalogueQuery(
          offers: widget.initialOffers,
          collection: widget.collection,
          search: widget.initialQuery.trim(),
          category: widget.initialCategory,
          shopperCategory: widget.initialShopperCategory,
          manufacturer: widget.initialManufacturer,
          prescriptionRequired: widget.initialPrescriptionRequired,
        ),
      );
    });
    _listing.addListener(_changed);
    _focus.addListener(_changed);
    ref.listenManual(pricingRevisionProvider, (_, _) {
      if (mounted) _listing.refreshPricing();
    });
    _scroll.addListener(_nearEnd);
  }

  @override
  void didUpdateWidget(covariant SearchResultsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialOffers != widget.initialOffers ||
        oldWidget.initialQuery != widget.initialQuery ||
        oldWidget.initialCategory != widget.initialCategory ||
        oldWidget.initialShopperCategory != widget.initialShopperCategory ||
        oldWidget.initialManufacturer != widget.initialManufacturer ||
        oldWidget.initialPrescriptionRequired !=
            widget.initialPrescriptionRequired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _search.text = widget.initialQuery;
        _apply(
          CatalogueQuery(
            offers: widget.initialOffers,
            collection: widget.collection,
            search: widget.initialQuery.trim(),
            category: widget.initialCategory,
            shopperCategory: widget.initialShopperCategory,
            manufacturer: widget.initialManufacturer,
            prescriptionRequired: widget.initialPrescriptionRequired,
          ),
        );
      });
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _nearEnd() {
    if (!widget.directory &&
        _scroll.position.extentAfter < 400 &&
        !_listing.moreFailed) {
      _listing.loadMore();
    }
  }

  // Rx and OTC shopping departments have a fixed base query. Facets may narrow
  // these results, but resetting a facet must never leave the department.
  bool? get _departmentPrescription =>
      widget.initialShopperCategory == 'medicines'
      ? widget.initialPrescriptionRequired
      : null;

  void _apply(CatalogueQuery query, {bool debounce = false}) {
    if (_departmentPrescription != null) {
      query = copyListingQuery(
        query,
        shopperCategory: widget.initialShopperCategory,
        prescriptionRequired: _departmentPrescription,
      );
    }
    _listing.search(query, debounce: debounce);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  CatalogueQuery _withSearch(String value) =>
      copyListingQuery(_listing.query, search: value.trim());
  void _typed(String value) => _apply(_withSearch(value), debounce: true);
  void _submit(String value) {
    _apply(_withSearch(value));
    ref.read(recentSearchesProvider.notifier).remember(value);
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _listing.removeListener(_changed);
    _listing.dispose();
    _search.dispose();
    _focus.removeListener(_changed);
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _filters() async {
    final result = await showModalBottomSheet<CatalogueQuery>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ListingFilters(
        query: _listing.query,
        fixedPrescription: _departmentPrescription,
      ),
    );
    if (mounted && result != null) _apply(result);
  }

  Future<void> _sort() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                t('مرتب‌سازی', 'Sort products'),
                style: V2.of(context).text(20, weight: FontWeight.w700),
              ),
            ),
            for (final entry in listingSortLabels.entries)
              ListTile(
                title: Text(entry.value),
                trailing: _listing.query.ordering == entry.key
                    ? Icon(StitchSymbols.check, color: V2.of(context).action)
                    : null,
                onTap: () => Navigator.pop(context, entry.key),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      _apply(copyListingQuery(_listing.query, ordering: result));
    }
  }

  String _number(int value) => DariStrings.isEnglish
      ? '$value'
      : '$value'.split('').map((c) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(c)]).join();

  @override
  Widget build(BuildContext context) {
    final q = _listing.query;
    final curated = widget.collection.isNotEmpty;
    final individualCategory =
        !curated &&
        !q.offers &&
        q.manufacturer.isEmpty &&
        ((widget.initialCategory.isNotEmpty && q.category.isNotEmpty) ||
            (widget.initialShopperCategory.isNotEmpty &&
                q.shopperCategory.isNotEmpty));
    final recent =
        curated ||
            widget.directory ||
            ref.watch(appSettingsProvider).value?.rememberSearches == false
        ? <String>[]
        : ref.watch(recentSearchesProvider).asData?.value ?? <String>[];
    final categoryState = q.category.isEmpty
        ? null
        : ref.watch(categoriesProvider);
    final categories = categoryState?.value ?? [];
    final brands = q.manufacturer.isEmpty
        ? <ManufacturerOption>[]
        : ref.watch(manufacturersProvider).value ?? [];
    final category = resolveCategoryIdentity(categories, q.category);
    final categoryLabel = category == null
        ? unresolvedCategoryLabel(
            Localizations.localeOf(context).languageCode,
            loading: categoryState?.isLoading ?? false,
          )
        : homeCategoryLabel(category);
    final brand = brands.where((b) => b.id == q.manufacturer).firstOrNull;
    final live = !_listing.offline && !ref.watch(offlineProvider);
    // Preserve all query, category and sort results. The unfiltered catalogue
    // alone has editorial placement above the ordinary discovery sequence.
    final curatedPacks = live && q == const CatalogueQuery()
        ? ref.watch(featuredPacksProvider).asData?.value['CATALOGUE_FEATURED']
        : null;
    final chips = <(String, VoidCallback)>[
      if (q.shopperCategory.isNotEmpty && _departmentPrescription == null)
        (
          shopperLabel(q.shopperCategory),
          () => _apply(copyListingQuery(q, shopperCategory: '')),
        ),
      if (q.category.isNotEmpty)
        (categoryLabel, () => _apply(copyListingQuery(q, category: ''))),
      if (q.manufacturer.isNotEmpty)
        (
          brand == null
              ? t('تولیدکننده انتخاب‌شده', 'Selected manufacturer')
              : DariStrings.localized(
                  brand.name,
                  brand.nameDari,
                  brand.namePashto,
                ),
          () => _apply(copyListingQuery(q, manufacturer: '')),
        ),
      if (q.inStock == true)
        (
          t('فقط موجود', 'In stock'),
          () => _apply(copyListingQuery(q, clearStock: true)),
        ),
      if (q.prescriptionRequired != null && _departmentPrescription == null)
        (
          q.prescriptionRequired!
              ? t('نسخه‌ای', 'Prescription')
              : t('بدون نسخه', 'OTC'),
          () => _apply(copyListingQuery(q, clearPrescription: true)),
        ),
      if (q.minPrice != null || q.maxPrice != null)
        (
          t('محدوده قیمت', 'Price range'),
          () => _apply(copyListingQuery(q, clearPrice: true)),
        ),
    ];
    final heading = curated
        ? widget.collectionTitle
        : q.offers
        ? t('تخفیف‌ها', 'Offers')
        : _departmentPrescription != null
        ? _departmentPrescription!
              ? t('دواهای نسخه‌ای', 'Prescription medicines')
              : t('دواهای بدون نسخه', 'Non-prescription medicines')
        : q.shopperCategory.isNotEmpty
        ? shopperLabel(q.shopperCategory)
        : q.category.isNotEmpty
        ? categoryLabel
        : brand?.name ?? t('فروشگاه دوا', 'Shop medicines');
    return MainScaffold(
      destination: CustomerDestination.categories,
      showBottomNavigation:
          widget.directory || individualCategory || q.offers || curated,
      onOfflineRetry: () => _apply(_listing.query),
      hasUsableContent: _listing.items.isNotEmpty,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: widget.directory
            ? AppBar(
                title: Text(
                  t('دسته‌بندی محصولات', 'Product catalog'),
                  style: V2.text(
                    15,
                    weight: FontWeight.w700,
                    color: V2.of(context).ink,
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: t('فیلتر', 'Filter'),
                    onPressed: _filters,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ],
                leading: IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const Icon(StitchSymbols.chevronLeft, size: 21),
                  onPressed: () => openCustomerLocation(context, '/catalogue'),
                ),
              )
            : CatalogSearchHeader(
                title: heading,
                fallback: '/categories',
                fieldKey: const Key('listing-search'),
                controller: curated ? null : _search,
                focusNode: curated ? null : _focus,
                searchHint: t(
                  'جستجوی نام دوا یا برند',
                  'Search medicines or brands',
                ),
                onChanged: _typed,
                onSubmitted: _submit,
                actions: const [],
              ),
        body: Column(
          children: [
            if (widget.directory) ...[
              DepartmentPhotos(
                selected: q.shopperCategory,
                onSelected: (slug) => _apply(
                  copyListingQuery(q, shopperCategory: slug, category: ''),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: TextField(
                  key: const Key('listing-search'),
                  controller: _search,
                  focusNode: _focus,
                  onChanged: _typed,
                  onSubmitted: _submit,
                  textInputAction: TextInputAction.search,
                  style: V2.of(context).text(13),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(StitchSymbols.search, size: 18),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 12,
                    ),
                    isDense: true,
                    hintText: t(
                      'جستجوی دوا، ویتامین یا برند…',
                      'Search medicines, vitamins or brands…',
                    ),
                  ),
                ),
              ),
            ],
            if (individualCategory)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: V2.gutter,
                  children: [
                    for (final entry in <(String, bool, VoidCallback)>[
                      (
                        t('همه', 'All'),
                        q.inStock != true &&
                            q.prescriptionRequired == _departmentPrescription,
                        () => _apply(
                          copyListingQuery(
                            q,
                            clearStock: true,
                            clearPrescription: true,
                          ),
                        ),
                      ),
                      (
                        t('موجود', 'In stock'),
                        q.inStock == true,
                        () => _apply(
                          copyListingQuery(
                            q,
                            inStock: true,
                            clearStock: q.inStock == true,
                          ),
                        ),
                      ),
                      if (_departmentPrescription == null)
                        (
                          t('بدون نسخه', 'Non-prescription'),
                          q.prescriptionRequired == false,
                          () => _apply(
                            copyListingQuery(
                              q,
                              prescriptionRequired: false,
                              clearPrescription:
                                  q.prescriptionRequired == false,
                            ),
                          ),
                        ),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text(entry.$1),
                          selectedColor: V2.action,
                          backgroundColor: V2.of(context).panel,
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color: entry.$2
                                ? V2.of(context).action
                                : V2.of(context).line,
                          ),
                          labelStyle: V2.text(
                            12,
                            color: entry.$2 ? Colors.white : V2.of(context).ink,
                            weight: FontWeight.w600,
                          ),
                          visualDensity: VisualDensity.compact,

                          showCheckmark: false,
                          selected: entry.$2,
                          onSelected: (_) => entry.$3(),
                        ),
                      ),
                  ],
                ),
              ),
            if (chips.isNotEmpty &&
                (!individualCategory ||
                    q.minPrice != null ||
                    q.maxPrice != null ||
                    q.manufacturer.isNotEmpty))
              SizedBox(
                height: 44,
                child: ListView.separated(
                  padding: V2.gutter,
                  scrollDirection: Axis.horizontal,
                  itemCount: chips.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => InputChip(
                    label: Text(chips[i].$1),
                    onDeleted: chips[i].$2,
                    deleteButtonTooltipMessage: t('حذف فیلتر', 'Remove filter'),
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final cardWidth = V2MedicineGrid.cardWidth(box.maxWidth - 32);
                  return CustomScrollView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.manual,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (curated) ...[
                                Text(
                                  widget.collectionDescription,
                                  style: V2.text(
                                    12,
                                    color: V2.of(context).muted,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                              Row(
                                children: [
                                  Expanded(
                                    child: Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        _listing.loading
                                            ? t('در حال جستجو…', 'Searching…')
                                            : _listing.failed
                                            ? t(
                                                'دریافت محصولات ممکن نشد',
                                                'Products could not be loaded',
                                              )
                                            : t(
                                                '${_number(_listing.count)} محصول پیدا شد',
                                                '${_number(_listing.count)} ${_listing.count == 1 ? 'product' : 'products'} found',
                                                pashto:
                                                    '${_number(_listing.count)} توکي وموندل شول',
                                              ),
                                        style: V2.text(
                                          12.5,
                                          color: V2.of(context).body,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!curated)
                                    IconButton(
                                      key: const Key('listing-filter'),
                                      tooltip: t('فیلتر', 'Filter'),
                                      onPressed: _filters,
                                      icon: const Icon(
                                        Icons.tune_rounded,
                                        size: 19,
                                      ),
                                    ),
                                  Flexible(
                                    child: TextButton(
                                      key: const Key('listing-sort'),
                                      onPressed: _sort,
                                      style: TextButton.styleFrom(
                                        foregroundColor: V2.of(context).ink,
                                        minimumSize: const Size(44, 42),
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                              start: 6,
                                            ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              listingSortLabels[q.ordering] ??
                                                  t('مرتب‌سازی', 'Sort'),
                                              textAlign: TextAlign.end,
                                              style: V2
                                                  .of(context)
                                                  .text(
                                                    12,
                                                    weight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!curated &&
                          (!individualCategory || _focus.hasFocus) &&
                          recent.isNotEmpty &&
                          (!q.offers || _focus.hasFocus))
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                            child: _RecentSearchPanel(
                              recent: recent,
                              query: q.search,
                              onSelect: (term) {
                                _search.text = term;
                                _apply(_withSearch(term));
                              },
                              onClear: () => ref
                                  .read(recentSearchesProvider.notifier)
                                  .clear(),
                            ),
                          ),
                        ),
                      if (_listing.loading && _listing.items.isEmpty)
                        SliverPadding(
                          padding: V2.gutter,
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: V2MedicineGrid.columns,
                                  crossAxisSpacing: V2MedicineGrid.gap,
                                  mainAxisSpacing: V2MedicineGrid.gap,
                                  mainAxisExtent: cardWidth + 86,
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (_, _) => _ProductSkeleton(wide: false),
                              childCount: 6,
                            ),
                          ),
                        )
                      else if (_listing.failed &&
                          _listing.offline &&
                          _listing.items.isEmpty)
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 320,
                            child: V2OfflineState(onRetry: () => _apply(q)),
                          ),
                        )
                      else if (_listing.failed && _listing.items.isEmpty)
                        SliverToBoxAdapter(
                          child: _message(
                            _listing.offline
                                ? Icons.cloud_off_outlined
                                : StitchSymbols.error,
                            _listing.offline
                                ? t('اتصال برقرار نیست', 'You’re offline')
                                : t(
                                    'محصولات بارگیری نشد',
                                    'Unable to load products',
                                  ),
                            _listing.offline
                                ? t(
                                    'برای جستجو و قیمت و موجودی زنده دوباره وصل شوید.',
                                    'Reconnect to search and check live prices and stock.',
                                  )
                                : t(
                                    'دوباره تلاش کنید. جستجو و فیلترهای شما حفظ شده است.',
                                    'Try again. Your search and filters are preserved.',
                                  ),
                            t('تلاش دوباره', 'Retry'),
                            () => _apply(q),
                          ),
                        )
                      else if (_listing.items.isEmpty)
                        SliverToBoxAdapter(
                          child: _message(
                            Icons.search_off,
                            t('نتیجه‌ای پیدا نشد', 'No products found'),
                            curated
                                ? t(
                                    'در حال حاضر محصولی در این مجموعه موجود نیست.',
                                    'There are currently no products in this collection.',
                                  )
                                : t(
                                    'عبارت کوتاه‌تر یا فیلترهای دیگری را امتحان کنید.',
                                    'Try a shorter search or different filters.',
                                  ),
                            curated
                                ? t('تازه‌سازی', 'Refresh')
                                : t(
                                    'پاک کردن جستجو و فیلترها',
                                    'Clear search and filters',
                                  ),
                            () {
                              _search.clear();
                              _apply(
                                CatalogueQuery(
                                  offers: widget.initialOffers,
                                  collection: widget.collection,
                                ),
                              );
                            },
                          ),
                        )
                      else
                        SliverPadding(
                          padding: V2.gutter,
                          sliver: V2MedicineGrid(
                            items: curatedPacks == null
                                ? _listing.items
                                : withFeaturedPacks(
                                    curatedPacks,
                                    _listing.items,
                                  ),
                            presentation: ProductCardPresentation.catalogue,
                            live: live,
                            sliver: true,
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: _listing.loadingMore
                              ? const Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : _listing.nextPage != null
                              ? Center(
                                  child: OutlinedButton.icon(
                                    onPressed: _listing.loadMore,
                                    icon: const Icon(
                                      StitchSymbols.expandMore,
                                      size: 16,
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: V2.of(context).panel,
                                      minimumSize: const Size(0, 40),
                                      shape: const StadiumBorder(),
                                    ),
                                    label: Text(
                                      _listing.moreFailed
                                          ? t(
                                              'بارگیری بیشتر ممکن نشد؛ تلاش دوباره',
                                              'Could not load more. Retry',
                                            )
                                          : t(
                                              'مشاهده بیشتر',
                                              'Load more products',
                                            ),
                                    ),
                                  ),
                                )
                              : const SizedBox(height: 12),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(
    IconData icon,
    String title,
    String body,
    String action,
    VoidCallback callback,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    child: Column(
      children: [
        Icon(icon, size: 40, color: V2.of(context).muted),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: V2.of(context).text(18, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(body, textAlign: TextAlign.center, style: V2.of(context).text(14)),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: callback, child: Text(action)),
      ],
    ),
  );
}

class _RecentSearchPanel extends StatelessWidget {
  const _RecentSearchPanel({
    required this.recent,
    required this.query,
    required this.onSelect,
    required this.onClear,
  });

  final List<String> recent;
  final String query;
  final ValueChanged<String> onSelect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = DariStrings.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t('جستجوهای اخیر', 'Recent searches'),
                style: V2.of(context).text(11, weight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: onClear,
              style: TextButton.styleFrom(textStyle: V2.of(context).text(10)),
              child: Text(t('پاک کردن تاریخچه', 'Clear history')),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final term in recent)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ActionChip(
                    label: Text(term),
                    labelStyle: V2
                        .of(context)
                        .text(11, weight: FontWeight.w600),
                    side: BorderSide(color: V2.of(context).line),
                    shape: const StadiumBorder(),
                    backgroundColor: query.isNotEmpty && term.startsWith(query)
                        ? V2.of(context).tint
                        : V2.of(context).panel,
                    onPressed: () => onSelect(term),
                  ),
                ),
            ],
          ),
        ),
        if (query.isNotEmpty) ...[
          const SizedBox(height: 10),
          Material(
            color: V2.of(context).panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: V2.of(context).line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, term) in recent.take(2).indexed) ...[
                  if (index > 0) Divider(height: 1, color: V2.of(context).line),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 42),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.history, size: 17),
                      trailing: const Icon(Icons.north_west, size: 15),
                      title: Text(
                        term,
                        style: V2.of(context).text(11, weight: FontWeight.w600),
                      ),
                      onTap: () => onSelect(term),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ProductSkeleton extends StatelessWidget {
  const _ProductSkeleton({required this.wide});
  final bool wide;
  @override
  Widget build(BuildContext context) => Semantics(
    label: DariStrings.t('در حال دریافت محصول', 'Loading product'),
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: V2.of(context).line),
          borderRadius: V2.cardRadius,
        ),
        child: wide
            ? Row(
                children: [
                  const SizedBox.square(dimension: 72, child: V2Shimmer()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _block(15),
                        const SizedBox(height: 8),
                        _block(11),
                        const SizedBox(height: 8),
                        _block(13),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 1.5, child: _block()),
                  const SizedBox(height: 12),
                  _block(14),
                  const SizedBox(height: 6),
                  _block(12),
                  const SizedBox(height: 12),
                  _block(16),
                  const SizedBox(height: 6),
                  _block(12),
                ],
              ),
      ),
    ),
  );
  Widget _block([double? height]) => V2Shimmer(height: height);
}
