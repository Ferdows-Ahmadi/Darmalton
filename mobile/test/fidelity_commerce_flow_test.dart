import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/features/settings/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_copy.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_copy.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_copy.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'v2_cart_test.dart' as cart;
import 'v2_account_test.dart' as account;
import 'support/order_tracking_fixture.dart';
import 'v2_order_tracking_test.dart' as tracking;

void main() {
  test('one line is singular on checkout and receipt', () {
    expect(const ConfirmationCopy('en').subtotal('1'), 'Subtotal (1 item)');
    expect(const CheckoutCopy('en').subtotal('1'), 'Subtotal (1 item)');
    expect(const ConfirmationCopy('en').subtotal('3'), 'Subtotal (3 items)');
  });
  testWidgets('deep-linked device preferences never repeat the account menu', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSettingsProvider.overrideWith(() => cart.Settings('en')),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in [
      'App language',
      'Appearance',
      'Reduce motion',
      'Cache thumbnails',
      'Remember searches',
      'Clear cached catalog content',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in [
      'Addresses',
      'My orders',
      'About Darmalton',
      'Personal information',
    ]) {
      expect(find.text(label), findsNothing);
    }
  });
  for (final lang in ['en', 'fa']) {
    testWidgets(
      '$lang receipts distinguish placement from pharmacy confirmation',
      (tester) async {
        final copy = TrackingCopy(lang);
        for (final st in ['PENDING', 'CONFIRMED', 'CANCELLED']) {
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('fa'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Scaffold(body: ConfirmationSuccess(status: st)),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(copy.label(st)), findsOneWidget);
          expect(find.text(copy.description(st)), findsOneWidget);
          if (st == 'PENDING') {
            expect(find.text(copy.label('CONFIRMED')), findsNothing);
          }
        }
      },
    );
    testWidgets(
      '$lang checkout presents recorded recipient and preserves phone direction',
      (t) async {
        DariStrings.configure(lang);
        addTearDown(() => DariStrings.configure('fa'));
        await t.pumpWidget(
          MaterialApp(
            locale: Locale(lang),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Scaffold(
              body: ConfirmationAddress(
                snapshot: {
                  'recipient_name': 'Ahmad',
                  'recipient_phone': '+93700000000',
                  'city': 'Kabul',
                },
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Ahmad'), findsOneWidget);
        expect(
          t.widget<Text>(find.text('+93700000000')).textDirection,
          TextDirection.ltr,
        );
      },
    );
    testWidgets('$lang unquoted cart never implies delivery is included', (
      t,
    ) async {
      DariStrings.configure(lang);
      addTearDown(() => DariStrings.configure('fa'));
      await t.pumpWidget(
        cart.harness(cart.CartSpy([cart.item('a')]), language: lang),
      );
      await t.pumpAndSettle();
      final subtotal = find.text(
        lang == 'en' ? 'Total before delivery' : 'مجموع پیش از تحویل',
      );
      await t.ensureVisible(subtotal);
      expect(subtotal, findsOneWidget);
      expect(
        find.text(lang == 'en' ? 'At checkout' : 'در مرحلهٔ پرداخت'),
        findsOneWidget,
      );
      expect(
        find.text(lang == 'en' ? 'Total payable' : 'مبلغ قابل پرداخت'),
        findsNothing,
      );
    });
    testWidgets(
      '$lang tracking shows one stage illustration and omits invented courier metadata',
      (t) async {
        final r = tracking.routes();
        await t.pumpWidget(
          tracking.harness(r, language: lang, order: trackingFixture()),
        );
        await t.pumpAndSettle();
        expect(find.byType(DeliveryStageArt), findsOneWidget);
        expect(find.textContaining('ETA'), findsNothing);
        expect(find.textContaining('Contact courier'), findsNothing);
        await t.pumpWidget(const SizedBox());
        r.dispose();
      },
    );
    testWidgets(
      '$lang Account exposes legal, security, language and distinct device preferences',
      (t) async {
        final a = account.Setup(language: lang);
        await account.pump(t, a);
        for (final key in [
          'account-language',
          'account-security',
          'account-settings',
          'account-privacy',
          'account-terms',
          'account-support',
        ]) {
          final f = find.byKey(Key(key));
          await t.scrollUntilVisible(
            f,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          expect(f, findsOneWidget);
        }
      },
    );
  }
}
