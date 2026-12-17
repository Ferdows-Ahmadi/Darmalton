import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'presentation/v2/theme.dart';
import 'presentation/v2/hero_carousel.dart' show homeCarouselRouteObserver;
import 'core/auth_gate.dart';
import 'core/home_back.dart';
import 'core/app_settings.dart';
import 'core/models.dart';
import 'core/strings.dart';
import 'core/offline_notice.dart';
import 'core/pashto_controls.dart';
import 'core/widgets.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/auth/welcome_screen.dart';
import 'features/auth/email_action_screen.dart';
import 'features/auth/onboarding_screen.dart';
import 'features/orders/order_receipt_screen.dart';
import 'features/orders/order_returns_screen.dart';
import 'features/addresses/addresses_screen.dart';
import 'features/addresses/address_selector.dart';
import 'features/addresses/address_edit_route.dart';
import 'features/cart/cart_screen.dart';
import 'features/catalog/curated_collection_screen.dart';
import 'features/catalog/categories_screen.dart';
import 'features/catalog/favorites_screen.dart';
import 'features/catalog/catalogue_screen.dart';
import 'features/catalog/medicine_detail_screen.dart';
import 'features/catalog/search_results_screen.dart';
import 'features/catalog/health_article_screen.dart';
import 'features/checkout/checkout_screen.dart';
import 'features/orders/order_detail_screen.dart';
import 'features/orders/order_tracking_refresh.dart' show trackingRouteObserver;
import 'features/orders/order_history_screen.dart';
import 'features/orders/order_confirmation_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/notifications/notification_open_screen.dart';
import 'features/notifications/push_runtime.dart';
import 'features/prescription/prescription_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/profile/profile_edit_screen.dart';
import 'features/settings/account_settings_screen.dart';
import 'features/settings/settings_info_screen.dart';
import 'features/settings/settings_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  Uri? pendingAccountLink;
  return GoRouter(
    initialLocation: '/splash',
    // Bad deep links can include private recovery parameters. Never show a
    // raw route or router exception in the customer's error state.
    errorBuilder: (context, _) {
      final language = Localizations.localeOf(context).languageCode;
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: EmptyMessage(
                DariStrings.tForLanguage(
                  language,
                  'این صفحه پیدا نشد.',
                  'Page unavailable',
                  pashto: 'پاڼه ونه موندل شوه.',
                ),
                DariStrings.tForLanguage(
                  language,
                  'نشانی را بررسی کنید یا به خانه برگردید.',
                  'Check the link or return home.',
                  pashto: 'تړونی وګورئ یا کور ته ستانه شئ.',
                ),
                icon: Icons.link_off_outlined,
                actionLabel: DariStrings.tForLanguage(
                  language,
                  'بازگشت به خانه',
                  'Back to home',
                ),
                onAction: () => context.go('/catalogue'),
              ),
            ),
          ),
        ),
      );
    },
    redirect: (_, state) {
      if (!{'/account/action', '/account/confirm'}.contains(state.uri.path)) {
        pendingAccountLink = null;
      }
      return null;
    },
    restorationScopeId: 'customer-routes',
    observers: [homeCarouselRouteObserver, trackingRouteObserver],
    routes: [
      StatefulShellRoute.indexedStack(
        restorationScopeId: 'customer-tabs',
        pageBuilder: (_, state, shell) => NoTransitionPage<void>(
          key: state.pageKey,
          restorationId: 'customer-shell',
          child: shell,
        ),
        branches: [
          StatefulShellBranch(
            restorationScopeId: 'tab-0',
            routes: [
              GoRoute(
                path: '/catalogue',
                builder: (_, _) => const CatalogueScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'tab-1',
            routes: [
              GoRoute(
                path: '/categories',
                builder: (_, _) => const CategoriesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'tab-2',
            routes: [
              GoRoute(
                path: '/favorites',
                builder: (_, _) => const FavoritesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'tab-3',
            routes: [
              GoRoute(
                path: '/orders',
                builder: (_, _) => const ProtectedRoute(
                  destination: '/orders',
                  child: OrderHistoryScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            restorationScopeId: 'tab-4',
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/account/action',
        redirect: (_, state) {
          pendingAccountLink = state.uri;
          return '/account/confirm';
        },
      ),
      GoRoute(
        path: '/account/confirm',
        builder: (_, _) =>
            EmailActionScreen.fromLink(pendingAccountLink ?? Uri()),
      ),
      GoRoute(
        path: '/account/email/:stage',
        redirect: (_, state) =>
            const {
              'forgot',
              'request-verify',
              'pending',
            }.contains(state.pathParameters['stage'])
            ? null
            : '/login',
        builder: (_, state) => EmailActionScreen.forRoute(
          state.pathParameters['stage']!,
          state.extra is String ? state.extra! as String : '',
        ),
      ),
      GoRoute(
        path: '/orders/:id/receipt',
        builder: (_, state) => ProtectedRoute(
          destination: state.uri.toString(),
          child: OrderReceiptScreen(id: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/orders/:id/returns',
        builder: (_, state) => ProtectedRoute(
          destination: state.uri.toString(),
          child: OrderReturnsScreen(id: state.pathParameters['id']!),
        ),
      ),
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: '/welcome',
        builder: (_, state) =>
            WelcomeScreen(returnTo: state.uri.queryParameters['returnTo']),
      ),
      GoRoute(
        path: '/login',
        builder: (_, state) => AuthenticationBackScope(
          child: LoginScreen(returnTo: state.uri.queryParameters['returnTo']),
        ),
      ),
      GoRoute(
        path: '/register',
        builder: (_, state) => AuthenticationBackScope(
          child: RegisterScreen(
            returnTo: state.uri.queryParameters['returnTo'],
          ),
        ),
      ),

      GoRoute(
        path: '/health-articles/:slug',
        builder: (_, state) {
          final article = state.extra;
          if (article is! HealthArticle) return const CatalogueScreen();
          return HealthArticleScreen(article: article);
        },
      ),
      GoRoute(
        path: '/collections/:slug',
        builder: (_, state) =>
            CuratedCollectionScreen(slug: state.pathParameters['slug']!),
      ),

      GoRoute(
        path: '/prescription',
        builder: (_, state) => ProtectedRoute(
          destination: state.uri.toString(),
          child: PrescriptionScreen(
            requestedMedicineId: state.uri.queryParameters['medicineId'],
            recordId: state.uri.queryParameters['record'],
          ),
        ),
      ),
      GoRoute(
        path: '/addresses',
        builder: (_, state) => ProtectedRoute(
          destination: state.uri.toString(),
          child: AddressesScreen(
            selectForCheckout: state.uri.queryParameters['intent'] == 'select',
          ),
        ),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, state) => ProtectedRoute(
              destination: state.uri.toString(),
              child: const AddressEditorScreen(),
            ),
          ),
          GoRoute(
            path: ':id/edit',
            builder: (_, state) => ProtectedRoute(
              destination: state.uri.toString(),
              child: AddressEditRoute(addressId: state.pathParameters['id']!),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        // MainScaffold owns system Back and its root fallback. A second
        // PopScope here would also handle a vetoed pop and skip Categories.
        builder: (_, state) => SearchResultsScreen(
          initialOffers: state.uri.queryParameters['offers'] == 'true',
          initialCategory: state.uri.queryParameters['category'] ?? '',
          initialShopperCategory:
              state.uri.queryParameters['shopper_category'] ?? '',
          initialQuery: state.uri.queryParameters['query'] ?? '',
          initialManufacturer: state.uri.queryParameters['manufacturer'] ?? '',
          initialPrescriptionRequired:
              switch (state.uri.queryParameters['prescription']) {
                'otc' => false,
                'rx' => true,
                _ => null,
              },
        ),
      ),
      GoRoute(
        path: '/medicines/:id',
        builder: (_, state) =>
            MedicineDetailScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      GoRoute(
        path: '/checkout',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/cart',
          child: CheckoutScreen(),
        ),
      ),

      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/notifications/:id',
        builder: (_, state) =>
            NotificationOpenScreen(id: state.pathParameters['id']!),
      ),

      GoRoute(
        path: '/orders/:id/confirmation',
        redirect: (_, state) =>
            createdOrderForConfirmation(
                  state.extra,
                  state.pathParameters['id']!,
                ) ==
                null
            ? '/orders/${state.pathParameters['id']}'
            : null,
        builder: (_, state) => ProtectedRoute(
          destination: '/orders/${state.pathParameters['id']}',
          child: OrderConfirmationScreen(order: state.extra! as Order),
        ),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (_, state) => ProtectedRoute(
          destination: state.uri.toString(),
          child: OrderDetailScreen(id: state.pathParameters['id']!),
        ),
      ),

      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: '/settings/profile',
        builder: (_, _) => const ProfileEditScreen(),
      ),
      GoRoute(
        path: '/settings/security',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/settings',
          child: ProtectedRoute(
            destination: '/settings/security',
            child: SecuritySettingsScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/settings/about',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/settings',
          child: SettingsInfoScreen(kind: SettingsInfoKind.about),
        ),
      ),
      GoRoute(
        path: '/settings/terms',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/settings',
          child: SettingsInfoScreen(kind: SettingsInfoKind.terms),
        ),
      ),
      GoRoute(
        path: '/settings/privacy',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/settings',
          child: SettingsInfoScreen(kind: SettingsInfoKind.privacy),
        ),
      ),
      GoRoute(
        path: '/settings/help',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/settings',
          child: SettingsInfoScreen(kind: SettingsInfoKind.help),
        ),
      ),
      GoRoute(
        path: '/settings/contact',
        builder: (_, _) => const FallbackBackScope(
          fallbackPath: '/settings',
          child: SettingsInfoScreen(kind: SettingsInfoKind.contact),
        ),
      ),
    ],
  );
});

class PharmacyApp extends ConsumerWidget {
  const PharmacyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(appSettingsProvider);
    // Do not build a first frame in the wrong language or appearance.
    if (saved.isLoading && !saved.hasValue) {
      return ColoredBox(
        color: MediaQuery.platformBrightnessOf(context) == Brightness.dark
            ? const Color(0xff14181b)
            : const Color(0xffffffff),
      );
    }
    final settings = saved.value ?? const AppSettings();
    DariStrings.configure(settings.languageCode);
    final router = ref.watch(routerProvider);
    return AndroidHomeBack(
      navigator: router.routerDelegate.navigatorKey,
      messenger: notificationMessengerKey,
      atHome: () =>
          !router.canPop() &&
          router.routerDelegate.currentConfiguration.uri.path == '/catalogue',
      goHome: () => router.go('/catalogue'),
      prompt: DariStrings.tForLanguage(
        settings.languageCode,
        'برای خروج، دکمه برگشت را دوباره فشار دهید.',
        'Press Back again to close the app.',
        pashto: 'د وتلو لپاره د شاتګ تڼۍ بیا کېکاږئ.',
      ),
      child: MaterialApp.router(
        onNavigationNotification: AndroidHomeBack.enabled
            ? AndroidHomeBack.handleNavigation
            : null,
        scaffoldMessengerKey: notificationMessengerKey,
        title: DariStrings.appName,
        restorationScopeId: 'darmalton-customer',
        debugShowCheckedModeBanner: false,
        locale: Locale(
          settings.languageCode,
          settings.languageCode == 'en' ? null : 'AF',
        ),
        supportedLocales: const [
          Locale('fa', 'AF'),
          Locale('ps', 'AF'),
          Locale('en'),
        ],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          PashtoControlsDelegate(),
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: buildV2Theme(),
        darkTheme: buildV2Theme(brightness: Brightness.dark),
        themeMode: settings.themeMode,
        themeAnimationDuration: Duration.zero,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations:
                  media.disableAnimations || settings.reduceMotion,
            ),
            child: Directionality(
              // Navigation and physical controls stay in the approved positions.
              // Text and editors use the active locale independently.
              textDirection: TextDirection.rtl,
              child: NotificationRuntime(
                child: OfflineNotice(child: child ?? const SizedBox.shrink()),
              ),
            ),
          );
        },
        routerConfig: router,
      ),
    );
  }
}
