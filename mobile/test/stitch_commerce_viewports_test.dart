import 'dart:io';
import 'dart:ui' as ui;

import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_editor_screen.dart';
import 'package:darmalton_pharmacy/src/features/addresses/addresses_screen.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_screen.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_detail_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_provider.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_receipt_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_returns_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_refresh.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'support/order_confirmation_fixture.dart';
import 'v2_addresses_test.dart' as addresses;
import 'v2_checkout_test.dart' as checkout;

const imageDir = String.fromEnvironment(
  'COMMERCE_FRAME_OUTPUT',
  defaultValue: '../docs/qa/stitch-commerce/widget-renders',
);
const viewportHeight = int.fromEnvironment(
  'COMMERCE_FRAME_HEIGHT',
  defaultValue: 844,
);
const record = bool.fromEnvironment('RECORD_COMMERCE_FRAMES');
const compare = bool.fromEnvironment('COMPARE_COMMERCE_FRAMES');
const boundaryKey = ValueKey('commerce-evidence-frame');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUpAll(() async {
    final loader = FontLoader('Vazirmatn');
    for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Vazirmatn-$name.ttf'));
    }
    await loader.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader(
      'StitchSymbols',
    )..addFont(rootBundle.load('assets/fonts/StitchSymbols.ttf'))).load();
  });
  final pending = confirmationFixture();
  final delivered = Order.fromJson({
    ...confirmationFixtureJson(),
    'id': 'return-order',
    'status': 'DELIVERED',
  });
  for (final lang in ['fa', 'en', 'ps']) {
    for (final width in [360, 390, 430]) {
      testWidgets('Nine commerce screens at $width logical pixels in $lang', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(
          Size(width.toDouble(), viewportHeight.toDouble()),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        DariStrings.configure(lang);
        final screens = <String, Widget>{
          'cart': const CartScreen(),
          'checkout': const CheckoutScreen(),
          'confirmation': OrderConfirmationScreen(order: pending),
          'receipt': OrderReceiptScreen(id: pending.id),
          'orders': const OrderHistoryScreen(),
          'tracking': OrderDetailScreen(id: pending.id),
          'returns': OrderReturnsScreen(id: delivered.id),
          'addresses': const AddressesScreen(),
          'address-editor': const AddressEditorScreen(),
        };
        for (final entry in screens.entries) {
          final router = GoRouter(
            routes: [GoRoute(path: '/', builder: (_, _) => entry.value)],
          );
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey(entry.key),
              overrides: [
                authProvider.overrideWith(addresses.DemoAuth.new),
                cartProvider.overrideWith(
                  () => checkout.ReviewCart(checkout.cart()),
                ),
                localCacheProvider.overrideWithValue(addresses.MemoryCache()),
                appSettingsProvider.overrideWith(
                  () => addresses.Settings(lang),
                ),
                apiClientProvider.overrideWithValue(checkout.CheckoutApi()),
                notificationsProvider.overrideWith((_) async => []),
                addressesProvider.overrideWith(
                  (_) => Stream.value([
                    addresses.address('a', isDefault: true),
                    addresses.address('b', label: 'Work'),
                  ]),
                ),
                orderHistoryProvider.overrideWith(
                  (_) async => [pending, delivered],
                ),
                trackingOrderProvider.overrideWith(
                  (_, id) async => id == delivered.id ? delivered : pending,
                ),
                orderReturnsProvider.overrideWith((_, _) async => []),
              ],
              child: MaterialApp.router(
                debugShowCheckedModeBanner: false,
                routerConfig: router,
                theme: buildV2Theme(
                  brightness: lang == 'ps' ? Brightness.dark : Brightness.light,
                ),
                locale: Locale(lang),
                localizationsDelegates: const [
                  PashtoControlsDelegate(),
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: const [
                  Locale('fa'),
                  Locale('en'),
                  Locale('ps'),
                ],
                builder: (ctx, child) =>
                    RepaintBoundary(key: boundaryKey, child: child!),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'layout: ${entry.key} $lang $width',
          );
          expect(
            tester.getSize(find.byKey(boundaryKey)),
            Size(width.toDouble(), viewportHeight.toDouble()),
          );
          expect(
            find.byType(CircularProgressIndicator),
            findsNothing,
            reason: 'screen settled: ${entry.key}',
          );
          if (record || (compare && lang == 'fa')) {
            final filename = '${entry.key}-$lang-$width.png';
            if (record) {
              await tester.runAsync(() async {
                final rect = tester.renderObject<RenderRepaintBoundary>(
                  find.byKey(boundaryKey),
                );
                final frame = await rect.toImage();
                try {
                  final bytes = await frame.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  await Directory(imageDir).create(recursive: true);
                  await File(
                    '$imageDir/$filename',
                  ).writeAsBytes(bytes!.buffer.asUint8List());
                } finally {
                  frame.dispose();
                }
              });
            }
            if (compare && lang == 'fa') {
              await expectLater(
                find.byKey(boundaryKey),
                matchesGoldenFile(
                  '../../docs/qa/stitch-commerce/widget-renders/$filename',
                ),
              );
            }
          }
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
          router.dispose();
        }
      });
    }
  }
}
