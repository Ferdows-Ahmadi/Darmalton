import 'package:darmalton_pharmacy/src/features/orders/order_receipt_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:darmalton_pharmacy/src/core/api_endpoint_manager.dart';
import 'package:darmalton_pharmacy/src/app.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_refresh.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'support/order_confirmation_fixture.dart';
import 'v2_addresses_test.dart' as support;

GoRouter routes(Order order) => GoRouter(
  initialLocation: '/confirmation',
  routes: [
    GoRoute(
      path: '/confirmation',
      builder: (_, _) => OrderConfirmationScreen(order: order),
    ),
    GoRoute(
      path: '/orders',
      builder: (_, _) => const Scaffold(body: Text('Orders destination')),
    ),
    GoRoute(
      path: '/orders/:id',
      builder: (_, state) =>
          Scaffold(body: Text('Track ${state.pathParameters['id']}')),
    ),
    GoRoute(
      path: '/catalogue',
      builder: (_, _) => const Scaffold(body: Text('Home destination')),
    ),
  ],
);

Widget harness(
  GoRouter router, {
  String language = 'en',
  double scale = 1,
  Medicine? media,
}) => ProviderScope(
  overrides: [
    authProvider.overrideWith(support.DemoAuth.new),
    cartProvider.overrideWith(support.EmptyCart.new),
    orderProvider.overrideWith((_, _) async => confirmationFixture()),
    trackingOrderProvider.overrideWith((_, _) async => confirmationFixture()),
    notificationsProvider.overrideWith((_) async => []),
    appSettingsProvider.overrideWith(() => support.Settings(language)),
    medicineProvider.overrideWith(
      (_, id) => media == null ? const Stream.empty() : Stream.value(media),
    ),
  ],
  child: MaterialApp.router(
    routerConfig: router,
    theme: buildV2Theme(),
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
    200,
    maxScrolls: 1500,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'order thumbnails use the active API and retain an icon when unavailable',
    (tester) async {
      const origin = 'http://127.0.0.1:8032';
      const path =
          '/api/v1/medicine-images/exact-pack/content/?size=thumbnail&v=receipt';
      final endpoint = ApiEndpointManager(
        developmentMode: false,
        configuredEndpoint: '$origin/api/v1',
      );
      addTearDown(endpoint.dispose);
      Future<void> show(String? url) => tester.pumpWidget(
        ProviderScope(
          overrides: [apiEndpointManagerProvider.overrideWithValue(endpoint)],
          child: MaterialApp(
            home: OrderPackThumbnail(
              snapshot: url == null
                  ? null
                  : ExactPackSnapshot({'thumbnail_url': url}),
            ),
          ),
        ),
      );
      for (final source in [path, 'http://backend:8000$path']) {
        await show(source);
        final finder = find.byType(CachedNetworkImage);
        final image = tester.widget<CachedNetworkImage>(finder);
        expect(image.imageUrl, '$origin$path');
        final context = tester.element(finder);
        final failed = image.errorWidget!(context, image.imageUrl, Exception());
        final loading = image.placeholder!(context, image.imageUrl);
        expect((failed as Icon).icon, Icons.medication_outlined);
        expect((loading as Icon).icon, Icons.medication_outlined);
      }
      for (final source in [
        null,
        '',
        '/api/v1/account/',
        'https://example.test/photo.png',
      ]) {
        await show(source);
        expect(find.byType(CachedNetworkImage), findsNothing);
        expect(find.byIcon(Icons.medication_outlined), findsOneWidget);
      }
    },
  );
  test(
    'Receipt retains exact SKU, Rx snapshot and canonical totals; old optional fields remain compatible',
    () {
      final order = confirmationFixture(rx: true);
      expect(order.items.first.medicineId, amlo5Id);
      expect(order.prescriptionStatusSnapshot, 'APPROVED');
      expect(order.prescriptionId, isNotNull);
      expect(order.deliveryFee, '0.00');
      final json = confirmationFixtureJson()
        ..remove('prescription_id')
        ..remove('prescription_status_snapshot');
      (json['items'] as List).first.remove('medicine_id');
      final old = Order.fromJson(json);
      expect(old.items.first.medicineId, isNull);
      expect(old.prescriptionStatusSnapshot, '');
      expect(createdOrderForConfirmation(order, order.id), same(order));
      expect(createdOrderForConfirmation(order, 'different'), isNull);
      expect(createdOrderForConfirmation(null, order.id), isNull);
    },
  );

  testWidgets(
    'Real route redirects missing or mismatched receipt to exact owner-scoped detail',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final router = container.read(routerProvider);
      addTearDown(router.dispose);
      router.go('/orders/$confirmationFixtureId/confirmation');
      await tester.pumpWidget(harness(router));
      await tester.pump();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/orders/$confirmationFixtureId',
      );
      router.go('/orders/different/confirmation', extra: confirmationFixture());
      await tester.pump();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/orders/different',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final language in ['en', 'fa']) {
    for (final width in [390.0, 320.0]) {
      testWidgets('Compact safe receipt and fixed Back $language $width', (
        tester,
      ) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = routes(confirmationFixture());
        addTearDown(router.dispose);
        await tester.pumpWidget(harness(router, language: language));
        await tester.pumpAndSettle();
        expect(find.byType(V2Navigation), findsNothing);
        final back = find.byKey(const Key('confirmation-back'));
        expect(
          tester.getCenter(back).dx,
          language == 'en' ? lessThan(60) : greaterThan(width - 60),
        );
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: back, matching: find.byType(Icon)),
              )
              .icon!
              .matchTextDirection,
          isTrue,
        );
        final number = tester.widget<Text>(
          find.byKey(const Key('confirmation-order-number')),
        );
        expect(number.data, 'UI-TEST-RECEIPT-001');
        expect(number.textDirection, TextDirection.ltr);
        expect(find.text('Default'), findsNothing);
        expect(find.text('Change'), findsNothing);
        expect(find.byType(ConfirmationPrescription), findsNothing);
        await reveal(tester, find.byKey(const Key('confirmation-shop')));
        expect(
          tester.getBottomRight(find.byKey(const Key('confirmation-shop'))).dy,
          lessThanOrEqualTo(820),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.text('Orders destination'), findsOneWidget);
      });
    }
  }

  testWidgets(
    'All commercial/address data stays snapshot-owned despite live product differences',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: OrderReceiptScreen(id: confirmationFixtureId),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      final differentLive = Medicine.fromJson({
        'id': amlo5Id,
        'brand_name': 'Renamed live product',
        'strength': '99 mg',
        'price': '999.00',
        'pack_size': '99 tablets',
        'image_url': '',
      });
      await tester.pumpWidget(harness(router, media: differentLive));
      await tester.pumpAndSettle();
      expect(find.text('Amlodipin'), findsNWidgets(2));
      expect(find.text('5 mg · Tablet'), findsOneWidget);
      expect(find.text('Renamed live product'), findsNothing);
      expect(find.text('99 tablets'), findsNothing);
      expect(find.text('Demo Street, House 12'), findsOneWidget);
      expect(find.text('Payment due on delivery'), findsOneWidget);
      expect(find.text('Paid'), findsNothing);
      await reveal(tester, find.byType(ConfirmationSummary));
      expect(find.text('0\u00a0AFN'), findsOneWidget);
      expect(find.text('220\u00a0AFN'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Copy uses canonical identifier without decorations', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'];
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
    final router = routes(confirmationFixture());
    addTearDown(router.dispose);
    await tester.pumpWidget(harness(router));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmation-copy')));
    await tester.pump();
    expect(copied, 'UI-TEST-RECEIPT-001');
    await tester.pumpWidget(const SizedBox()); // Dispose feedback timer.
  });

  for (final action in ['track', 'shop', 'system-back']) {
    testWidgets('$action leaves success safely and passes exact order ID', (
      tester,
    ) async {
      final router = routes(confirmationFixture());
      addTearDown(router.dispose);
      await tester.pumpWidget(harness(router));
      await tester.pumpAndSettle();
      if (action == 'system-back') {
        await tester.binding.handlePopRoute();
      } else {
        final target = find.byKey(Key('confirmation-$action'));
        await reveal(tester, target);
        await tester.tap(target);
      }
      await tester.pumpAndSettle();
      final path = router.routeInformationProvider.value.uri.path;
      expect(
        path,
        action == 'track'
            ? '/orders/$confirmationFixtureId'
            : action == 'shop'
            ? '/catalogue'
            : '/orders',
      );
      expect(router.canPop(), false);
    });
  }

  for (final status in [
    'APPROVED',
    'CLARIFICATION_REQUESTED',
    'CANCELLED',
    'UNDER_REVIEW',
  ]) {
    testWidgets('Prescription snapshot semantic state $status', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildV2Theme(),
            home: Scaffold(body: ConfirmationPrescription(status: status)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final icon = tester.widget<Icon>(find.byIcon(Icons.description_outlined));
      expect(icon.color, switch (status) {
        'APPROVED' => V2.success,
        'CLARIFICATION_REQUESTED' => CartColors.prescription,
        'CANCELLED' => CartColors.destructive,
        _ => V2.body,
      });
    });
  }

  testWidgets(
    'Larger text and long receipt remain scrollable without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final json = confirmationFixtureJson(rx: true);
      json['items'] = List.generate(
        100,
        (i) => {
          ...(json['items'] as List).first as Map<String, dynamic>,
          'id': 'line-$i',
        },
      );
      final router = routes(Order.fromJson(json));
      addTearDown(router.dispose);
      await tester.pumpWidget(harness(router, language: 'fa', scale: 1.4));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmationItem).evaluate().length, lessThan(100));
      await reveal(tester, find.byKey(const Key('confirmation-shop')));
      expect(tester.takeException(), isNull);
    },
  );
}
