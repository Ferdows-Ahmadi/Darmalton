import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart'
    show MainScaffold, CustomerDestination;
import 'package:darmalton_pharmacy/src/features/cart/cart_components.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

CartItem item(
  String id, {
  int quantity = 1,
  bool rx = false,
  int stock = 8,
}) => CartItem(
  id: 'line-$id',
  quantity: quantity,
  availableQuantity: stock,
  // Deliberately differs from medicine.price: Cart must use CartItem authority.
  unitPrice: '60.50',
  lineTotal: quantity == 2 ? '121.00' : '60.50',
  medicine: Medicine.fromJson({
    'id': 'sku-$id',
    'sku': 'MED-$id',
    'brand_name': 'Amlodipin $id',
    'brand_name_dari': 'املو $id',
    'strength': id == 'b' ? '10mg' : '5mg',
    'pack_size': '20 tablets',
    'dosage_form': {'name': 'Tablet', 'name_dari': 'قرص'},
    'prescription_required': rx,
    'price': '999.00',
    'available_quantity': stock,
  }),
);

class CartSpy extends CartController {
  CartSpy(this.rows);
  List<CartItem> rows;
  final quantities = <(String, String, int)>[];
  final removed = <String>[];
  String? failRemove;
  bool failQuantity = false;
  Completer<void>? pending;
  Cart get cart => Cart(
    id: 'demo',
    items: List.of(rows),
    subtotal: rows
        .fold<double>(0, (sum, row) => sum + double.parse(row.lineTotal!))
        .toStringAsFixed(2),
  );
  @override
  Future<Cart> build() async => cart;
  @override
  Future<void> updateQuantity(CartItem row, int quantity) async {
    quantities.add((row.id, row.medicine.id, quantity));
    if (pending != null) await pending!.future;
    if (failQuantity) throw const ApiException('Quantity not available');
    rows = rows
        .map(
          (i) => i.id == row.id
              ? CartItem(
                  id: i.id,
                  medicine: i.medicine,
                  quantity: quantity,
                  availableQuantity: i.availableQuantity,
                  unitPrice: i.unitPrice,
                  lineTotal: (60.5 * quantity).toStringAsFixed(2),
                )
              : i,
        )
        .toList();
    state = AsyncData(cart);
  }

  @override
  Future<void> remove(String id) async {
    if (id == failRemove) throw const ApiException('Could not remove item');
    removed.add(id);
    rows = rows.where((i) => i.id != id).toList();
    state = AsyncData(cart);
  }
}

class Settings extends AppSettingsController {
  Settings(this.language);
  final String language;
  @override
  Future<AppSettings> build() async => AppSettings(languageCode: language);
}

class GuestAuth extends AuthController {
  @override
  Future<User?> build() async => null;
}

Widget harness(
  CartSpy cart, {
  String language = 'en',
  double scale = 1,
  bool reduceMotion = false,
  CustomerDestination? rootDestination,
}) {
  final router = GoRouter(
    initialLocation: '/cart',
    routes: [
      GoRoute(
        path: '/cart',
        builder: (_, _) => rootDestination == null
            ? const CartScreen()
            : MainScaffold(
                destination: rootDestination,
                child: const SizedBox.shrink(),
              ),
      ),
      GoRoute(
        path: '/catalogue',
        builder: (_, _) => const Scaffold(body: Text('DISCOVERY')),
      ),
      GoRoute(
        path: '/checkout',
        builder: (_, _) => const Scaffold(body: Text('EXISTING_CHECKOUT')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      cartProvider.overrideWith(() => cart),
      authProvider.overrideWith(GuestAuth.new),
      appSettingsProvider.overrideWith(() => Settings(language)),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: buildV2Theme(),
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
    ),
  );
}

void main() {
  setUp(() => DariStrings.configure('en'));
  tearDown(() => DariStrings.configure('fa'));
  test(
    'approved Dari metadata preserves compound strength and pack quantities',
    () {
      DariStrings.configure('fa');
      expect(
        cartMetadata('156.25mg/5ml · Suspension'),
        '۱۵۶.۲۵ میلی‌گرام/۵ میلی‌لیتر · سوسپانسیون',
      );
      expect(cartMetadata('20 tablets'), '۲۰ قرص');
      expect(cartMetadata('6 sachets'), '۶ ساشه');
      expect(cartMetadata('1 retail pack'), '۱ بستهٔ پرچون');
    },
  );

  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.6]) {
      testWidgets(
        '$language Cart fits 320 at text scale $scale and retains exact SKU/Rx',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(320, 760));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          DariStrings.configure(language);
          final cart = CartSpy([
            item('a', quantity: 2),
            item('b'),
            item('rx', rx: true),
          ]);
          await tester.pumpWidget(
            harness(cart, language: language, scale: scale),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.descendant(
              of: find.byType(CartLineCard),
              matching: find.byIcon(Icons.favorite_outline),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byType(CartLineCard),
              matching: find.byIcon(Icons.favorite_border),
            ),
            findsNothing,
          );
          expect(
            find.text(
              language == 'en'
                  ? '60.5\u00a0AFN each'
                  : 'هر عدد ۶۰٫۵\u00a0افغانی',
            ),
            findsOneWidget,
          );
          expect(find.textContaining('999'), findsNothing);
          final profile = tester.getCenter(
            find.byKey(const Key('account-menu-button')),
          );
          final logo = tester.getCenter(find.byKey(const Key('home-wordmark')));
          final search = tester.getCenter(
            find.byKey(const Key('collapsed-home-search')),
          );
          expect(profile.dx, lessThan(logo.dx));
          expect(search.dx, greaterThan(logo.dx));
          expect(
            tester.widget<V2Navigation>(find.byType(V2Navigation)).cartCount,
            3,
          );
          expect(
            find.text(language == 'en' ? 'Your cart (3)' : 'سبد خرید شما (۳)'),
            findsOneWidget,
          );
          expect(
            tester
                .widget<V2Navigation>(find.byType(V2Navigation))
                .animateCartBadge,
            isTrue,
          );
          final rxLabel = find.text(
            language == 'en' ? 'Prescription required' : 'نیاز به نسخه',
          );
          final exactStrength = find.text(
            language == 'en' ? '10mg · Tablet' : '۱۰ میلی‌گرام · قرص',
          );
          await tester.scrollUntilVisible(
            exactStrength,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          expect(exactStrength, findsOneWidget);
          await tester.scrollUntilVisible(
            rxLabel,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          expect(rxLabel, findsOneWidget);
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart-checkout')),
            180,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(
            find.text(language == 'en' ? 'Items (3)' : 'محصولات (۳)'),
            findsOneWidget,
          );
          expect(find.text('—'), findsOneWidget);
          expect(find.textContaining('discount'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'quantity targets exact line/SKU, uses response totals and obeys bounds',
    (tester) async {
      final cart = CartSpy([item('a', stock: 2), item('b')]);
      await tester.pumpWidget(harness(cart));
      await tester.pumpAndSettle();
      final unchangedRow = tester
          .widgetList<CartLineCard>(find.byType(CartLineCard))
          .singleWhere((w) => w.item.id == 'line-b');
      await tester.tap(find.byKey(const ValueKey('minus-line-a')));
      expect(cart.quantities, isEmpty);
      await tester.tap(find.byKey(const ValueKey('plus-line-a')));
      await tester.pumpAndSettle();
      expect(cart.quantities, [('line-a', 'sku-a', 2)]);
      expect(
        identical(
          unchangedRow,
          tester
              .widgetList<CartLineCard>(find.byType(CartLineCard))
              .singleWhere((w) => w.item.id == 'line-b'),
        ),
        isTrue,
      );
      expect(find.text('121\u00a0AFN'), findsOneWidget);
      expect(find.text('181.5\u00a0AFN'), findsNWidgets(2));
      expect(
        tester.widget<V2Navigation>(find.byType(V2Navigation)).cartCount,
        2,
      );
      await tester.tap(find.byKey(const ValueKey('plus-line-a')));
      expect(cart.quantities.length, 1);
    },
  );

  for (final language in ['en', 'fa']) {
    for (final destination in CustomerDestination.values) {
      testWidgets(
        '$language shared ${destination.name} badge counts lines, not units',
        (tester) async {
          DariStrings.configure(language);
          final cart = CartSpy([item('a', quantity: 2), item('b')]);
          await tester.pumpWidget(
            harness(cart, language: language, rootDestination: destination),
          );
          await tester.pumpAndSettle();
          int badgeCount() =>
              tester.widget<V2Navigation>(find.byType(V2Navigation)).cartCount;
          expect(badgeCount(), 2);
          await cart.updateQuantity(cart.rows.first, 3);
          await tester.pumpAndSettle();
          expect(badgeCount(), 2);
          expect(cart.rows.first.quantity, 3);
          await cart.remove('line-b');
          await tester.pumpAndSettle();
          expect(badgeCount(), 1);
        },
      );
    }
  }

  testWidgets(
    'pending quantity does not accept duplicate mutations; validation leaves cart intact',
    (tester) async {
      final cart = CartSpy([item('a')])
        ..pending = Completer<void>()
        ..failQuantity = true;
      await tester.pumpWidget(harness(cart));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plus-line-a')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('plus-line-a')));
      expect(cart.quantities.length, 1);
      cart.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Quantity not available'), findsOneWidget);
      expect(cart.rows.single.quantity, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'remove needs confirmation, closes only exact row and preserves other SKUs',
    (tester) async {
      final cart = CartSpy([item('a'), item('b'), item('rx', rx: true)]);
      await tester.pumpWidget(harness(cart));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('remove-line-b')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cart.removed, isEmpty);
      await tester.tap(find.byKey(const ValueKey('remove-line-b')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-cart-remove')));
      await tester.pumpAndSettle();
      expect(cart.removed, ['line-b']);
      expect(find.byKey(const ValueKey('cart-row-line-b')), findsNothing);
      expect(find.byKey(const ValueKey('cart-row-line-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('cart-row-line-rx')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Clear all cancel/confirm and reduced motion produce empty discovery state',
    (tester) async {
      final cart = CartSpy([item('a'), item('b'), item('c')]);
      await tester.pumpWidget(harness(cart, reduceMotion: true));
      await tester.pumpAndSettle();
      for (final widget in tester.widgetList<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher),
      )) {
        expect(widget.duration, Duration.zero);
      }
      await tester.tap(find.byKey(const ValueKey('cart-clear-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cart.rows.length, 3);
      await tester.tap(find.byKey(const ValueKey('cart-clear-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-cart-remove')));
      await tester.pumpAndSettle();
      expect(cart.removed, ['line-a', 'line-b', 'line-c']);
      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(
        tester.widget<V2Navigation>(find.byType(V2Navigation)).cartCount,
        0,
      );
      await tester.tap(find.text('Browse products'));
      await tester.pumpAndSettle();
      expect(find.text('DISCOVERY'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'partial Clear all failure preserves unremoved rows and truthful totals',
    (tester) async {
      final cart = CartSpy([item('a'), item('b'), item('c')])
        ..failRemove = 'line-b';
      await tester.pumpWidget(harness(cart));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cart-clear-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-cart-remove')));
      await tester.pumpAndSettle();
      expect(cart.removed, ['line-a']);
      expect(cart.rows.map((i) => i.id), ['line-b', 'line-c']);
      expect(find.text('Could not remove item'), findsOneWidget);
      expect(find.byKey(const ValueKey('cart-row-line-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('cart-row-line-c')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Cart enters existing checkout only; large cart rows are lazy', (
    tester,
  ) async {
    final cart = CartSpy(List.generate(30, (n) => item('$n')));
    await tester.pumpWidget(harness(cart));
    await tester.pumpAndSettle();
    expect(find.byType(CartLineCard).evaluate().length, lessThan(15));
    expect(find.byKey(const ValueKey('cart-row-line-29')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('cart-checkout')),
      500,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cart-checkout')));
    await tester.pumpAndSettle();
    expect(find.text('EXISTING_CHECKOUT'), findsOneWidget);
    expect(cart.quantities, isEmpty);
    expect(cart.removed, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
