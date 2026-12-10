import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/strings.dart';
import '../features/catalog/home_category_presentation.dart';
import '../presentation/v2/tokens.dart';

/// Native review body only. The normal Categories route is deliberately intact.
/// Data and request state come from the caller; this widget never fetches or
/// generates catalogue records. [onOpen] receives the original category ID.
class CompletionCategories extends StatefulWidget {
  const CompletionCategories({
    required this.categories,
    required this.onOpen,
    required this.onRetry,
    this.loading = false,
    this.error,
    this.onBrowseAll,
    this.cataloguePreview,
    super.key,
  });

  final List<Category> categories;
  final bool loading;
  final Object? error;
  final ValueChanged<Category> onOpen;
  final VoidCallback onRetry;
  final VoidCallback? onBrowseAll;
  final Widget? cataloguePreview;

  @override
  State<CompletionCategories> createState() => _CompletionCategoriesState();
}

class _CompletionCategoriesState extends State<CompletionCategories> {
  final _search = TextEditingController();

  String t(String fa, String en) => DariStrings.tForLanguage(
    Localizations.localeOf(context).languageCode,
    fa,
    en,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Category category) {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onOpen(category);
  }

  void _clear() {
    _search.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final categories = widget.categories
        .where((category) => seen.add(category.id))
        .toList(growable: false);
    final query = _normalized(_search.text);
    final matches = categories
        .where((category) {
          return [
            category.name,
            category.nameDari,
            category.slug,
            homeCategoryLabel(category),
          ].any((name) => _normalized(name).contains(query));
        })
        .toList(growable: false);
    final hasContent = categories.isNotEmpty;
    final offline =
        widget.error is ApiException &&
        (widget.error! as ApiException).statusCode == null;

    return CustomScrollView(
      key: const PageStorageKey('completion-categories-scroll'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          sliver: SliverList.list(
            children: [
              Text(
                t('دسته‌بندی‌ها', 'Categories'),
                style: V2.text(25, weight: FontWeight.w700, color: V2.ink),
              ),
              const SizedBox(height: 2),
              Text(
                t(
                  'دوا و محصولات صحی را پیدا کنید.',
                  'Find medicines and health products.',
                ),
                style: V2.text(13, color: V2.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('completion-categories-search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: t('جستجوی دسته‌بندی‌ها', 'Search categories'),
                  prefixIcon: const Icon(Icons.search, color: V2.action),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          key: const Key('completion-categories-clear'),
                          tooltip: t('پاک کردن جستجو', 'Clear search'),
                          onPressed: _clear,
                          icon: const Icon(Icons.close, size: 20),
                        ),
                  filled: true,
                  fillColor: V2.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: const OutlineInputBorder(
                    borderSide: BorderSide(color: V2.line),
                    borderRadius: V2.cardRadius,
                  ),
                ),
                style: V2.text(14, color: V2.ink),
              ),
              if (widget.loading && hasContent) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  key: const Key('completion-categories-refresh'),
                  minHeight: 2,
                  semanticsLabel: t(
                    'به‌روزرسانی دسته‌بندی‌ها',
                    'Refreshing categories',
                  ),
                  color: V2.action,
                  backgroundColor: V2.line,
                ),
              ],
              if (widget.error != null && hasContent) ...[
                const SizedBox(height: 10),
                _InlineRetry(
                  message: t(
                    'به‌روزرسانی انجام نشد. دوباره تلاش کنید.',
                    'Couldn’t refresh. Please retry.',
                  ),
                  retryLabel: t('تلاش دوباره', 'Retry'),
                  onRetry: widget.onRetry,
                ),
              ],
              if (widget.loading && !hasContent) ...[
                const SizedBox(height: 20),
                _CategoryLoading(
                  label: t(
                    'در حال بارگذاری دسته‌بندی‌ها',
                    'Loading categories',
                  ),
                ),
              ] else if (widget.error != null && !hasContent) ...[
                _CategoryState(
                  key: const Key('completion-categories-error'),
                  icon: offline
                      ? Icons.cloud_off_outlined
                      : Icons.error_outline_rounded,
                  iconColor: offline ? V2.muted : V2.danger,
                  title: offline
                      ? t(
                          'دسترسی به فهرست ممکن نیست',
                          'Can’t reach the catalogue',
                        )
                      : t(
                          'دسته‌بندی‌ها بارگذاری نشد',
                          'Couldn’t load categories',
                        ),
                  description: t(
                    'دوباره تلاش کنید تا دسته‌بندی‌ها نمایش داده شوند.',
                    'Retry to load the available categories.',
                  ),
                  action: t('تلاش دوباره', 'Retry'),
                  onAction: widget.onRetry,
                ),
              ] else if (!hasContent) ...[
                _CategoryState(
                  key: const Key('completion-categories-empty'),
                  icon: Icons.grid_view_outlined,
                  title: t(
                    'هنوز دسته‌بندی موجود نیست',
                    'No categories available yet',
                  ),
                  description: t(
                    'برای دیدن محصولات، فهرست دواها را باز کنید.',
                    'Browse the catalogue to find available products.',
                  ),
                  action: widget.onBrowseAll == null
                      ? t('تلاش دوباره', 'Retry')
                      : t('مشاهده محصولات', 'Browse products'),
                  onAction: widget.onBrowseAll ?? widget.onRetry,
                ),
              ] else if (matches.isEmpty) ...[
                _CategoryState(
                  key: const Key('completion-categories-no-matches'),
                  icon: Icons.search_off_outlined,
                  title: t('دسته‌بندی پیدا نشد', 'No matching categories'),
                  description: t(
                    'نام دیگری را جستجو کنید یا جستجو را پاک کنید.',
                    'Try another name or clear your search.',
                  ),
                  action: t('پاک کردن جستجو', 'Clear search'),
                  onAction: _clear,
                ),
              ] else ...[
                if (query.isEmpty) ...[
                  const SizedBox(height: 18),
                  _CategoryShortcuts(
                    categories: categories.take(6).toList(growable: false),
                    onOpen: _open,
                  ),
                  const SizedBox(height: 18),
                ] else
                  const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        query.isEmpty
                            ? t('همه دسته‌بندی‌ها', 'All categories')
                            : t('نتایج جستجو', 'Search results'),
                        style: V2.text(
                          17,
                          weight: FontWeight.w700,
                          color: V2.ink,
                        ),
                      ),
                    ),
                    if (widget.onBrowseAll != null)
                      Flexible(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            key: const Key('completion-categories-browse-all'),
                            onPressed: widget.onBrowseAll,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            child: Text(
                              t('مشاهده محصولات', 'Browse products'),
                              textAlign: TextAlign.center,
                              style: V2.text(
                                12,
                                weight: FontWeight.w600,
                                color: V2.action,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        if (hasContent && matches.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: matches.length,
              itemBuilder: (_, index) => _CategoryRow(
                category: matches[index],
                first: index == 0,
                last: index == matches.length - 1,
                onOpen: _open,
              ),
            ),
          ),
        if (widget.cataloguePreview != null && hasContent && query.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            sliver: SliverToBoxAdapter(child: widget.cataloguePreview),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

String _normalized(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('\u200c', ' ');

// Same local discovery colors as the approved Home shortcuts, never clinical
// status roles or category-membership inference.
(Color, Color) _colors(String slug) => switch (slug) {
  'antibacterial' => (const Color(0xFFFFCCD0), const Color(0xFFBA3048)),
  'antibiotic' => (const Color(0xFFBDDDFF), const Color(0xFF2261DA)),
  'dietary-supplement' => (const Color(0xFFDDC9FF), const Color(0xFF7530C6)),
  'iron-supplement' ||
  'iron-supplements' => (const Color(0xFFFFDF9A), const Color(0xFFB96308)),
  'kidney-stones' => (const Color(0xFFA7EDEB), const Color(0xFF087D89)),
  _ => (const Color(0xFFABF0D9), const Color(0xFF087D76)),
};

class _CategoryShortcuts extends StatelessWidget {
  const _CategoryShortcuts({required this.categories, required this.onOpen});
  final List<Category> categories;
  final ValueChanged<Category> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, _) {
      final scale = MediaQuery.textScalerOf(context).scale(12.5) / 12.5;
      // These are independently swipeable shortcuts, not six compressed cells.
      // Give ordinary English words enough room, then grow with text scaling.
      final width = 84.0 * scale;
      final labels = categories.map(homeCategoryLabel).toList(growable: false);
      var labelHeight = 0.0;
      for (final label in labels) {
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: V2.text(
              12.5,
              weight: FontWeight.w600,
              color: V2.ink,
              height: 1.25,
            ),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: width);
        if (painter.height > labelHeight) labelHeight = painter.height;
        painter.dispose();
      }
      return SizedBox(
        height: 48 + labelHeight,
        child: ListView.separated(
          key: const PageStorageKey('completion-category-shortcuts'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: categories.length,
          separatorBuilder: (_, _) => const SizedBox(width: 4),
          itemBuilder: (_, index) {
            final category = categories[index];
            final colors = _colors(category.slug);
            return SizedBox(
              width: width,
              child: Tooltip(
                message: labels[index],
                excludeFromSemantics: true,
                child: Semantics(
                  button: true,
                  label: labels[index],
                  excludeSemantics: true,
                  child: InkWell(
                    key: ValueKey(
                      'completion-category-shortcut-${category.id}',
                    ),
                    borderRadius: V2.cardRadius,
                    onTap: () => onOpen(category),
                    child: Column(
                      children: [
                        _CategoryCircle(category: category, colors: colors),
                        const SizedBox(height: 6),
                        Text(
                          labels[index],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: V2.text(
                            12.5,
                            weight: FontWeight.w600,
                            color: V2.ink,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

class _CategoryCircle extends StatelessWidget {
  const _CategoryCircle({required this.category, required this.colors});
  final Category category;
  final (Color, Color) colors;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: colors.$1.withValues(alpha: .42),
      shape: BoxShape.circle,
    ),
    child: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: colors.$1, shape: BoxShape.circle),
      child: Icon(homeCategoryIcon(category.slug), color: colors.$2, size: 20),
    ),
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.first,
    required this.last,
    required this.onOpen,
  });
  final Category category;
  final bool first;
  final bool last;
  final ValueChanged<Category> onOpen;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.vertical(
      top: first ? const Radius.circular(12) : Radius.zero,
      bottom: last ? const Radius.circular(12) : Radius.zero,
    );
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: V2.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('completion-category-${category.id}'),
        onTap: () => onOpen(category),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              ExcludeSemantics(
                child: _CategoryCircle(
                  category: category,
                  colors: _colors(category.slug),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  homeCategoryLabel(category),
                  style: V2.text(14, weight: FontWeight.w600, color: V2.ink),
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left
                    : Icons.chevron_right,
                textDirection: TextDirection.ltr,
                color: V2.muted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineRetry extends StatelessWidget {
  const _InlineRetry({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(message, style: V2.text(12, color: V2.muted)),
      ),
      TextButton(onPressed: onRetry, child: Text(retryLabel)),
    ],
  );
}

class _CategoryState extends StatelessWidget {
  const _CategoryState({
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
    required this.onAction,
    this.iconColor = V2.muted,
    super.key,
  });
  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: V2.surface,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 28),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: V2.text(18, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 6),
        Text(
          description,
          textAlign: TextAlign.center,
          style: V2.text(13, color: V2.muted),
        ),
        const SizedBox(height: 18),
        OutlinedButton(onPressed: onAction, child: Text(action)),
      ],
    ),
  );
}

/// One controller for the entire loading body, static under reduced motion and
/// paused off-route/in the background. Its existence follows real request state.
class _CategoryLoading extends StatefulWidget {
  const _CategoryLoading({required this.label});
  final String label;

  @override
  State<_CategoryLoading> createState() => _CategoryLoadingState();
}

class _CategoryLoadingState extends State<_CategoryLoading>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _active = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    if (_active &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    key: const Key('completion-categories-loading'),
    label: widget.label,
    liveRegion: true,
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-2 + 4 * _controller.value, 0),
            end: Alignment(-1 + 4 * _controller.value, 0),
            colors: const [V2.surface, V2.line, V2.surface],
          ).createShader(bounds),
          child: child,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var index = 0; index < 6; index++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Column(
                        children: [
                          const _LoadingBlock(
                            width: 40,
                            height: 40,
                            circle: true,
                          ),
                          const SizedBox(height: 8),
                          const _LoadingBlock(height: 11),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            const _LoadingBlock(width: 130, height: 18),
            const SizedBox(height: 14),
            for (var index = 0; index < 5; index++)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    _LoadingBlock(width: 40, height: 40, circle: true),
                    SizedBox(width: 12),
                    Expanded(child: _LoadingBlock(height: 16)),
                    SizedBox(width: 40),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _LoadingBlock extends StatelessWidget {
  const _LoadingBlock({required this.height, this.width, this.circle = false});
  final double height;
  final double? width;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: V2.surface,
      borderRadius: BorderRadius.circular(circle ? 40 : 5),
    ),
  );
}
