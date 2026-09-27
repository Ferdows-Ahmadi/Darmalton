import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/top_bar.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/bidi.dart';
import 'home_category_presentation.dart';
import 'listing_controller.dart';
import 'listing_filters.dart';

class SearchResultsScreen extends ConsumerStatefulWidget {
  const SearchResultsScreen({
    this.initialCategory = '',
    this.initialQuery = '',
    this.initialManufacturer = '',
    this.initialPrescriptionRequired,
    super.key,
  });
  final String initialCategory, initialQuery, initialManufacturer;
  final bool? initialPrescriptionRequired;
  @override
  ConsumerState<SearchResultsScreen> createState() =>
      _SearchResultsScreenState();
}

class _SearchResultsScreenState extends ConsumerState<SearchResultsScreen> {
  late final _search = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final ListingController _listing;
  String t(String fa, String en) => DariStrings.tForLanguage(
    Localizations.localeOf(context).languageCode,
    fa,
    en,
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
          search: widget.initialQuery.trim(),
          category: widget.initialCategory,
          manufacturer: widget.initialManufacturer,
          prescriptionRequired: widget.initialPrescriptionRequired,
        ),
      );
    });
    _listing.addListener(_changed);
    _scroll.addListener(_nearEnd);
  }

  @override
  void didUpdateWidget(covariant SearchResultsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery ||
        oldWidget.initialCategory != widget.initialCategory ||
        oldWidget.initialManufacturer != widget.initialManufacturer ||
        oldWidget.initialPrescriptionRequired !=
            widget.initialPrescriptionRequired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _search.text = widget.initialQuery;
        _apply(
          CatalogueQuery(
            search: widget.initialQuery.trim(),
            category: widget.initialCategory,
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
    if (_scroll.position.extentAfter < 400 && !_listing.moreFailed) {
      _listing.loadMore();
    }
  }

  void _apply(CatalogueQuery query, {bool debounce = false}) {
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
      builder: (_) => ListingFilters(query: _listing.query),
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
                style: V2.text(20, weight: FontWeight.w700),
              ),
            ),
            for (final entry in listingSortLabels.entries)
              ListTile(
                title: Text(entry.value),
                trailing: _listing.query.ordering == entry.key
                    ? const Icon(Icons.check, color: V2.action)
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
    final recent = ref.watch(recentSearchesProvider).value ?? <String>[];
    final categories = ref.watch(categoriesProvider).value ?? [];
    final brands = ref.watch(manufacturersProvider).value ?? [];
    final category = categories.where((c) => c.slug == q.category).firstOrNull;
    final brand = brands.where((b) => b.id == q.manufacturer).firstOrNull;
    final live = !_listing.offline && !ref.watch(offlineProvider);
    final chips = <(String, VoidCallback)>[
      if (q.category.isNotEmpty)
        (
          category == null ? q.category : homeCategoryLabel(category),
          () => _apply(copyListingQuery(q, category: '')),
        ),
      if (q.manufacturer.isNotEmpty)
        (
          brand?.name ?? t('تولیدکننده انتخاب‌شده', 'Selected manufacturer'),
          () => _apply(copyListingQuery(q, manufacturer: '')),
        ),
      if (q.inStock == true)
        (
          t('فقط موجود', 'In stock'),
          () => _apply(copyListingQuery(q, clearStock: true)),
        ),
      if (q.prescriptionRequired != null)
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
    return MainScaffold(
      destination: CustomerDestination.categories,
      onOfflineRetry: () => _apply(_listing.query),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: const V2Wordmark(),
          centerTitle: true,
          leading: IconButton(
            tooltip: t('بازگشت', 'Back'),
            icon: const BackButtonIcon(),
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/catalogue'),
          ),
          actions: [
            IconButton(
              tooltip: t('سبد خرید', 'Cart'),
              icon: const Icon(Icons.shopping_cart_outlined),
              onPressed: () => context.push('/cart'),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: TextField(
                key: const Key('listing-search'),
                controller: _search,
                textDirection: searchTextDirection(
                  _search.text,
                  Directionality.of(context),
                ),
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                onChanged: _typed,
                onEditingComplete: () {},
                onSubmitted: _submit,
                decoration: InputDecoration(
                  hintText: t(
                    'جستجوی دوا، محصول یا برند',
                    'Search medicines, products, brands',
                  ),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: t('پاک کردن', 'Clear search'),
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _apply(_withSearch(''));
                            _focus.requestFocus();
                          },
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('listing-filter'),
                      onPressed: _filters,
                      icon: const Icon(Icons.tune, size: 18),
                      label: Text(t('فیلتر', 'Filter')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('listing-sort'),
                      onPressed: _sort,
                      icon: const Icon(Icons.swap_vert, size: 18),
                      label: Text(t('مرتب‌سازی', 'Sort')),
                    ),
                  ),
                ],
              ),
            ),
            if (chips.isNotEmpty)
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
                  final columns =
                      box.maxWidth < 300 ||
                          MediaQuery.textScalerOf(context).scale(14) > 19
                      ? 1
                      : 2;
                  final cardWidth =
                      (box.maxWidth - 32 - (columns - 1) * 10) / columns;
                  return CustomScrollView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.manual,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('محصولات دارویی', 'Medicines & health'),
                                style: V2.text(
                                  24,
                                  weight: FontWeight.w700,
                                  color: V2.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Semantics(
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
                                          '${_number(_listing.count)} products found',
                                        ),
                                  style: V2.text(13, color: V2.muted),
                                ),
                              ),
                              if (q.ordering != 'name')
                                Text(
                                  listingSortLabels[q.ordering]!,
                                  style: V2.text(12, color: V2.action),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (q.search.isEmpty && recent.isNotEmpty)
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 48,
                            child: ListView(
                              padding: V2.gutter,
                              scrollDirection: Axis.horizontal,
                              children: [
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 8,
                                  ),
                                  child: Center(
                                    child: Text(
                                      t('جستجوهای اخیر', 'Recent searches'),
                                      style: V2.text(12),
                                    ),
                                  ),
                                ),
                                for (final term in recent)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 6,
                                    ),
                                    child: ActionChip(
                                      label: Text(term),
                                      onPressed: () {
                                        _search.text = term;
                                        _apply(_withSearch(term));
                                      },
                                    ),
                                  ),
                                IconButton(
                                  tooltip: t(
                                    'پاک کردن جستجوهای اخیر',
                                    'Clear recent searches',
                                  ),
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => ref
                                      .read(recentSearchesProvider.notifier)
                                      .clear(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_listing.loading)
                        SliverPadding(
                          padding: V2.gutter,
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  mainAxisExtent: cardWidth / 1.5 + 136,
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (_, _) => const _ProductSkeleton(),
                              childCount: 6,
                            ),
                          ),
                        )
                      else if (_listing.failed)
                        SliverToBoxAdapter(
                          child: _message(
                            _listing.offline
                                ? Icons.cloud_off_outlined
                                : Icons.error_outline,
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
                            t(
                              'عبارت کوتاه‌تر یا فیلترهای دیگری را امتحان کنید.',
                              'Try a shorter search or different filters.',
                            ),
                            t(
                              'پاک کردن جستجو و فیلترها',
                              'Clear search and filters',
                            ),
                            () {
                              _search.clear();
                              _apply(const CatalogueQuery());
                            },
                          ),
                        )
                      else
                        SliverPadding(
                          padding: V2.gutter,
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  mainAxisExtent: v2ProductHeight(
                                    context,
                                    cardWidth,
                                    _listing.items,
                                    live: live,
                                  ),
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (_, i) => V2ProductCard(
                                key: ValueKey(_listing.items[i].id),
                                medicine: _listing.items[i],
                                live: live,
                              ),
                              childCount: _listing.items.length,
                            ),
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
                              ? OutlinedButton(
                                  onPressed: _listing.loadMore,
                                  child: Text(
                                    _listing.moreFailed
                                        ? t(
                                            'بارگیری بیشتر ممکن نشد؛ تلاش دوباره',
                                            'Could not load more. Retry',
                                          )
                                        : t(
                                            'محصولات بیشتر',
                                            'Load more products',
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
        Icon(icon, size: 40, color: V2.muted),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: V2.text(18, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(body, textAlign: TextAlign.center, style: V2.text(14)),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: callback, child: Text(action)),
      ],
    ),
  );
}

class _ProductSkeleton extends StatelessWidget {
  const _ProductSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: DariStrings.t('در حال دریافت محصول', 'Loading product'),
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: V2.line),
          borderRadius: V2.cardRadius,
        ),
        child: Column(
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
  Widget _block([double? height]) => Container(
    height: height,
    decoration: BoxDecoration(
      color: V2.surface,
      borderRadius: BorderRadius.circular(5),
    ),
  );
}
