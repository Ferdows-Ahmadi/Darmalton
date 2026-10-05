import 'package:cached_network_image/cached_network_image.dart';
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
import '../../presentation/v2/top_bar.dart';
import '../../presentation/v2/category_identity.dart';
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
  String t(String fa, String en) => DariStrings.tForLanguage(
    Localizations.localeOf(context).languageCode,
    fa,
    en,
  );
  @override
  void dispose() {
    _search.dispose();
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
        appBar: const V2CustomerTopBar(),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                key: const Key('categories-search'),
                controller: _search,
                textDirection: searchTextDirection(
                  _search.text,
                  Directionality.of(context),
                ),
                onChanged: _filter,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: t('جستجوی دسته‌بندی‌ها', 'Search categories'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: t('پاک کردن', 'Clear search'),
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _filter('');
                          },
                        ),
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  key: const PageStorageKey('v2-categories-scroll'),
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Text(
                      t('دسته‌بندی‌ها', 'Categories'),
                      style: V2.text(
                        24,
                        weight: FontWeight.w700,
                        color: V2.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t(
                        'محصولات صحی را بر اساس دسته پیدا کنید.',
                        'Find health products by category.',
                      ),
                      style: V2.text(14, color: V2.muted),
                    ),
                    const SizedBox(height: 20),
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
                            error is ApiException && error.statusCode == null;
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
                            .where((c) => categoryMatches(c, _search.text))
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
                        if (_search.text.trim().isNotEmpty) {
                          return _rows(matches);
                        }
                        final primary = matches.take(6).toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LayoutBuilder(
                              builder: (context, box) {
                                final columns =
                                    box.maxWidth < 280 ||
                                        MediaQuery.textScalerOf(
                                              context,
                                            ).scale(14) >
                                            20
                                    ? 1
                                    : 2;
                                return Column(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < primary.length;
                                      i += columns
                                    )
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 10,
                                        ),
                                        child: IntrinsicHeight(
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              for (
                                                var j = i;
                                                j < i + columns;
                                                j++
                                              ) ...[
                                                if (j > i)
                                                  const SizedBox(width: 10),
                                                Expanded(
                                                  child: j < primary.length
                                                      ? _tile(primary[j], j)
                                                      : const SizedBox(),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            if (matches.length > primary.length) ...[
                              const SizedBox(height: 14),
                              Text(
                                t('دسته‌بندی‌های بیشتر', 'More categories'),
                                style: V2.text(
                                  18,
                                  weight: FontWeight.w700,
                                  color: V2.ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _rows(matches.skip(primary.length).toList()),
                            ],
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

  Widget _tile(Category c, int index) => Material(
    color: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: V2.cardRadius,
      side: BorderSide(color: V2.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: ValueKey('category-${c.slug}'),
      onTap: () => _open(c),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CategoryVisual(category: c, large: true, index: index),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _label(c)),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_ios, size: 12, color: V2.muted),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  Widget _rows(List<Category> items) => Column(
    children: [
      for (final c in items)
        Column(
          children: [
            InkWell(
              key: ValueKey('category-${c.slug}'),
              onTap: () => _open(c),
              borderRadius: V2.cardRadius,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 2,
                ),
                child: Row(
                  children: [
                    _CategoryVisual(category: c),
                    const SizedBox(width: 12),
                    Expanded(child: _label(c)),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: V2.muted,
                    ),
                  ],
                ),
              ),
            ),
            if (c != items.last) const Divider(height: 1, color: V2.line),
          ],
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

class _CategoryVisual extends ConsumerWidget {
  const _CategoryVisual({
    required this.category,
    this.large = false,
    this.index = 0,
  });
  final Category category;
  final bool large;
  final int index;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final icon = switch (category.slug) {
      'proton-pump-inhabitor-ppi' => Icons.medication_liquid_outlined,
      'anaerobic-bacteria' => Icons.science_outlined,
      'appiteite' => Icons.restaurant_outlined,
      'brain-improve' => Icons.psychology_outlined,
      'calcium-channel-blockers-ccbs' => Icons.monitor_heart_outlined,
      'herbal-and-nutracatical-dietary-suppelments' => Icons.eco_outlined,
      'netritional-and-mineral-suppelment-tonics' => Icons.local_drink_outlined,
      'nutrition-and-dietary-supplements' => Icons.spa_outlined,
      _ => homeCategoryIcon(category.slug),
    };
    final accent = categoryAccent(category.slug);
    final fallback = Icon(icon, color: accent, size: large ? 29 : 23);
    return ExcludeSemantics(
      child: Container(
        width: large ? 52 : 40,
        height: large ? 52 : 40,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(large ? 16 : 12),
          color: accent.withValues(alpha: .13),
        ),
        child: category.imageUrl.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: ref
                    .read(apiEndpointManagerProvider)
                    .resolvePublicApiUrl(category.imageUrl),
                fit: BoxFit.contain,
                fadeInDuration: Duration.zero,
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class _CategoriesSkeleton extends StatelessWidget {
  const _CategoriesSkeleton();
  @override
  Widget build(BuildContext context) => Column(
    key: const Key('categories-loading'),
    children: [
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(child: SkeletonBox(height: 118)),
              SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 118)),
            ],
          ),
        ),
      const SizedBox(height: 16),
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              SkeletonBox(width: 40, height: 40),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 16)),
            ],
          ),
        ),
    ],
  );
}
