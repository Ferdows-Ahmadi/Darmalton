import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'exact_medicines.dart';
import 'package:go_router/go_router.dart';
import '../../presentation/v2/money.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/product_card.dart';
import '../../presentation/v2/workflow_header.dart';
import '../../presentation/v2/tokens.dart';

class FavoriteProducts {
  const FavoriteProducts(this.items, this.live);
  final List<Medicine> items;
  final bool live;
}

/// Resolve the saved pack IDs against current prices and inventory.
final favoriteProductsProvider = FutureProvider<FavoriteProducts>((ref) async {
  ref.watch(pricingRevisionProvider);
  final ids = await ref.watch(favoritesProvider.future);
  if (ids.isEmpty) return const FavoriteProducts([], true);
  final api = ref.read(apiClientProvider);
  final cache = ref.read(localCacheProvider);
  try {
    final saved = await fetchExactMedicines(api, ids);
    for (final medicine in saved) {
      await cache.rememberFavoriteMetadata(medicine);
    }
    ref.read(offlineProvider.notifier).markOnline();
    return FavoriteProducts(saved, true);
  } on ApiException catch (e) {
    if (e.statusCode != null) rethrow;
    ref.read(offlineProvider.notifier).markOffline();
    final metadata = await cache.readFavoriteMetadata();
    final exact = {
      for (final entry in metadata)
        for (final variant in entry.variants) variant.id: variant,
    };
    final cached = [for (final id in ids) ?exact[id]];
    if (cached.isEmpty) rethrow;
    return FavoriteProducts(cached, false);
  }
}, retry: (_, _) => null);

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});
  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen>
    with WidgetsBindingObserver {
  String category = '';
  int sort = 0;
  bool selecting = false, adding = false;
  final chosen = <String>{};

  Future<void> addSelected(List<Medicine> packs) async {
    if (adding || ref.read(offlineProvider)) return;
    setState(() => adding = true);
    var added = 0;
    try {
      for (final m in packs.where((m) => chosen.contains(m.id)).toList()) {
        if (!mounted || ref.read(offlineProvider)) break;
        if (!m.inStock || !m.canOrder || m.prescriptionRequired) continue;
        await ref.read(cartProvider.notifier).add(m);
        added++;
        if (mounted) setState(() => chosen.remove(m.id));
      }
    } catch (_) {
      // Keep the remaining exact packs selected so retry cannot duplicate earlier adds.
    } finally {
      if (mounted) {
        setState(() {
          adding = false;
          if (chosen.isEmpty) selecting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              DariStrings.t(
                'تعداد اقلام افزوده‌شده به سبد: ${v2Local(added)}',
                'Added to cart: $added',
                pashto: 'ټوکرۍ ته زیات شوي توکي ${v2Local(added)}',
              ),
            ),
          ),
        );
      }
    }
  }

  String v2Local(int n) =>
      formatV2Count(n, Localizations.localeOf(context).languageCode);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(favoritesProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(favoritesProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(favoriteProductsProvider);
    void retry() {
      ref.read(favoritesProvider.notifier).refresh();
      ref.invalidate(favoriteProductsProvider);
    }

    final t = DariStrings.t;
    final list = products.value?.items ?? const <Medicine>[];
    final live = products.value?.live == true && !ref.watch(offlineProvider);
    final categories = {
      for (final m in list)
        if (m.categorySlug.isNotEmpty) m.categorySlug: m.displayCategory,
    };
    final filter = categories.containsKey(category) ? category : '';
    final visible = list
        .where(
          (m) =>
              (filter.isEmpty || m.categorySlug == filter) &&
              (sort != 2 || (live && m.inStock)),
        )
        .toList();
    if (sort == 1 && live) {
      visible.sort(
        (a, b) => (double.tryParse(a.currentPrice ?? '') ?? double.infinity)
            .compareTo(
              double.tryParse(b.currentPrice ?? '') ?? double.infinity,
            ),
      );
    }
    Widget pill(
      String title,
      bool active,
      VoidCallback tap, {
      bool categoryPill = false,
    }) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 5),
      child: ChoiceChip(
        label: Text(title),
        selected: active,
        onSelected: (_) => tap(),
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        shape: const StadiumBorder(),
        selectedColor: categoryPill ? V2.action : V2.of(context).tint,
        backgroundColor: V2.of(context).panel,
        side: active ? BorderSide.none : BorderSide(color: V2.of(context).line),
        labelStyle: V2.text(
          11,
          color: active
              ? (categoryPill ? Colors.white : V2.of(context).action)
              : V2.of(context).ink,
          weight: FontWeight.w600,
        ),
      ),
    );
    return MainScaffold(
      destination: CustomerDestination.favorites,
      onOfflineRetry: retry,
      hasUsableContent: list.isNotEmpty,
      child: Scaffold(
        appBar: WorkflowHeader(
          t('علاقه‌مندی‌ها', 'Favorites'),
          key: const Key('favorites-title'),
          backKey: const Key('listing-back'),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 14),
              child: Center(
                child: Text(
                  '${v2Local(list.length)} ${t("قلم", list.length == 1 ? "item" : "items")}',
                  style: V2.text(
                    11,
                    color: V2.of(context).muted,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            await ref.read(favoritesProvider.notifier).refresh();
            ref.invalidate(favoriteProductsProvider);
          },
          child: CustomScrollView(
            key: const PageStorageKey('favorite-products-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    decoration: BoxDecoration(
                      color: V2.of(context).tint,
                      border: Border.all(
                        color: V2.of(context).action.withValues(alpha: .18),
                      ),
                      borderRadius: V2.cardRadius,
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('اقلام منتخب شما', 'Your saved items'),
                                style: V2.text(
                                  13,
                                  weight: FontWeight.bold,
                                  color: V2.of(context).ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ref.watch(authProvider).value == null
                                    ? t(
                                        'با ورود به حساب، اقلام بین دستگاه‌ها همگام می‌شوند.',
                                        'Sign in to sync favorites across devices.',
                                      )
                                    : t(
                                        'قیمت و موجودی هر بسته را در این‌جا بررسی کنید.',
                                        'Check current prices and availability.',
                                      ),
                                style: V2.text(
                                  11,
                                  color: V2.of(context).deepTintInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (list.isNotEmpty && live) const SizedBox(width: 12),
                        if (list.isNotEmpty && live)
                          FilledButton.icon(
                            icon: const Icon(Icons.checklist_rounded, size: 15),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: const StadiumBorder(),
                              textStyle: V2
                                  .of(context)
                                  .text(11, weight: FontWeight.w700),
                            ),
                            onPressed: adding
                                ? null
                                : () => setState(() {
                                    selecting = !selecting;
                                    chosen.clear();
                                  }),
                            label: Text(
                              selecting
                                  ? t('لغو', 'Cancel')
                                  : t('انتخاب اقلام', 'Select items'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (list.isNotEmpty)
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: V2.gutter,
                        child: Row(
                          children: [
                            pill(
                              '${t("همه", "All")} (${v2Local(list.length)})',
                              filter.isEmpty,
                              () => setState(() => category = ''),
                              categoryPill: true,
                            ),
                            for (final c in categories.entries)
                              pill(
                                c.value,
                                filter == c.key,
                                () => setState(() => category = c.key),
                                categoryPill: true,
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: V2.gutter,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              t('مرتب‌سازی:', 'Sort by'),
                              style: V2.text(11, color: V2.of(context).muted),
                            ),
                            Wrap(
                              children: [
                                for (final v in [
                                  (0, t('ذخیره‌شده', 'Saved')),
                                  (1, t('کمترین قیمت', 'Lowest price')),
                                  (2, t('موجود', 'In stock')),
                                ])
                                  pill(
                                    v.$2,
                                    sort == v.$1,
                                    () => setState(() => sort = v.$1),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                sliver: products.when(
                  loading: () => const SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, _) => SliverToBoxAdapter(
                    child: TextButton.icon(
                      onPressed: retry,
                      icon: const Icon(StitchSymbols.refresh),
                      label: Text(
                        t(
                          'دریافت اقلام ممکن نشد. تلاش مجدد',
                          'Unable to load saved packs. Retry',
                        ),
                      ),
                    ),
                  ),
                  data: (_) => visible.isEmpty
                      ? SliverToBoxAdapter(
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.favorite_border,
                                    color: V2.of(context).action,
                                    size: 32,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    list.isEmpty
                                        ? t(
                                            'علاقه‌مندی‌های شما خالی است',
                                            'No favorites yet',
                                          )
                                        : t(
                                            'اقلامی پیدا نشد',
                                            'No matching items',
                                          ),
                                    style: V2
                                        .of(context)
                                        .text(15, weight: FontWeight.bold),
                                  ),
                                  TextButton(
                                    onPressed: () => context.go('/categories'),
                                    child: Text(
                                      t('مشاهده محصولات', 'Browse products'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : selecting
                      ? SliverList.builder(
                          itemCount: visible.length,
                          itemBuilder: (ctx, i) {
                            final m = visible[i];
                            return CheckboxListTile(
                              title: Text(m.displayName),
                              subtitle: Text(
                                m.prescriptionRequired
                                    ? t(
                                        'نسخه لازم است',
                                        'Prescription required',
                                      )
                                    : m.inStock
                                    ? t('موجود', 'In stock')
                                    : t('ناموجود', 'Out of stock'),
                              ),
                              value: chosen.contains(m.id),
                              onChanged:
                                  live &&
                                      m.canOrder &&
                                      m.inStock &&
                                      !m.prescriptionRequired &&
                                      !adding
                                  ? (v) => setState(() {
                                      if (v == true) {
                                        chosen.add(m.id);
                                      } else {
                                        chosen.remove(m.id);
                                      }
                                    })
                                  : null,
                            );
                          },
                        )
                      : V2MedicineGrid(
                          items: visible,
                          live: live,
                          sliver: true,
                        ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: selecting
            ? SafeArea(
                child: Padding(
                  padding: V2.gutter,
                  child: FilledButton(
                    onPressed: chosen.isEmpty || adding || !live
                        ? null
                        : () => addSelected(list),
                    child: Text(t('افزودن به سبد', 'Add to cart')),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}
