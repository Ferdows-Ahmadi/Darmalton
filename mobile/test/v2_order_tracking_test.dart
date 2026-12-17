import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_detail_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_refresh.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_state.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'package:dio/dio.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/stitch_symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'support/order_tracking_fixture.dart';
import 'support/order_confirmation_fixture.dart';
import 'v2_addresses_test.dart' as support;

class MutableAuth extends support.DemoAuth {
  void change(User? user) => state = AsyncData(user);
}

class TrackingApi extends ApiClient {
  final paths = <String>[];
  ApiException? error;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    paths.add(path);
    if (error != null) throw error!;
    return Response<T>(
      data: trackingFixtureJson() as T,
      requestOptions: RequestOptions(path: path),
    );
  }
}

GoRouter routes({bool direct = true}) => GoRouter(
  observers: [trackingRouteObserver],
  initialLocation: direct ? '/orders/$confirmationFixtureId' : '/orders',
  routes: [
    GoRoute(
      path: '/orders',
      builder: (_, _) => const Scaffold(body: Text('Orders context')),
    ),
    GoRoute(
      path: '/orders/:id',
      builder: (_, s) => OrderDetailScreen(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/notifications',
      builder: (_, _) => const Scaffold(body: Text('Notifications context')),
    ),
    GoRoute(
      path: '/settings/help',
      builder: (_, _) => const Scaffold(body: Text('Contact information')),
    ),
  ],
);
Widget harness(
  GoRouter router, {
  Order? order,
  String language = 'en',
  double scale = 1,
  Future<Order> Function()? read,
}) => ProviderScope(
  overrides: [
    authProvider.overrideWith(support.DemoAuth.new),
    cartProvider.overrideWith(support.EmptyCart.new),
    appSettingsProvider.overrideWith(() => support.Settings(language)),
    notificationsProvider.overrideWith((_) async => []),
    trackingOrderProvider.overrideWith((ref, _) async {
      await ref.watch(authProvider.future);
      return read?.call() ?? Future.value(order ?? trackingFixture());
    }),
    medicineProvider.overrideWith((_, _) => const Stream.empty()),
  ],
  child: MaterialApp.router(
    routerConfig: router,
    theme: buildV2Theme(),
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa'), Locale('ps')],
    localizationsDelegates: const [
      PashtoControlsDelegate(),
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (_, child) => MediaQuery(
      data: MediaQueryData(
        textScaler: TextScaler.linear(scale),
        padding: const EdgeInsets.only(bottom: 24),
        disableAnimations: true,
      ),
      child: child!,
    ),
  ),
);
Future<void> reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    150,
    scrollable: find.byType(Scrollable).last,
    maxScrolls: 30,
  );
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Canonical sequence includes backend Ready; progress never driven by elapsed time',
    () {
      final steps = trackingSteps(trackingFixture());
      expect(steps.map((s) => s.state), trackingStages);
      expect(steps.where((s) => s.completed).map((s) => s.state), [
        'PENDING',
        'CONFIRMED',
      ]);
      expect(steps.singleWhere((s) => s.current).state, 'PREPARING');
      expect(steps.skip(3).every((s) => s.timestamp == null), true);
    },
  );
  test(
    'Sparse history uses only placed_at; inconsistent future timestamps are ignored',
    () {
      final json = trackingFixtureJson(completeHistory: false);
      json['status_history'] = [
        {
          'to_status': 'DELIVERED',
          'created_at': '2026-10-06T10:00:00Z',
          'note': '',
        },
      ];
      final steps = trackingSteps(Order.fromJson(json));
      expect(
        steps.first.timestamp,
        DateTime.parse(json['placed_at'] as String),
      );
      expect(steps.skip(1).every((s) => s.timestamp == null), true);
    },
  );
  for (final status in ['CANCELLED', 'REJECTED', 'NEW_SERVER_STATE']) {
    test(
      '$status shows recorded path without an invented completed delivery',
      () {
        final steps = trackingSteps(trackingFixture(status: status));
        expect(steps.map((s) => s.state), ['PENDING', status]);
        expect(steps.last.current, true);
        expect(trackingActive(status), false);
      },
    );
  }
  test('Delivered success is exclusive to completion', () {
    expect(
      trackingSteps(
        trackingFixture(status: 'DELIVERED'),
      ).every((s) => s.completed),
      true,
    );
    expect(trackingRole('DELIVERED').ink, V2.success);
    for (final status in trackingStages.take(5)) {
      expect(trackingRole(status).ink, isNot(V2.success));
    }
    expect(trackingActive('DELIVERED'), false);
  });
  test(
    'Provider uses exact private ID, re-fetches on identity change, refuses guest',
    () async {
      final api = TrackingApi();
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(MutableAuth.new),
          apiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      final sub = container.listen(
        trackingOrderProvider(confirmationFixtureId),
        (_, _) {},
      );
      addTearDown(sub.close);
      await container.read(trackingOrderProvider(confirmationFixtureId).future);
      expect(api.paths, ['/orders/$confirmationFixtureId/']);
      (container.read(authProvider.notifier) as MutableAuth).change(
        const User(
          id: 'other',
          email: 'other@example.test',
          firstName: '',
          lastName: '',
          role: 'CUSTOMER',
        ),
      );
      await container.pump();
      await container.read(trackingOrderProvider(confirmationFixtureId).future);
      expect(api.paths.length, 2);
      (container.read(authProvider.notifier) as MutableAuth).change(null);
      await container.pump();
      await expectLater(
        container.read(trackingOrderProvider(confirmationFixtureId).future),
        throwsA(isA<ApiException>()),
      );
      expect(api.paths.length, 2);
    },
  );
  test('404 surfaces without a fallback order or invented status', () async {
    final api = TrackingApi()
      ..error = const ApiException('Not found', statusCode: 404);
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(support.DemoAuth.new),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    final sub = container.listen(trackingOrderProvider('missing'), (_, _) {});
    addTearDown(sub.close);
    await expectLater(
      container.read(trackingOrderProvider('missing').future),
      throwsA(isA<ApiException>()),
    );
    expect(api.paths, ['/orders/missing/']);
  });
  testWidgets(
    'Refresh cadence pauses hidden/background/guest/terminal and disposes timers',
    (tester) async {
      var reads = 0;
      final loop = TrackingRefreshLoop(() async {
        reads++;
      });
      void update({
        bool visible = true,
        bool foreground = true,
        bool authenticated = true,
        String state = 'PREPARING',
      }) => loop.update(
        visible: visible,
        foreground: foreground,
        authenticated: authenticated,
        state: state,
      );
      update();
      await tester.pump(const Duration(seconds: 19));
      expect(reads, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(reads, 1);
      update(visible: false);
      await tester.pump(const Duration(minutes: 1));
      expect(reads, 1);
      update(foreground: false);
      await tester.pump(const Duration(minutes: 1));
      expect(reads, 1);
      update(authenticated: false);
      await tester.pump(const Duration(minutes: 1));
      expect(reads, 1);
      for (final terminal in ['DELIVERED', 'CANCELLED', 'REJECTED']) {
        update(state: terminal);
        await tester.pump(const Duration(minutes: 1));
        expect(reads, 1);
      }
      update();
      loop.dispose();
      await tester.pump(const Duration(minutes: 1));
      expect(reads, 1);
    },
  );
  testWidgets(
    'No overlapping refresh; automatic failure waits for explicit recovery',
    (tester) async {
      var reads = 0;
      Completer<void>? pending = Completer<void>();
      final loop = TrackingRefreshLoop(() {
        reads++;
        return pending?.future ?? Future.error(StateError('offline'));
      });
      loop.update(
        visible: true,
        foreground: true,
        authenticated: true,
        state: 'PREPARING',
      );
      final first = loop.request();
      await loop.request();
      await tester.pump(const Duration(minutes: 1));
      expect(reads, 1);
      pending.complete();
      await first;
      pending = null;
      await tester.pump(const Duration(seconds: 20));
      expect(reads, 2);
      await tester.pump(const Duration(minutes: 1));
      expect(reads, 2);
      pending = Completer<void>();
      final retry = loop.request();
      pending.complete();
      await retry;
      expect(reads, 3);
      loop.dispose();
    },
  );
  for (final language in ['en', 'fa', 'ps']) {
    for (final width in [390.0, 320.0]) {
      testWidgets(
        'Compact layout $language $width; fixed Back and no root navigation',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(width, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final router = routes();
          addTearDown(router.dispose);
          await tester.pumpWidget(
            harness(router, language: language, scale: width == 320 ? 1.4 : 1),
          );
          await tester.pumpAndSettle();
          expect(find.byType(V2Navigation), findsNothing);
          final back = find.byKey(const Key('tracking-back'));
          expect(
            tester.getCenter(back).dx,
            language == 'en' ? lessThan(60) : greaterThan(width - 60),
          );
          final icon = tester.widget<Icon>(
            find.descendant(of: back, matching: find.byType(Icon)).first,
          );
          expect(icon.icon, StitchSymbols.chevronLeft);
          expect(icon.icon!.matchTextDirection, isTrue);
          expect(
            find.byKey(const ValueKey('tracking-status-PREPARING')),
            findsOneWidget,
          );
          expect(find.text('UI-TEST-TRACKING-001'), findsOneWidget);
          await reveal(tester, find.byKey(const Key('tracking-support')));
          expect(tester.takeException(), isNull);
          await tester.tap(back);
          await tester.pumpAndSettle();
          expect(find.text('Orders context'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
  testWidgets(
    'Out for delivery omits map/ETA and uses read-only address/payment snapshots',
    (tester) async {
      final router = routes();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        harness(router, order: trackingFixture(status: 'OUT_FOR_DELIVERY')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('tracking-status-OUT_FOR_DELIVERY')),
        findsOneWidget,
      );
      expect(find.textContaining('Live location'), findsNothing);
      expect(find.textContaining('ETA'), findsNothing);
      await reveal(tester, find.byKey(const Key('tracking-items')));
      expect(find.text('Cash on Delivery'), findsOneWidget);
      expect(find.text('Payment due on delivery'), findsOneWidget);
      expect(find.textContaining('Demo Street, House 12'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tracking-items')));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Azithromycin'));
      expect(find.text('Azithromycin'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Delivered but unpaid follows explicit backend payment status', (
    tester,
  ) async {
    final order = Order.fromJson(
      trackingFixtureJson(status: 'DELIVERED')..['payment_status'] = 'UNPAID',
    );
    final router = routes();
    addTearDown(router.dispose);
    await tester.pumpWidget(harness(router, order: order));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const Key('tracking-items')));
    expect(find.text('Payment due on delivery'), findsOneWidget);
    expect(find.text('Payment collected'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Copy canonical number; support opens existing route and pauses refresh',
    (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      var reads = 0;
      final router = routes();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        harness(
          router,
          read: () async {
            reads++;
            return trackingFixture();
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tracking-copy')));
      await tester.pump();
      expect(copied, ['UI-TEST-TRACKING-001']);
      await reveal(tester, find.byKey(const Key('tracking-support')));
      await tester.tap(find.byKey(const Key('tracking-support')));
      await tester.pumpAndSettle();
      expect(find.text('Contact information'), findsOneWidget);
      final before = reads;
      await tester.pump(const Duration(seconds: 45));
      expect(reads, before);
      router.pop();
      await tester.pumpAndSettle();
      expect(reads, before + 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Pushed Back restores context; direct native Back falls back to Orders',
    (tester) async {
      final router = routes(direct: false);
      addTearDown(router.dispose);
      await tester.pumpWidget(harness(router));
      await tester.pumpAndSettle();
      router.push('/orders/$confirmationFixtureId');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tracking-back')));
      await tester.pumpAndSettle();
      expect(find.text('Orders context'), findsOneWidget);
      router.go('/orders/$confirmationFixtureId');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Orders context'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Background pauses; failure retains last status; terminal stops polling',
    (tester) async {
      var reads = 0;
      var status = 'PREPARING';
      var fail = false;
      final router = routes();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        harness(
          router,
          read: () async {
            reads++;
            if (fail) throw const ApiException('offline');
            return trackingFixture(status: status);
          },
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 45));
      expect(reads, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, 2);
      fail = true;
      await tester.tap(find.byKey(const Key('tracking-refresh')));
      await tester.pumpAndSettle();
      expect(find.textContaining('last loaded status'), findsOneWidget);
      final before = reads;
      await tester.pump(const Duration(seconds: 45));
      expect(reads, before);
      fail = false;
      status = 'DELIVERED';
      await tester.tap(find.byKey(const Key('tracking-refresh')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('tracking-status-DELIVERED')),
        findsOneWidget,
      );
      final terminalReads = reads;
      await tester.pump(const Duration(seconds: 45));
      expect(reads, terminalReads);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
