import 'category_directory_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart'
    show MainScaffold, CustomerDestination, SkeletonBox;
import '../../presentation/v2/bidi.dart';
import '../../presentation/v2/tokens.dart';
import 'catalog_search_header.dart';
import '../../presentation/v2/offline_state.dart';
import 'categories_repository.dart';
import 'home_category_presentation.dart';

String _normalized(String value) => value
    .toLowerCase()
    .trim()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('\u200c', ' ');
bool categoryMatches(Category category, String query) {
  final needle = _normalized(query);
  return [
    category.name,
    category.nameDari,
    category.slug,
    homeCategoryLabel(category),
  ].any((label) => _normalized(label).contains(needle));
}

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});
  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  DirectoryGroup? selectedGroup;
  String t(String fa, String en) => DariStrings.tForLanguage(
    Localizations.localeOf(context).languageCode,
    fa,
    en,
  );
  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      ref.invalidate(v2CategoriesProvider);
      await ref.read(v2CategoriesProvider.future);
    } catch (_) {
      // Provider state renders actionable copy, never a raw exception.
    }
  }

  void _filter(String _) {
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _open(Category category) {
    FocusManager.instance.primaryFocus?.unfocus();
    context.push(
      Uri(
        path: '/search',
        queryParameters: {'category': category.slug},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(v2CategoriesProvider);
    return MainScaffold(
      destination: CustomerDestination.categories,
      onOfflineRetry: _refresh,
      hasUsableContent: categories.asData?.value.isNotEmpty ?? false,
      child: Scaffold(
        appBar: CatalogSearchHeader(
          title: t('دسته‌بندی‌ها', 'Categories'),
          searchHint: t('جستجوی دسته‌ها', 'Search categories'),
          fallback: '/catalogue',
          fieldKey: const Key('categories-search'),
          controller: _search,
          focusNode: _focus,
          onChanged: _filter,
          onSubmitted: (_) => _focus.unfocus(),
          actions: const [CatalogCartAction()],
        ),
        body: ref.watch(offlineProvider) && categories.hasError
            ? V2OfflineState(
                onRetry: () {
                  _refresh();
                },
              )
            : Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        key: const PageStorageKey('v2-categories-scroll'),
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(13, 2, 13, 24),
                        children: [
                          categories.when(
                            skipLoadingOnRefresh: false,
                            loading: () => Semantics(
                              label: t(
                                'در حال بارگذاری دسته‌بندی‌ها',
                                'Loading categories',
                              ),
                              child: const _CategoriesSkeleton(),
                            ),
                            error: (error, _) {
                              final offline =
                                  error is ApiException &&
                                  error.statusCode == null;
                              return _state(
                                icon: offline
                                    ? Icons.wifi_off_outlined
                                    : Icons.cloud_off_outlined,
                                iconColor: offline
                                    ? V2.muted
                                    : const Color(0xFFA95050),
                                title: offline
                                    ? t(
                                        'اتصال اینترنت در دسترس نیست',
                                        'You’re offline',
                                      )
                                    : t(
                                        'دسته‌بندی‌ها بارگذاری نشد',
                                        'Categories could not be loaded',
                                      ),
                                body: t(
                                  'اتصال را بررسی کنید و دوباره تلاش کنید.',
                                  'Check your connection and try again.',
                                ),
                                action: t('تلاش دوباره', 'Retry'),
                                onAction: _refresh,
                              );
                            },
                            data: (items) {
                              if (items.isEmpty) {
                                return _state(
                                  icon: Icons.category_outlined,
                                  title: t(
                                    'هنوز دسته‌بندی موجود نیست',
                                    'No categories yet',
                                  ),
                                  body: t(
                                    'برای محصولات تازه دوباره سر بزنید.',
                                    'Check back for new products.',
                                  ),
                                  action: t('تازه‌سازی', 'Refresh'),
                                  onAction: _refresh,
                                );
                              }
                              final matches = items
                                  .where(
                                    (c) => categoryMatches(c, _search.text),
                                  )
                                  .toList();
                              if (matches.isEmpty) {
                                return _state(
                                  icon: Icons.search_off,
                                  title: t(
                                    'دسته‌بندی پیدا نشد',
                                    'No matching categories',
                                  ),
                                  body: t(
                                    'نام دیگری را جستجو کنید.',
                                    'Try another category name.',
                                  ),
                                  action: t('پاک کردن جستجو', 'Clear search'),
                                  onAction: () {
                                    _search.clear();
                                    _filter('');
                                  },
                                );
                              }
                              final groups = matches
                                  .map((c) => categoryGroup(c.slug))
                                  .toSet();
                              final active = groups.contains(selectedGroup)
                                  ? selectedGroup
                                  : null;
                              final visible = matches
                                  .where(
                                    (c) =>
                                        active == null ||
                                        categoryGroup(c.slug) == active,
                                  )
                                  .toList();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_search.text.trim().isEmpty &&
                                      groups.length > 1) ...[
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          for (final g in <DirectoryGroup?>[
                                            null,
                                            ...DirectoryGroup.values.where(
                                              groups.contains,
                                            ),
                                          ])
                                            Padding(
                                              padding:
                                                  const EdgeInsetsDirectional.only(
                                                    end: 6,
                                                  ),
                                              child: ChoiceChip(
                                                selected: g == active,
                                                selectedColor: V2.action,
                                                backgroundColor: Colors.white,
                                                shape: const StadiumBorder(),
                                                side: BorderSide(
                                                  color: g == active
                                                      ? V2.action
                                                      : V2.line,
                                                ),
                                                labelStyle: V2.text(
                                                  12,
                                                  color: g == active
                                                      ? Colors.white
                                                      : V2.ink,
                                                  weight: FontWeight.w600,
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                showCheckmark: false,
                                                label: Text(
                                                  g?.label ?? t('همه', 'All'),
                                                ),
                                                onSelected: (_) => setState(
                                                  () => selectedGroup = g,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  if (_search.text.trim().isEmpty &&
                                      matches.any(
                                        (c) => c.slug == 'antibiotic',
                                      )) ...[
                                    _customerDirectory(visible, active),
                                    ExpansionTile(
                                      title: Text(
                                        t(
                                          'همهٔ دسته‌های طبی',
                                          'All clinical categories',
                                        ),
                                        style: V2.text(
                                          14,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      children: [_rows(visible)],
                                    ),
                                  ] else
                                    _rows(
                                      _search.text.trim().isNotEmpty
                                          ? matches
                                          : visible,
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _label(Category c) {
    final label = homeCategoryLabel(c);
    return Text(
      label,
      textDirection: searchTextDirection(label, Directionality.of(context)),
      textAlign: Directionality.of(context) == TextDirection.rtl
          ? TextAlign.right
          : TextAlign.left,
      style: V2.text(15, weight: FontWeight.w600, color: V2.ink),
    );
  }

  Widget _customerDirectory(List<Category> items, DirectoryGroup? active) {
    final bySlug = {for (final c in items) c.slug: c};
    final groups = [
      if ((active == null || active == DirectoryGroup.medicines) &&
          ref.watch(directoryDispensingAvailability(true)).value == true)
        (
          'rx-department',
          t('دواهای نسخه‌ای', 'Prescription medicines'),
          t(
            'بسته‌هایی که به نسخه نیاز دارند.',
            'Packs that require a prescription.',
          ),
          '/search?shopper_category=medicines&prescription=rx',
        ),
      if ((active == null || active == DirectoryGroup.medicines) &&
          ref.watch(directoryDispensingAvailability(false)).value == true)
        (
          'otc-department',
          t('دواهای بدون نسخه', 'Non-prescription medicines'),
          t(
            'دواهای تأییدشده برای عرضه بدون نسخه.',
            'Packs cleared for non-prescription supply.',
          ),
          '/search?shopper_category=medicines&prescription=otc',
        ),
      (
        'antibiotic',
        t('دواها', 'Medicines'),
        t(
          'بسته‌های دوا و شرایط عرضه را ببینید.',
          'Explore medicine packs and dispensing requirements.',
        ),
        '/search?shopper_category=medicines',
      ),
      (
        'dietary-supplement',
        shopperLabel('vitamins-supplements'),
        t(
          'مکمل‌های ویتامینی و معدنی.',
          'Browse vitamin and mineral supplements.',
        ),
        '/search?shopper_category=vitamins-supplements',
      ),
      (
        'pain-relief',
        t('تسکین درد', 'Pain relief'),
        t(
          'شکل و قوت محصولات موجود را مقایسه کنید.',
          'Compare the forms and strengths available.',
        ),
        '/search?category=pain-relief',
      ),
      (
        'proton-pump-inhabitor-ppi',
        t('صحت دستگاه هاضمه', 'Digestive health'),
        t(
          'بسته‌های دواهای کاهش‌دهندهٔ اسید معده.',
          'Browse proton pump inhibitor packs.',
        ),
        '/search?category=proton-pump-inhabitor-ppi',
      ),
      (
        'calcium-channel-blockers-ccbs',
        t('قلب و فشار خون', 'Heart & blood pressure'),
        t(
          'دواهای دستهٔ مسدودکننده‌های کانال کلسیم.',
          'Browse calcium channel blockers.',
        ),
        '/search?category=calcium-channel-blockers-ccbs',
      ),
      (
        'kidney-stones',
        t('صحت کلیه', 'Kidney health'),
        t(
          'محصولات دستهٔ سنگ کلیه.',
          'Explore products in the kidney stones category.',
        ),
        '/search?category=kidney-stones',
      ),
      for (final c in items.where(
        (c) =>
            c.slug == 'personal-care' ||
            c.slug == 'skin-care' ||
            categoryGroup(c.slug) == DirectoryGroup.baby ||
            categoryGroup(c.slug) == DirectoryGroup.devices,
      ))
        (
          c.slug,
          homeCategoryLabel(c),
          categoryPurpose(c),
          Uri(
            path: '/search',
            queryParameters: {'category': c.slug},
          ).toString(),
        ),
    ];
    return Column(
      children: [
        for (final entry in groups)
          if (bySlug.containsKey(entry.$1) || entry.$1.endsWith('-department'))
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Material(
                color: Colors.white,
                elevation: 1,
                shadowColor: const Color(0x201c3f80),
                borderRadius: BorderRadius.circular(15),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('directory-${entry.$1}'),
                  onTap: () => context.push(entry.$4),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(8, 7, 12, 7),
                    child: Row(
                      children: [
                        DirectoryArt(
                          categoryGroup(entry.$1),
                          slug: entry.$1,
                          size: 66,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.$2,
                                style: V2.text(
                                  15,
                                  weight: FontWeight.w700,
                                  color: V2.ink,
                                ),
                              ),
                              Text(
                                entry.$3,
                                style: V2.text(
                                  12,
                                  color: V2.muted,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: V2.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _rows(List<Category> items) => Column(
    children: [
      for (final c in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Material(
            color: Colors.white,
            elevation: 1,
            shadowColor: const Color(0x201c3f80),
            borderRadius: BorderRadius.circular(15),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('category-${c.slug}'),
              onTap: () => _open(c),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(8, 7, 12, 7),
                child: Row(
                  children: [
                    DirectoryArt(categoryGroup(c.slug), slug: c.slug, size: 66),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label(c),
                          const SizedBox(height: 2),
                          Text(
                            categoryPurpose(c),
                            style: V2.text(12, color: V2.muted, height: 1.28),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: V2.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
  Widget _state({
    required IconData icon,
    Color iconColor = V2.action,
    required String title,
    required String body,
    required String action,
    required VoidCallback onAction,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 36, color: iconColor),
        const SizedBox(height: 16),
        Text(
          title,
          style: V2.text(18, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 8),
        Text(body, style: V2.text(14, color: V2.muted)),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: onAction, child: Text(action)),
      ],
    ),
  );
}

class _CategoriesSkeleton extends StatelessWidget {
  const _CategoriesSkeleton();
  @override
  Widget build(BuildContext context) => Column(
    key: const Key('categories-loading'),
    children: [
      for (var i = 0; i < 7; i++)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SkeletonBox(width: 66, height: 66),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 16)),
            ],
          ),
        ),
    ],
  );
}
