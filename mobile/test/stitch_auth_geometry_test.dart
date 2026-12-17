import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_v2_test.dart' show UiHarness;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Vazirmatn');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
    }
    await font.load();
  });

  // CSS rectangles measured from the original 390 x 884 Dari Stitch exports.
  // Allow native text rounding, but no displacement by an extra line of text.
  for (final (route, left, top, width) in const [
    ('/welcome', 24.0, 642.0, 342.0),
    ('/login', 20.0, 497.0, 350.0),
    ('/register', 20.0, 474.75, 350.0),
    ('/account/email/forgot', 20.0, 552.0, 350.0),
    ('/account/email/verified', 24.0, 543.13, 342.0),
    ('/account/email/reset-done', 24.0, 543.13, 342.0),
    ('/account/email/new', 20.0, 547.0, 350.0),
    ('/account/email/sent?email=qa@example.test', 24.0, 534.88, 342.0),
    ('/account/email/pending?email=qa@example.test', 20.0, 563.13, 350.0),
  ]) {
    testWidgets('Stitch primary action geometry $route', (tester) async {
      final harness = UiHarness(language: 'fa', initialLocation: route);
      addTearDown(harness.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 884);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(harness.widget);
      await tester.pumpAndSettle();
      final button = tester.getRect(find.byKey(const Key('auth-submit')));
      expect(button.left, closeTo(left, 0.1));
      expect(button.top, closeTo(top, 2));
      expect(button.width, closeTo(width, 0.1));
      expect(button.height, closeTo(48, 0.1));
    });
  }

  for (final (width, height, dpr, textScale, platform) in const [
    (320.0, 568.0, 1.5, 1.6, Brightness.dark),
    (360.0, 740.0, 2.0, 1.3, Brightness.light),
    (412.0, 924.0, 2.625, 1.0, Brightness.dark),
    (430.0, 932.0, 3.0, 1.8, Brightness.light),
  ]) {
    for (final request in ['fa', 'en', 'ps']) {
      testWidgets(
        'Entry controls at $width x $height, $dpr DPR, $textScale scale, $request with $platform OS preference',
        (tester) async {
          final settings = AppSettings.fromJson({'language_code': request});
          final harness = UiHarness(
            language: settings.languageCode,
            initialLocation: '/onboarding',
          );
          addTearDown(harness.dispose);
          tester.view.devicePixelRatio = dpr;
          tester.view.physicalSize = Size(width * dpr, height * dpr);
          tester.view.padding = FakeViewPadding(
            top: 24 * dpr,
            bottom: 20 * dpr,
          );
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          tester.platformDispatcher.platformBrightnessTestValue = platform;
          tester.platformDispatcher.localeTestValue = Locale(request);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetPadding);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(tester.platformDispatcher.clearLocaleTestValue);
          await tester.pumpWidget(harness.widget);
          await tester.pumpAndSettle();
          for (final route in [
            '/onboarding',
            '/welcome',
            '/login',
            '/register',
            '/account/email/forgot',
            '/account/email/new',
            '/account/email/verified',
            '/account/email/sent?email=qa@example.test',
            '/account/email/pending?email=qa@example.test',
          ]) {
            harness.router.go(route);
            await tester.pumpAndSettle();
            final key = route == '/onboarding'
                ? 'onboarding-next'
                : 'auth-submit';
            final button = find.byKey(Key(key));
            expect(tester.takeException(), isNull, reason: route);
            expect(
              Directionality.of(tester.element(button)),
              request == 'en' ? TextDirection.ltr : TextDirection.rtl,
            );
            final context = tester.element(button);
            expect(Localizations.localeOf(context).languageCode, request);
            expect(Theme.of(context).brightness, platform);
            await tester.ensureVisible(button);
            await tester.pumpAndSettle();
            expect(button.hitTestable(), findsOneWidget, reason: route);
            expect(tester.takeException(), isNull, reason: route);
          }
        },
      );
    }
  }
}
