import 'dart:io';
import 'dart:ui' as ui;

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/addresses/addresses_screen.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_screen.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_readiness.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_components.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'v2_addresses_test.dart' as support;

Medicine medicine({
  String id = 'sku-5',
  bool rx = false,
  String? purchaseMode,
}) => Medicine.fromJson({
  'id': id,
  'sku': id,
  'brand_name': 'Amlo',
  'brand_name_dari': 'املو',
  'strength': '5 mg',
  'pack_size': '20 tablets',
  'dosage_form': {'name': 'tablet'},
  'prescription_required': rx,
  'demo_purchase_mode': purchaseMode,
  'price': '60.00',
  'available_quantity': 10,
});
CartItem line({
  String id = 'sku-5',
  bool rx = false,
  String? prescription = 'rx',
  int quantity = 2,
  int stock = 10,
  String? purchaseMode,
}) => CartItem(
  id: 'line-$id',
  medicine: medicine(id: id, rx: rx, purchaseMode: purchaseMode),
  quantity: quantity,
  availableQuantity: stock,
  unitPrice: '60.00',
  lineTotal: '${60 * quantity}.00',
  prescriptionId: prescription,
);
Cart cart({
  bool rx = false,
  String? prescription = 'rx',
  int quantity = 2,
  int stock = 10,
}) => Cart(
  id: 'cart',
  items: [
    line(rx: rx, prescription: prescription, quantity: quantity, stock: stock),
  ],
  subtotal: '${60 * quantity}.00',
);
Prescription prescription({
  String status = 'APPROVED',
  bool usable = true,
  int max = 2,
  String medicineId = 'sku-5',
  DateTime? expiry,
}) => Prescription.fromJson({
  'id': 'rx',
  'status': status,
  'created_at': '2026-01-01T00:00:00Z',
  'can_add_to_cart': usable,
  'expires_at': (expiry ?? DateTime.now().add(const Duration(days: 2)))
      .toIso8601String(),
  'authorized_medicines': [
    {
      'id': 'authorization',
      'medicine_id': medicineId,
      'medicine_name': 'Amlo',
      'max_quantity': max,
    },
  ],
});

class ReviewCart extends CartController {
  ReviewCart(this.current);
  Cart current;
  Cart? afterRefresh;
  @override
  Future<Cart> build() async => current;
  @override
  Future<void> refresh() async {
    current = afterRefresh ?? current;
    state = AsyncData(current);
  }
}

class GuestAuth extends AuthController {
  @override
  Future<User?> build() async => null;
}

class InterruptedReceiptStore extends CartDraftStore {
  int attempts = 0;
  @override
  Future<String?> receipt(String owner) async {
    if (++attempts == 1) throw StateError('temporarily locked');
    return 'quote-a';
  }
}

class CheckoutApi extends support.AddressApi {
  bool fail = false, lostReceipt = false, configuredMethods = false;
  int? lostStatus;
  bool unreadableReceipt = false;
  String quotePricing = 'p1';
  bool closed = false;
  String fee = '0.00';
  bool changeDeliveryOnPlacement = false;
  Prescription? authorization;
  final reads = <String>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    reads.add(path);
    if (path == '/orders/accepted/' && lostReceipt) {
      expect(query?['checkout_version'], 'quote-a');
      if (unreadableReceipt) throw const FormatException('truncated receipt');
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        data:
            {
                  'id': 'mock-order',
                  'order_number': 'TEST',
                  'grand_total': '120.00',
                  'status': 'PENDING',
                  'placed_at': '2026-01-01T00:00:00Z',
                }
                as T,
      );
    }
    if (path.startsWith('/addresses/')) {
      return Response<T>(
        data: support.address(path.split('/')[2]).toJson() as T,
        requestOptions: RequestOptions(path: path),
      );
    }
    if (path.startsWith('/prescriptions/')) {
      final p = authorization ?? prescription();
      return Response<T>(
        data:
            {
                  'id': p.id,
                  'status': p.status,
                  'created_at': p.createdAt.toIso8601String(),
                  'expires_at': p.expiresAt!.toIso8601String(),
                  'can_add_to_cart': p.canAddToCart,
                  'authorized_medicines': p.authorizedMedicines
                      .map(
                        (a) => {
                          'id': a.id,
                          'medicine_id': a.medicineId,
                          'medicine_name': a.medicineName,
                          'max_quantity': a.maxQuantity,
                        },
                      )
                      .toList(),
                }
                as T,
        requestOptions: RequestOptions(path: path),
      );
    }
    throw StateError(path);
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    if (path == '/orders/quote/') {
      if (closed) {
        throw const ApiException(
          'Closed',
          code: 'ordering_closed',
          statusCode: 403,
        );
      }
      final addressId = (data as Map)['address_id'];
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        data:
            {
                  'address_id': addressId,
                  'payment_method': data['payment_method'],
                  'delivery_method': data['delivery_method'],
                  if (configuredMethods) ...{
                    'payment_options': ['CASH_ON_DELIVERY', 'BANK_TRANSFER'],
                    'delivery_options': ['STANDARD', 'EXPRESS'],
                  },
                  'pricing_version': quotePricing,
                  'checkout_version': fee == '0.00'
                      ? 'quote-$addressId'
                      : 'quote-$addressId-revised',
                  'gross_subtotal': '120.00',
                  'subtotal': '120.00',
                  'discount_total': '0.00',
                  'delivery_fee': fee,
                  'total': fee == '0.00' ? '120.00' : '130.00',
                  'product_count': 1,
                  'pack_count': 2,
                }
                as T,
      );
    }
    posts.add((path, data));
    if (lostReceipt) {
      throw ApiException('Connection interrupted', statusCode: lostStatus);
    }
    if (changeDeliveryOnPlacement) {
      changeDeliveryOnPlacement = false;
      fee = '10.00';
      throw const ApiException(
        'Delivery quote changed',
        code: 'checkout_changed',
      );
    }
    if (fail) {
      throw const ApiException(
        'Insufficient stock. Please edit your cart.',
        statusCode: 400,
      );
    }
    return Response<T>(
      data:
          {
                'id': 'mock-order',
                'order_number': 'TEST',
                'status': 'PENDING',
                'grand_total': '120.00',
                'placed_at': DateTime.now().toIso8601String(),
              }
              as T,
      requestOptions: RequestOptions(path: path),
    );
  }
}

GoRouter router() => GoRouter(
  initialLocation: '/previous',
  routes: [
    GoRoute(
      path: '/previous',
      builder: (_, _) => const Scaffold(body: Text('Previous Cart context')),
    ),
    GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
    GoRoute(
      path: '/addresses',
      builder: (_, _) => const AddressesScreen(selectForCheckout: true),
    ),
    GoRoute(
      path: '/cart',
      builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => context.pop(),
          child: const Text('Return to review'),
        ),
      ),
    ),
    GoRoute(
      path: '/prescription',
      builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => context.pop(),
          child: const Text('Return from prescription'),
        ),
      ),
    ),
    GoRoute(
      path: '/orders/:id/confirmation',
      builder: (_, state) => Scaffold(
        body: Text('Created order receipt ${(state.extra! as Order).id}'),
      ),
    ),
    GoRoute(
      path: '/orders/:id',
      builder: (_, state) => Scaffold(
        body: Text('Existing order screen ${state.pathParameters['id']}'),
      ),
    ),
    GoRoute(
      path: '/login',
      builder: (_, state) => Scaffold(
        body: Text('Sign in return ${state.uri.queryParameters['returnTo']}'),
      ),
    ),
  ],
);

Widget harness(
  GoRouter router,
  ReviewCart cart,
  CheckoutApi api, {
  String language = 'en',
  List<Address>? addresses,
  support.MemoryCache? cache,
  CartDraftStore? receiptStore,
  Brightness brightness = Brightness.light,
  bool guest = false,
}) => ProviderScope(
  overrides: [
    authProvider.overrideWith(guest ? GuestAuth.new : support.DemoAuth.new),
    cartProvider.overrideWith(() => cart),
    appSettingsProvider.overrideWith(() => support.Settings(language)),
    addressesProvider.overrideWith(
      (_) => Stream.value(
        addresses ??
            [
              support.address('a', isDefault: true),
              support.address('b', label: 'Work'),
            ],
      ),
    ),
    notificationsProvider.overrideWith((_) async => []),
    apiClientProvider.overrideWithValue(api),
    localCacheProvider.overrideWithValue(cache ?? support.MemoryCache()),
    if (receiptStore != null)
      cartDraftStoreProvider.overrideWithValue(receiptStore),
  ],
  child: MaterialApp.router(
    debugShowCheckedModeBanner: false,
    theme: buildV2Theme(brightness: brightness),
    routerConfig: router,
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa'), Locale('ps')],
    localizationsDelegates: const [
      PashtoControlsDelegate(),
      ...GlobalMaterialLocalizations.delegates,
    ],
  ),
);

Future<void> open(WidgetTester tester, GoRouter route, Widget app) async {
  await tester.pumpWidget(app);
  route.push('/checkout');
  await tester.pumpAndSettle();
}

Future<void> confirm(WidgetTester tester) async {
  final place = find.byKey(const Key('checkout-place'));
  await tester.scrollUntilVisible(
    place,
    240,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(place);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('checkout-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'Locked receipt storage stays safe and can be retried without another order',
    (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()..lostReceipt = true;
      final store = InterruptedReceiptStore();
      await open(
        tester,
        route,
        harness(route, ReviewCart(cart()), api, receiptStore: store),
      );
      final place = find.byKey(const Key('checkout-place'));
      expect(tester.widget<FilledButton>(place).onPressed, isNull);
      expect(find.byKey(const Key('checkout-retry-storage')), findsOneWidget);
      await tester.tap(find.byKey(const Key('checkout-retry-storage')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(place).onPressed, isNull);
      expect(store.attempts, 2);
      await tester.tap(find.byKey(const Key('checkout-recover-receipt')));
      await tester.pumpAndSettle();
      expect(api.posts, isEmpty);
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
    },
  );

  testWidgets(
    'A malformed receipt response preserves the original read-only recovery route',
    (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()
        ..lostReceipt = true
        ..unreadableReceipt = true;
      await open(tester, route, harness(route, ReviewCart(cart()), api));
      await confirm(tester);
      final recovery = find.byKey(const Key('checkout-recover-receipt'));
      await tester.tap(recovery);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('checkout-place')))
            .onPressed,
        isNull,
      );
      api.unreadableReceipt = false;
      await tester.tap(recovery);
      await tester.pumpAndSettle();
      expect(api.posts, hasLength(1));
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
    },
  );

  for (final lang in ['fa', 'ps', 'en']) {
    testWidgets('HTTP 408 keeps one checkout receipt in $lang', (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()
        ..lostReceipt = true
        ..lostStatus = 408;
      final dir = Platform.environment['CHECKOUT_CAPTURE_DIR'];
      if (dir != null) {
        for (final font in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          await (FontLoader('Vazirmatn')
                ..addFont(rootBundle.load('assets/fonts/Vazirmatn-$font.ttf')))
              .load();
        }
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        await (FontLoader(
          'StitchSymbols',
        )..addFont(rootBundle.load('assets/fonts/StitchSymbols.ttf'))).load();
      }
      tester.view.physicalSize = Size(lang == 'en' ? 360 : 390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      DariStrings.configure(lang);
      addTearDown(() => DariStrings.configure('fa'));
      await open(
        tester,
        route,
        RepaintBoundary(
          key: key,
          child: harness(
            route,
            ReviewCart(cart()),
            api,
            language: lang,
            brightness: lang == 'ps' ? Brightness.dark : Brightness.light,
          ),
        ),
      );
      await confirm(tester);
      if (dir != null) {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$dir/checkout-timeout-$lang.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      expect(find.byKey(const Key('checkout-recover-receipt')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('checkout-place')))
            .onPressed,
        isNull,
      );
      expect(find.textContaining('The order was not placed'), findsNothing);
      final disabledText = tester.widgetList<Text>(
        find.descendant(
          of: find.byKey(const Key('checkout-place')),
          matching: find.byType(Text),
        ),
      );
      expect(disabledText, hasLength(2));
      expect(
        disabledText.map((text) => text.style?.color),
        everyElement(isNot(Colors.white)),
      );
      await tester.tap(find.byKey(const Key('checkout-recover-receipt')));
      await tester.pumpAndSettle();
      expect(api.posts, hasLength(1));
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
    });
  }
  test('Cart retains backend exact prescription ID', () {
    expect(
      CartItem.fromJson({
        'id': 'line',
        'medicine': medicine().toJson(),
        'quantity': 1,
        'prescription': 'exact-rx',
      }).prescriptionId,
      'exact-rx',
    );
  });
  test(
    'Rx validates exact SKU, quantity, status, expiry and server usability',
    () {
      final now = DateTime.now();
      expect(checkoutPrescriptionsValid(cart(), [], now), true);
      expect(
        checkoutPrescriptionsValid(cart(rx: true), [prescription()], now),
        true,
      );
      expect(
        checkoutPrescriptionsValid(cart(rx: true, prescription: null), [
          prescription(),
        ], now),
        false,
      );
      expect(
        checkoutPrescriptionsValid(cart(rx: true), [
          prescription(medicineId: 'sku-10'),
        ], now),
        false,
      );
      expect(
        checkoutPrescriptionsValid(cart(rx: true, quantity: 3), [
          prescription(),
        ], now),
        false,
      );
      expect(
        checkoutPrescriptionsValid(cart(rx: true), [
          prescription(status: 'CANCELLED'),
        ], now),
        false,
      );
      expect(
        checkoutPrescriptionsValid(cart(rx: true), [
          prescription(usable: false),
        ], now),
        false,
      );
      expect(
        checkoutPrescriptionsValid(cart(rx: true), [
          prescription(expiry: now),
        ], now),
        false,
      );
      final mixed = Cart(
        id: 'mixed',
        items: [
          line(rx: true),
          line(id: 'sku-10', rx: true, prescription: 'another'),
        ],
        subtotal: '240.00',
      );
      expect(checkoutPrescriptionsValid(mixed, [prescription()], now), false);
    },
  );
  test('review checkout keeps explicit prescription links enforceable', () {
    final unlinked = line(
      rx: true,
      prescription: null,
      purchaseMode: 'review_standard',
    );
    final linked = line(rx: true, purchaseMode: 'review_standard');
    expect(unlinked.requiresPrescription, isTrue);
    expect(linked.requiresPrescription, isTrue);
    final cart = Cart(id: 'review', items: [unlinked], subtotal: '120.00');
    expect(checkoutPrescriptionsValid(cart, [], DateTime.now()), isFalse);
  });
  for (final language in ['en', 'fa']) {
    testWidgets(
      'nested fixed Back, exact review metadata and COD only $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final route = router();
        addTearDown(route.dispose);
        await open(
          tester,
          route,
          harness(route, ReviewCart(cart()), CheckoutApi(), language: language),
        );
        expect(find.byType(V2Navigation), findsNothing);
        final back = find.byKey(const Key('address-back'));
        final icon = tester.widget<Icon>(
          find.descendant(of: back, matching: find.byType(Icon)),
        );
        expect(icon.icon!.matchTextDirection, isTrue);
        expect(
          tester.getCenter(back).dx,
          language == 'en' ? lessThan(80) : greaterThan(310),
        );
        expect(find.byKey(const Key('checkout-default')), findsOneWidget);
        expect(
          find.byType(TextField),
          findsNothing,
        ); // No unsupported delivery-note persistence.
        await tester.scrollUntilVisible(
          find.byType(CheckoutSummary),
          220,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(find.text('—'), findsNothing);
        expect(
          tester
              .widget<CheckoutSummary>(find.byType(CheckoutSummary))
              .quote!
              .fee,
          '0.00',
        );
        expect(tester.takeException(), isNull);
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.text('Previous Cart context'), findsOneWidget);
      },
    );
  }
  testWidgets(
    'Change selects exact non-default ID, no address write; Edit Cart preserves review',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi();
      final cache = support.MemoryCache();
      await open(
        tester,
        route,
        harness(route, ReviewCart(cart()), api, cache: cache),
      );
      await tester.tap(find.byKey(const Key('checkout-change-address')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('address-b')));
      await tester.pumpAndSettle();
      expect(cache.selected, 'b');
      expect(api.patches, isEmpty);
      expect(find.byKey(const Key('checkout-default')), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('checkout-edit-cart')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('checkout-edit-cart')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Return to review'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Street b'),
        -240,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Street b'), findsOneWidget);
      await confirm(tester);
      expect(api.posts.single.$1, '/orders/');
      expect(api.posts.single.$2, {
        'address_id': 'b',
        'channel': 'mobile',
        'pricing_version': 'p1',
        'checkout_version': 'quote-b',
        'replay': true,
        'payment_method': 'CASH_ON_DELIVERY',
        'delivery_method': 'STANDARD',
      });
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
      expect(route.canPop(), false);
    },
  );
  testWidgets(
    'Backend failure preserves exact address/cart and shows inline error',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()..fail = true;
      final state = ReviewCart(cart());
      await open(tester, route, harness(route, state, api));
      await confirm(tester);
      await tester.ensureVisible(find.byKey(const Key('checkout-error')));
      expect(
        find.text(
          'This quantity is unavailable. Review the quantity in your cart.',
        ),
        findsOneWidget,
      );
      expect(state.current.items.single.quantity, 2);
      await tester.scrollUntilVisible(
        find.text('Street a'),
        -240,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Street a'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('checkout-place')),
        240,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('checkout-place')))
            .onPressed,
        isNotNull,
      );
    },
  );
  testWidgets('closed launch explains the pause without enabling submission', (
    tester,
  ) async {
    final route = router();
    addTearDown(route.dispose);
    final api = CheckoutApi()..closed = true;
    await open(tester, route, harness(route, ReviewCart(cart()), api));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('checkout-place')))
          .onPressed,
      isNull,
    );
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -1500),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Online ordering is closed'), findsOneWidget);
    expect(api.posts, isEmpty);
  });
  testWidgets(
    'Lost checkout response survives restart and checks the owned receipt without placing another order',
    (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()..lostReceipt = true;
      await open(tester, route, harness(route, ReviewCart(cart()), api));
      await confirm(tester);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('checkout-place')))
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      final reopened = router();
      addTearDown(reopened.dispose);
      await open(tester, reopened, harness(reopened, ReviewCart(cart()), api));
      await tester.tap(find.byKey(const Key('checkout-recover-receipt')));
      await tester.pumpAndSettle();
      expect(api.posts, hasLength(1));
      expect(api.reads, contains('/orders/accepted/'));
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
    },
  );

  testWidgets(
    'Only server-enabled alternatives may be chosen and are submitted with the quote',
    (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()..configuredMethods = true;
      await open(tester, route, harness(route, ReviewCart(cart()), api));
      final bank = find.byKey(const ValueKey('checkout-method-bank'));
      await tester.scrollUntilVisible(
        bank,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(bank);
      await tester.pumpAndSettle();
      final express = find.text('Express delivery');
      await Scrollable.ensureVisible(tester.element(express), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(express);
      await tester.pumpAndSettle();
      await confirm(tester);
      final p = api.posts.single.$2 as Map;
      expect(p['payment_method'], 'BANK_TRANSFER');
      expect(p['delivery_method'], 'EXPRESS');
    },
  );
  testWidgets(
    'changed delivery price needs a newly confirmed address-bound quote',
    (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi()..changeDeliveryOnPlacement = true;
      await open(tester, route, harness(route, ReviewCart(cart()), api));
      await confirm(tester);
      expect(api.posts, hasLength(1));
      expect(find.byKey(const Key('checkout-error')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(CheckoutSummary),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      final revised = tester
          .widget<CheckoutSummary>(find.byType(CheckoutSummary))
          .quote!;
      expect(revised.fee, '10.00');
      expect(revised.total, '130.00');
      expect(api.posts, hasLength(1));
      await confirm(tester);
      expect((api.posts.last.$2 as Map)['checkout_version'], 'quote-a-revised');
      expect(find.text('Created order receipt mock-order'), findsOneWidget);
    },
  );
  testWidgets('Missing Rx and missing address disable submission', (
    tester,
  ) async {
    final route = router();
    addTearDown(route.dispose);
    final api = CheckoutApi();
    await open(
      tester,
      route,
      harness(
        route,
        ReviewCart(cart(rx: true, prescription: null)),
        api,
        addresses: [],
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('checkout-place')),
      240,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('checkout-place')))
          .onPressed,
      isNull,
    );
    await tester.scrollUntilVisible(
      find.byType(CheckoutPrescription),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byType(CheckoutPrescription), findsOneWidget);
    expect(api.posts, isEmpty);
  });
  testWidgets(
    'Resolved Rx permits review but expired preflight cannot submit',
    (tester) async {
      final route = router();
      addTearDown(route.dispose);
      final api = CheckoutApi();
      await open(
        tester,
        route,
        harness(route, ReviewCart(cart(rx: true)), api),
      );
      await tester.scrollUntilVisible(
        find.byType(CheckoutPrescription),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        tester
            .widget<CheckoutPrescription>(find.byType(CheckoutPrescription))
            .valid,
        true,
      );
      api.authorization = prescription(usable: false);
      await confirm(tester);
      expect(api.posts, isEmpty);
      expect(find.byKey(const Key('checkout-error')), findsOneWidget);
    },
  );
  testWidgets('Latest stock is checked again before an order request', (
    tester,
  ) async {
    final route = router();
    addTearDown(route.dispose);
    final api = CheckoutApi();
    final state = ReviewCart(cart())..afterRefresh = cart(stock: 1);
    await open(tester, route, harness(route, state, api));
    await confirm(tester);
    expect(api.posts, isEmpty);
  });
  testWidgets('Guest may review; identity action returns to Checkout', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final route = router();
    addTearDown(route.dispose);
    await open(
      tester,
      route,
      harness(
        route,
        ReviewCart(cart()),
        CheckoutApi(),
        guest: true,
        addresses: [],
      ),
    );
    expect(find.byType(V2Navigation), findsNothing);
    await tester.tap(find.byKey(const Key('checkout-change-address')));
    await tester.pumpAndSettle();
    expect(find.text('Sign in return /checkout'), findsOneWidget);
  });
  testWidgets('Large cart review builds rows lazily', (tester) async {
    final route = router();
    addTearDown(route.dispose);
    final large = Cart(
      id: 'large',
      items: List.generate(100, (i) => line(id: 'sku-$i')),
      subtotal: '12000.00',
    );
    await open(tester, route, harness(route, ReviewCart(large), CheckoutApi()));
    expect(find.byType(CheckoutItem).evaluate().length, lessThan(100));
    expect(tester.takeException(), isNull);
  });
}
