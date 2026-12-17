import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_provider.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_copy.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_components.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:dio/dio.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/stitch_symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'support/order_confirmation_fixture.dart';
import 'v2_addresses_test.dart' as support;

Map<String, dynamic> row(int n, {String status = 'CONFIRMED'}) => {
  ...confirmationFixtureJson(),
  'id': 'order-$n',
  'order_number': 'ORDER-$n',
  'status': status,
  'placed_at': DateTime.utc(2026, 10, n + 1).toIso8601String(),
  'grand_total': '777.25',
};
List<Order> sample() => [
  Order.fromJson(row(0)),
  Order.fromJson(row(1, status: 'DELIVERED')),
  Order.fromJson(row(2, status: 'CANCELLED')),
  Order.fromJson(row(3, status: 'REJECTED')),
];

class PagesApi extends ApiClient {
  PagesApi(this.pages);
  final List<Map<String, dynamic>> pages;
  final calls = <Map<String, dynamic>?>[];
  int? failAt;
  Completer<void>? gate;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    expect(path, '/orders/');
    calls.add(query);
    if (gate != null) await gate!.future;
    if (failAt == calls.length) {
      throw const ApiException('Server failure', statusCode: 500);
    }
    return Response<T>(
      data: pages[calls.length - 1] as T,
      requestOptions: RequestOptions(path: path),
    );
  }
}

Map<String, dynamic> page(
  List<Map<String, dynamic>> rows, {
  int? count,
  String? next,
}) => {'count': count ?? rows.length, 'results': rows, 'next': next};
GoRouter router({bool direct = true}) => GoRouter(
  initialLocation: direct ? '/orders' : '/profile',
  routes: [
    GoRoute(
      path: '/profile',
      builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => context.push('/orders'),
          child: const Text('Profile orders'),
        ),
      ),
    ),
    GoRoute(path: '/orders', builder: (_, _) => const OrderHistoryScreen()),
    GoRoute(
      path: '/orders/:id',
      builder: (context, s) => Scaffold(
        body: TextButton(
          onPressed: () => context.pop(),
          child: Text('Exact ${s.pathParameters['id']}'),
        ),
      ),
    ),
    GoRoute(
      path: '/catalogue',
      builder: (_, _) => const Scaffold(body: Text('Shopping context')),
    ),
  ],
);
Widget harness(
  GoRouter r, {
  String language = 'en',
  double scale = 1,
  Future<List<Order>> Function()? read,
}) => ProviderScope(
  overrides: [
    authProvider.overrideWith(support.DemoAuth.new),
    notificationsProvider.overrideWith((_) async => []),
    orderHistoryProvider.overrideWith(
      (_) async => read == null ? sample() : await read(),
    ),
    medicineProvider.overrideWith((_, _) => const Stream.empty()),
  ],
  child: MaterialApp.router(
    routerConfig: r,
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
      child: Directionality(
        textDirection: language == 'en' ? TextDirection.ltr : TextDirection.rtl,
        child: child!,
      ),
    ),
  ),
);
void main() {
  test(
    'loads all 25 orders across real page-number pagination and sorts placement',
    () async {
      final api = PagesApi([
        page(
          List.generate(12, row),
          count: 25,
          next: 'http://api/api/v1/orders/?page=2',
        ),
        page(
          List.generate(12, (i) => row(i + 12)),
          count: 25,
          next: 'http://api/api/v1/orders/?page=3',
        ),
        page([row(24)], count: 25),
      ]);
      final result = await loadOrderHistory(api);
      expect(result.length, 25);
      expect(result.first.id, 'order-24');
      expect(api.calls, [
        null,
        {'page': 2},
        {'page': 3},
      ]);
    },
  );
  test('only follows page number using own API, not next-link host', () async {
    final api = PagesApi([
      page([row(0)], count: 2, next: 'https://foreign/orders/?page=2'),
      page([row(1)], count: 2),
    ]);
    expect((await loadOrderHistory(api)).length, 2);
    expect(api.calls.last, {'page': 2});
  });
  for (final next in [
    'http://api/orders/?page=1',
    'http://api/orders/?page=no',
    'http://api/other/?page=2',
    'http://api/orders/?page=2&status=DELIVERED',
  ]) {
    test(
      'invalid pagination fails visibly: $next',
      () async => expect(
        loadOrderHistory(
          PagesApi([
            page([row(0)], count: 2, next: next),
          ]),
        ),
        throwsFormatException,
      ),
    );
  }
  test(
    'partial page failure never returns incomplete filtering data',
    () async {
      final api = PagesApi([
        page([row(0)], count: 2, next: '/orders/?page=2'),
        page([row(1)], count: 2),
      ])..failAt = 2;
      await expectLater(loadOrderHistory(api), throwsA(isA<ApiException>()));
    },
  );
  test(
    'changing count requires refresh instead of false complete data',
    () async {
      await expectLater(
        loadOrderHistory(
          PagesApi([
            page([row(0)], count: 2, next: '/orders/?page=2'),
            page([row(1)], count: 3),
          ]),
        ),
        throwsFormatException,
      );
    },
  );
  test('missing or duplicate records do not claim completeness', () async {
    await expectLater(
      loadOrderHistory(
        PagesApi([
          page([row(0), row(0)], count: 2),
        ]),
      ),
      throwsFormatException,
    );
  });
  test('auth change during read stops additional pages', () async {
    var current = true;
    final api = PagesApi([
      page([row(0)], count: 2, next: '/orders/?page=2'),
    ])..gate = Completer<void>();
    final future = loadOrderHistory(api, isCurrent: () => current);
    current = false;
    api.gate!.complete();
    await expectLater(future, throwsStateError);
    expect(api.calls.length, 1);
  });
  test('canonical filters reuse active mapping, reject unknown state', () {
    final orders = [...sample(), Order.fromJson(row(4, status: 'UNKNOWN'))];
    expect(historyFilter(orders, HistoryFilter.active).map((o) => o.id), [
      'order-0',
    ]);
    expect(historyFilter(orders, HistoryFilter.completed).map((o) => o.id), [
      'order-1',
    ]);
    expect(historyFilter(orders, HistoryFilter.cancelled).length, 2);
    expect(historyFilter(orders, HistoryFilter.all).length, 5);
    expect(trackingRole('DELIVERED').ink, isNot(trackingRole('CANCELLED').ink));
  });
  for (final language in ['en', 'fa', 'ps']) {
    testWidgets('compact layout and fixed left back in $language', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final r = router();
      addTearDown(r.dispose);
      await tester.pumpWidget(harness(r, language: language));
      await tester.pumpAndSettle();
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      final back = find.byKey(const Key('tracking-back'));
      expect(
        tester.getCenter(back).dx,
        language == 'en' ? lessThan(60) : greaterThan(330),
      );
      final icon = tester.widget<Icon>(
        find.descendant(of: back, matching: find.byType(Icon)),
      );
      expect(icon.icon, StitchSymbols.chevronLeft);
      expect(icon.icon!.matchTextDirection, isTrue);
      expect(find.byType(HistoryCard), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Profile orders'), findsOneWidget);
    });
  }
  testWidgets('small screen large text stays usable', (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final r = router();
    addTearDown(r.dispose);
    await tester.pumpWidget(harness(r, language: 'fa', scale: 1.4));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'totals are server grand_total and count distinct snapshot lines',
    (tester) async {
      final r = router();
      addTearDown(r.dispose);
      await tester.pumpWidget(harness(r, read: () async => [sample().first]));
      await tester.pumpAndSettle();
      expect(find.text('777.25\u00a0AFN'), findsOneWidget);
      expect(
        find.text('2 products · ${sample().first.packCount} packs'),
        findsOneWidget,
      );
      expect(find.text('220 AFN'), findsNothing);
    },
  );
  testWidgets('filters and exact active/past routes preserve context on Back', (
    tester,
  ) async {
    final r = router(direct: false);
    addTearDown(r.dispose);
    await tester.pumpWidget(harness(r));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile orders'));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('history-filter-active'))),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('history-filter-active')));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryCard), findsOneWidget);
    await tester.tap(find.text('Track order'));
    await tester.pumpAndSettle();
    expect(find.text('Exact order-0'), findsOneWidget);
    await tester.tap(find.text('Exact order-0'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryCard), findsOneWidget);
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('history-filter-completed'))),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('history-filter-completed')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    expect(find.text('Exact order-1'), findsOneWidget);
    await tester.tap(find.text('Exact order-1'));
    await tester.pumpAndSettle();
    expect(find.text('Delivered'), findsOneWidget);
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('history-filter-cancelled'))),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('history-filter-cancelled')));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryCard), findsNWidgets(2));
  });
  testWidgets(
    'empty history uses one shopping action and no misleading filters',
    (tester) async {
      final r = router();
      addTearDown(r.dispose);
      await tester.pumpWidget(harness(r, read: () async => []));
      await tester.pumpAndSettle();
      expect(find.text('No orders yet'), findsOneWidget);
      expect(find.text('All orders'), findsNothing);
      await tester.tap(find.text('Start shopping'));
      await tester.pumpAndSettle();
      expect(find.text('Shopping context'), findsOneWidget);
    },
  );
  testWidgets('empty filtered history retains tabs and has no shopping CTA', (
    tester,
  ) async {
    final r = router();
    addTearDown(r.dispose);
    await tester.pumpWidget(harness(r, read: () async => [sample().first]));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('history-filter-completed'))),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('history-filter-completed')));
    await tester.pumpAndSettle();
    expect(find.text('No orders with this status'), findsOneWidget);
    expect(find.text('Start shopping'), findsNothing);
  });
  testWidgets('offline is neutral; retry reloads, no Snackbar', (tester) async {
    var fail = true;
    final r = router();
    addTearDown(r.dispose);
    await tester.pumpWidget(
      harness(
        r,
        read: () async {
          if (fail) throw const ApiException('Private raw error');
          return sample();
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Private raw error'), findsNothing);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryCard), findsWidgets);
  });
  testWidgets('failed refresh retains complete same-owner history inline', (
    tester,
  ) async {
    var fail = false;
    final r = router();
    addTearDown(r.dispose);
    await tester.pumpWidget(
      harness(
        r,
        read: () async {
          if (fail) throw const ApiException('Failed', statusCode: 500);
          return sample();
        },
      ),
    );
    await tester.pumpAndSettle();
    fail = true;
    await tester.tap(find.byTooltip('Refresh orders'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryCard), findsWidgets);
    expect(
      find.text('Could not refresh. Showing the last loaded orders.'),
      findsOneWidget,
    );
  });
}
