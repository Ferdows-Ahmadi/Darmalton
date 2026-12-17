import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/offline_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget navigationHarness({required String initialLocation}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/catalogue',
        builder: (_, _) => MainScaffold(
          destination: CustomerDestination.home,
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => context.push('/medicines/one'),
                child: const Text('خانه'),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/orders',
        builder: (_, _) => const MainScaffold(
          destination: CustomerDestination.orders,
          child: Scaffold(body: Text('سفارش‌ها', key: Key('orders-page-body'))),
        ),
      ),
      GoRoute(
        path: '/medicines/:id',
        builder: (_, _) => const MainScaffold(
          destination: CustomerDestination.home,
          fallbackPath: '/catalogue',
          child: Scaffold(body: Text('جزئیات محصول')),
        ),
      ),
    ],
  );
  return ProviderScope(
    child: MaterialApp.router(
      locale: const Locale('fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    ),
  );
}

class OfflineGuestSession extends AuthController {
  @override
  Future<User?> build() async => null;
}

class EmptyTestCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'guest', items: [], subtotal: '0.00');
}

void main() {
  testWidgets('offline failure stays in content without a floating notice', (
    tester,
  ) async {
    final c = ProviderContainer(
      overrides: [
        cartProvider.overrideWith(EmptyTestCart.new),
        authProvider.overrideWith(OfflineGuestSession.new),
      ],
    );
    addTearDown(c.dispose);
    final usable = ValueNotifier(true);
    addTearDown(usable.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: usable,
            builder: (_, value, _) => MainScaffold(
              destination: CustomerDestination.categories,
              hasUsableContent: value,
              child: Scaffold(body: Text(value ? 'cached' : 'inline retry')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    c.read(offlineProvider.notifier).markOffline();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    usable.value = false;
    await tester.pumpAndSettle();
    expect(find.text('inline retry'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });
  test('offline banner dismissal lasts until a new outage', () {
    final container = ProviderContainer(
      overrides: [
        cartProvider.overrideWith(EmptyTestCart.new),
        authProvider.overrideWith(OfflineGuestSession.new),
      ],
    );
    addTearDown(container.dispose);

    container.read(offlineProvider.notifier).markOffline();
    expect(container.read(offlineProvider), isTrue);
    expect(container.read(offlineBannerVisibleProvider), isTrue);

    container.read(offlineBannerVisibleProvider.notifier).dismiss();
    container.read(offlineProvider.notifier).markOffline();
    expect(container.read(offlineBannerVisibleProvider), isFalse);

    container.read(offlineProvider.notifier).markOnline();
    container.read(offlineProvider.notifier).markOffline();
    expect(container.read(offlineBannerVisibleProvider), isTrue);
  });

  testWidgets('shared offline state localizes without moving root chrome', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final container = ProviderContainer(
      overrides: [
        cartProvider.overrideWith(EmptyTestCart.new),
        authProvider.overrideWith(OfflineGuestSession.new),
      ],
    );
    addTearDown(container.dispose);
    container.read(offlineProvider.notifier).markOffline();
    final router = GoRouter(
      initialLocation: '/catalogue',
      routes: [
        GoRoute(
          path: '/catalogue',
          builder: (_, _) => MainScaffold(
            destination: CustomerDestination.home,
            child: Scaffold(body: V2OfflineState(onRetry: () {})),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: const Locale('en'),
          supportedLocales: const [Locale('fa'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('You’re not connected'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    container.read(offlineProvider.notifier).markOffline();
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Press Back again to exit.'), findsOneWidget);
  });

  testWidgets('back from a non-home root returns to Home', (tester) async {
    await tester.pumpWidget(navigationHarness(initialLocation: '/orders'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextButton, 'خانه'), findsOneWidget);
    expect(find.byKey(const Key('orders-page-body')), findsNothing);
  });

  testWidgets('back from a nested route returns to its previous route', (
    tester,
  ) async {
    await tester.pumpWidget(navigationHarness(initialLocation: '/catalogue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'خانه'));
    await tester.pumpAndSettle();
    expect(find.text('جزئیات محصول'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('جزئیات محصول'), findsNothing);
    expect(find.text('خانه'), findsWidgets);
  });

  testWidgets('direct nested route has a safe catalogue fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      navigationHarness(initialLocation: '/medicines/one'),
    );
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('خانه'), findsWidgets);
  });

  testWidgets('first back on Home shows the Dari second-back message', (
    tester,
  ) async {
    await tester.pumpWidget(navigationHarness(initialLocation: '/catalogue'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(
      find.text('برای خروج، دکمه برگشت را دوباره فشار دهید.'),
      findsOneWidget,
    );
  });
}
