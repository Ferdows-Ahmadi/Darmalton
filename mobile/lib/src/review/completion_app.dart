import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../app.dart' show PharmacyApp, routerProvider;
import '../core/app_settings.dart';
import '../core/api_client.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/strings.dart';
import '../core/widgets.dart' show CustomerDestination;
import '../features/catalog/product_detail_repository.dart';
import '../presentation/v2/navigation.dart';
import '../presentation/v2/product_system.dart' show V2FavoriteButton;
import '../presentation/v2/tokens.dart';
import '../presentation/v2/top_bar.dart' show V2Wordmark;
import 'completion_categories.dart';
import 'completion_detail.dart';
import 'completion_loading.dart';

String completionText(BuildContext context, String fa, String en) =>
    DariStrings.tForLanguage(
      Localizations.localeOf(context).languageCode,
      fa,
      en,
    );

final completionCategoriesProvider = FutureProvider<List<Category>>((
  ref,
) async {
  final response = await ref
      .read(apiClientProvider)
      .get<List<dynamic>>('/categories/', skipAuthorization: true);
  return response.data!
      .map((e) => Category.fromJson(Map<String, dynamic>.from(e)))
      .toList();
});

class CompletionPreviewApp extends ConsumerStatefulWidget {
  const CompletionPreviewApp({super.key});
  @override
  ConsumerState<CompletionPreviewApp> createState() =>
      _CompletionPreviewAppState();
}

class _CompletionPreviewAppState extends ConsumerState<CompletionPreviewApp> {
  late final GoRouter router;
  @override
  void initState() {
    super.initState();
    final normal = ref.read(routerProvider);
    router = GoRouter(
      initialLocation: '/splash',
      routes: [
        GoRoute(
          path: '/categories',
          builder: (_, _) => _CategoriesPage(onLanguage: toggleLanguage),
        ),
        GoRoute(
          path: '/medicines/:id',
          builder: (_, state) => _DetailPage(
            id: state.pathParameters['id']!,
            onLanguage: toggleLanguage,
          ),
        ),
        ...normal.configuration.routes.where(
          (route) =>
              route is! GoRoute ||
              !{'/categories', '/medicines/:id'}.contains(route.path),
        ),
      ],
    );
  }

  Future<void> toggleLanguage() async {
    final current = await ref.read(appSettingsProvider.future);
    if (!mounted) return;
    final next = current.languageCode == 'en' ? 'fa' : 'en';
    await ref
        .read(appSettingsProvider.notifier)
        .save(current.copyWith(languageCode: next));
    if (!mounted) return;
    try {
      await ref.read(authProvider.notifier).updatePreferredLanguage(next);
    } on Object {
      // The local choice remains available while the account is offline.
    }
  }

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [routerProvider.overrideWithValue(router)],
    child: const PharmacyApp(),
  );
}

class CompletionShell extends ConsumerWidget {
  const CompletionShell({
    required this.child,
    required this.onLanguage,
    this.back = false,
    this.navigation = false,
    super.key,
  });
  final Widget child;
  final VoidCallback onLanguage;
  final bool back, navigation;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 56,
        titleSpacing: 0,
        title: Stack(
          alignment: Alignment.center,
          children: [
            const V2Wordmark(),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: back
                  ? IconButton(
                      tooltip: DariStrings.t('بازگشت', 'Back'),
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go('/categories'),
                      icon: const Icon(Icons.arrow_back_rounded),
                    )
                  : IconButton(
                      onPressed: onLanguage,
                      tooltip: 'English / دری',
                      icon: Text(
                        Localizations.localeOf(context).languageCode == 'en'
                            ? 'دری'
                            : 'EN',
                        style: V2.text(
                          13,
                          weight: FontWeight.w700,
                          color: V2.action,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      body: SafeArea(top: false, child: child),
      bottomNavigationBar: navigation
          ? V2Navigation(
              destination: CustomerDestination.categories,
              languageCode: Localizations.localeOf(context).languageCode,
            )
          : null,
    );
  }
}

class _CategoriesPage extends ConsumerWidget {
  const _CategoriesPage({required this.onLanguage});
  final VoidCallback onLanguage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(completionCategoriesProvider);
    return CompletionShell(
      onLanguage: onLanguage,
      navigation: true,
      child: CompletionCategories(
        categories: state.value ?? [],
        loading: state.isLoading,
        error: state.error,
        onRetry: () => ref.invalidate(completionCategoriesProvider),
        onBrowseAll: () => context.push('/search'),
        onOpen: (c) => context.push(
          Uri(path: '/search', queryParameters: {'category': c.id}).toString(),
        ),
      ),
    );
  }
}

Future<void> completionPurchase(
  BuildContext context,
  WidgetRef ref,
  Medicine m,
  int quantity,
) async {
  if (!m.inStock) {
    context.push('/medicines/${m.id}');
    return;
  }
  if (m.prescriptionRequired) {
    context.push('/prescription?medicineId=${Uri.encodeComponent(m.id)}');
    return;
  }
  try {
    await ref.read(cartProvider.notifier).add(m, quantity: quantity);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
        duration: const Duration(seconds: 3),
        content: Text(DariStrings.t('به سبد اضافه شد', 'Added to cart')),
        action: SnackBarAction(
          label: DariStrings.t('مشاهده سبد', 'View cart'),
          onPressed: () => context.push('/cart'),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            DariStrings.t(
              'افزودن ممکن نشد. دوباره تلاش کنید.',
              'Could not add this item. Please retry.',
            ),
          ),
        ),
      );
    }
  }
}

class _DetailPage extends ConsumerWidget {
  const _DetailPage({required this.id, required this.onLanguage});
  final String id;
  final VoidCallback onLanguage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(productDetailProvider(id));
    void retry() => ref.invalidate(productDetailProvider(id));
    return state.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => CompletionShell(
        back: true,
        onLanguage: onLanguage,
        child: const CompletionLoading(detail: true),
      ),
      error: (_, _) => CompletionShell(
        back: true,
        onLanguage: onLanguage,
        child: CompletionRequestError(retry: retry, error: state.error),
      ),
      data: (data) => CompletionDetail(
        data: data,
        initialId: id,
        onBack: () =>
            context.canPop() ? context.pop() : context.go('/categories'),
        onRetry: retry,
        favoriteAction: (selected) => V2FavoriteButton(medicine: selected),
        onPurchase: (m, q) => completionPurchase(context, ref, m, q),
      ),
    );
  }
}

class CompletionRequestError extends StatelessWidget {
  const CompletionRequestError({required this.retry, this.error, super.key});
  final VoidCallback retry;
  final Object? error;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.cloud_off_outlined,
          color:
              error is ApiException &&
                  (error as ApiException).statusCode == null
              ? V2.muted
              : V2.danger,
          size: 40,
        ),
        const SizedBox(height: 12),
        Text(
          DariStrings.t('بارگذاری ممکن نشد', 'Could not load this page'),
          style: V2.text(18, weight: FontWeight.w700, color: V2.ink),
        ),
        Text(
          DariStrings.t(
            'دوباره تلاش کنید یا بازگردید.',
            'Please retry or go back.',
          ),
          style: V2.text(14, color: V2.muted),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: retry,
          child: Text(DariStrings.t('تلاش دوباره', 'Retry')),
        ),
      ],
    ),
  );
}
