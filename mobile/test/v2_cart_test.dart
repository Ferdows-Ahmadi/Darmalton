import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_feedback.dart';
import 'dart:async';
import 'package:darmalton_pharmacy/src/presentation/v2/dosage_form_art.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart'
    show MainScaffold, CustomerDestination, MedicineImage;
import 'package:darmalton_pharmacy/src/features/cart/cart_components.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_screen.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_components.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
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
  CartSpy(this.rows, {this.cartId = 'demo'});
  final String cartId;
  List<CartItem> rows;
  final quantities = <(String, String, int)>[];
  final removed = <String>[];
  String? failRemove;
  bool failQuantity = false;
  Completer<void>? pending;
  Cart get cart => Cart(
    id: cartId,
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
                child: const Scaffold(appBar: V2CustomerTopBar()),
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
  testWidgets(
    'draft and conflict notices use the selected language direction',
    (tester) async {
      addTearDown(() => DariStrings.configure('fa'));
      for (final language in ['en', 'fa', 'ps']) {
        for (final id in ['draft:guest', 'draft:conflict']) {
          DariStrings.configure(language);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            harness(CartSpy([], cartId: id), language: language, scale: 1.3),
          );
          await tester.pumpAndSettle();
          final prefix = switch (language) {
            'en' => id == 'draft:guest' ? 'Draft on this device' : 'Some edits',
            'ps' => id == 'draft:guest' ? 'مسوده دلته' : 'ځینې بدلونونه',
            _ => id == 'draft:guest' ? 'پیش‌نویس روی' : 'تغییرات این دستگاه',
          };
          final notice = tester.widget<Text>(find.textContaining(prefix));
          expect(
            notice.textDirection,
            language == 'en' ? TextDirection.ltr : TextDirection.rtl,
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'cart and checkout use the exact retail pack and image fallback',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final row = CartItem.fromJson({
        'id': 'cart-1',
        'quantity': 1,
        'unit_price': '60.00',
        'line_total': '60.00',
        'medicine': {
          ...item('one').medicine.toJson(),
          'pack_size': '100 TABLET in 1 BOTTLE',
          'image_url': '/media/source-document.png',
          'retail': {
            'name': {'en': 'Reviewed product'},
            'strength': {'en': '5 mg'},
            'pack': {'en': '100 tablets'},
            'image_url': null,
          },
        },
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                CartLineCard(item: row),
                CheckoutItem(item: row),
              ],
            ),
          ),
        ),
      );
      expect(find.text('5 mg · 100 tablets'), findsNWidgets(2));
      expect(find.textContaining('BOTTLE'), findsNothing);
      expect(find.byType(PackFormIllustration), findsNWidgets(2));
      for (final tile in tester.widgetList<MedicineImage>(
        find.byType(MedicineImage),
      )) {
        expect(tile.medicine.id, row.medicine.id);
        expect(tile.medicine.retailImage, isEmpty);
      }
    },
  );

  test(
    'quantity errors distinguish stock from an approved prescription limit',
    () {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      const fallback = 'Could not update cart';
      expect(
        cartFailure(
          const ApiException(
            'Please correct the highlighted fields.',
            fields: {
              'quantity': ['Only 2 units are available.'],
            },
            statusCode: 400,
          ),
          fallback,
        ),
        'Only 2 units are available. Reduce the quantity.',
      );
      expect(
        cartFailure(
          const ApiException(
            'Only 3 units are authorized by this prescription.',
            statusCode: 400,
          ),
          fallback,
        ),
        'This prescription allows up to 3 units. Reduce the quantity.',
      );
    },
  );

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
          expect(
            find.byKey(const ValueKey('cart-favorite-line-a')),
            findsOneWidget,
          );
          expect(
            find.text(
              language == 'en'
                  ? '60.50\u00a0AFN each'
                  : 'هر عدد ۶۰٫۵۰\u00a0افغانی',
            ),
            findsOneWidget,
          );
          expect(find.textContaining('999'), findsNothing);
          final back = tester.getCenter(find.byKey(const Key('cart-back')));
          final clear = tester.getCenter(
            find.byKey(const ValueKey('cart-clear-all')),
          );
          expect(
            back.dx,
            language == 'en' ? lessThan(clear.dx) : greaterThan(clear.dx),
          );
          expect(find.byKey(const Key('nav-cart')), findsNothing);
          expect(find.byKey(const Key('nav-orders')), findsOneWidget);
          expect(
            find.text(language == 'en' ? 'Your cart (3)' : 'سبد خرید شما (۳)'),
            findsOneWidget,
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
          expect(
            find.text(language == 'en' ? 'At checkout' : 'در مرحلهٔ پرداخت'),
            findsOneWidget,
          );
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
      expect(find.text('181.50\u00a0AFN'), findsNWidgets(2));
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
          int badgeCount() {
            final badge = tester.widget<Badge>(
              find.descendant(
                of: find.byKey(const Key('header-cart')),
                matching: find.byType(Badge),
              ),
            );
            final str = (badge.label! as Text).data!;
            return int.parse(
              str.replaceAllMapped(
                RegExp('[۰-۹]'),
                (m) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!).toString(),
              ),
            );
          }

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
