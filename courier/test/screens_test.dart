import 'dart:io';
import 'dart:ui' as ui;
import 'package:courier/controller.dart';
import 'package:courier/main.dart';
import 'package:courier/models.dart';
import 'package:courier/strings.dart';
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixture.dart';

Future<void> loadFonts() async {
  final font = FontLoader('Vazirmatn');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    font.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
  }
  await font.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

Future<void> shot(WidgetTester t, GlobalKey key, String name) async {
  final dir = Platform.environment['COURIER_CAPTURE_DIR'];
  if (dir == null) return;
  final view = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await view.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> render(WidgetTester t, Fixture f, GlobalKey key, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [dispatchProvider.overrideWith((ref) => f.c)],
        child: const Courier(),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String text) async {
  if (find.text(text).evaluate().isEmpty) {
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.scrollUntilVisible(
      find.text(text),
      170,
      scrollable: list,
      maxScrolls: 8,
    );
  }
  final control = find.text(text).last;
  await t.ensureVisible(control);
  await t.pumpAndSettle();
  await t.tap(control);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  for (final lang in Language.values) {
    testWidgets(
      '${lang.name} distinguishes unavailable financial history from an empty day',
      (t) async {
        final f = Fixture(
          jobs: [sample(state: 'DELIVERED', handover: 'CONFIRMED')],
        )..ledgerOffline = true;
        final key = GlobalKey();
        f.c.language(lang);
        await render(t, f, key, const Size(360, 760));
        final login = f.login();
        await t.pumpAndSettle();
        await login;
        await t.pumpAndSettle();
        await tap(t, lang.finances);
        final unavailable = find.byIcon(Icons.sync_problem_outlined);
        await t.drag(find.byType(ListView), const Offset(0, -500));
        await t.pumpAndSettle();
        expect(unavailable, findsOneWidget);
        expect(
          find.text(
            lang.t(
              'No transactions for this day',
              'برای این روز تراکنشی نیست',
              'په دې ورځ راکړه ورکړه نشته',
            ),
          ),
          findsNothing,
        );
        await shot(t, key, '${lang.name}-cash-unavailable');
        f.ledgerOffline = false;
        f.ledgerAction = 'FUTURE_ACTION';
        await tap(t, lang.retry);
        await t.drag(find.byType(ListView), const Offset(0, -500));
        await t.pumpAndSettle();
        expect(unavailable, findsNothing);
        expect(find.text(lang.status('DELIVERED')), findsNothing);
        expect(
          find.text(
            lang.t(
              'Unrecognized transaction',
              'تراکنش ناشناخته',
              'ناپېژندل شوې راکړه ورکړه',
            ),
          ),
          findsOneWidget,
        );
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final lang in Language.values) {
    for (final width in [390, 320]) {
      testWidgets(
        '${lang.name} at $width renders all sections, detail and confirmation',
        (t) async {
          final f = Fixture(
            jobs: [
              sample(state: 'IN_TRANSIT', started: true),
              sample(index: 2),
              sample(index: 3, state: 'DELIVERED', paid: true),
            ],
          );
          final key = GlobalKey(), c = f.c..language(lang);
          Future<void> capture(String label) async {
            expect(t.takeException(), isNull);
            if (width == 390) await shot(t, key, '${lang.name}-$label');
          }

          await render(
            t,
            f,
            key,
            Size(width.toDouble(), width == 390 ? 844 : 640),
          );
          expect(
            Directionality.of(t.element(find.text(lang.signIn))),
            lang.direction,
          );
          await capture('01-login');
          if (lang == Language.ps) {
            final controls = CupertinoLocalizations.of(
              t.element(find.text(lang.signIn)),
            );
            expect(controls.pasteButtonLabel, 'نښلول');
            expect(controls.cancelButtonLabel, 'لغوه کول');
          }
          await t.enterText(
            find.byType(TextField).first,
            'courier@example.invalid',
          );
          await t.enterText(find.byType(TextField).at(1), 'fixture');
          await tap(t, lang.signIn);
          expect(c.board, isNotNull);
          final share = c.share(f.job);
          await t.pumpAndSettle();
          await share;
          await t.pumpAndSettle();
          await capture('02-deliveries');
          final bar = find.byType(NavigationBar);
          expect(Directionality.of(t.element(bar)), TextDirection.rtl);
          if (width == 390) {
            t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
            addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
            await t.pumpAndSettle();
            expect(Theme.of(t.element(bar)).brightness, Brightness.dark);
            await capture('02-deliveries-dark');
            t.platformDispatcher.clearPlatformBrightnessTestValue();
            await t.pumpAndSettle();
          }
          await tap(t, 'QA-1201');
          await capture('03-detail');
          await tap(t, lang.move(Move.deliver));
          await capture('04-collection');
          expect(
            t.widget<TextField>(find.byType(TextField).first).controller!.text,
            '850.00',
          );
          await t.tap(find.byType(Checkbox));
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField).first, '۸۰۰');
          await t.pumpAndSettle();
          await tap(t, lang.t('Confirm', 'تأیید', 'تایید'));
          expect(f.events, isEmpty);
          expect(find.text(lang.error(Fault.missing)), findsOneWidget);
          await t.enterText(find.byType(TextField).last, 'Partial collection');
          await t.pumpAndSettle();
          await capture('05-shortage');
          await tap(t, lang.t('Cancel', 'انصراف', 'لغوه کول'));
          await tap(t, lang.map);
          await capture('06-map');
          expect(find.text('+93000000000'), findsOneWidget);
          await tap(t, lang.finances);
          await capture('07-finances');
          await tap(t, lang.move(Move.handCash));
          await capture('08-remit');
          await tap(t, lang.t('Confirm', 'تأیید', 'تایید'));
          expect(f.events.single['action'], 'HANDOVER_CASH');
          await tap(t, lang.history);
          await capture('09-history');
          await tap(t, lang.profile);
          await capture('10-profile');
          await tap(t, lang.t('Sign out', 'خروج', 'وتل'));
          expect(c.board, isNull);
          await t.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
  testWidgets(
    'Visible workflow through cash confirmation with lost network response and safe retry',
    (t) async {
      final f = Fixture();
      f.c.language(Language.en);
      await render(t, f, GlobalKey(), const Size(390, 844));
      final login = f.login();
      await t.pumpAndSettle();
      await login;
      await t.pumpAndSettle();
      await tap(t, 'QA-1201');
      await tap(t, 'Accept assignment');
      await tap(t, 'Confirm pickup');
      await tap(t, 'Confirm');
      await tap(t, 'Start delivery');
      await tap(t, 'Confirm');
      expect(f.device.tracking, orderId);
      await tap(t, 'Complete delivery');
      await t.tap(find.byType(Checkbox));
      await t.pumpAndSettle();
      f.loseReply = true;
      await tap(t, 'Confirm');
      expect(f.c.pending, isNotNull);
      await tap(t, 'Try again');
      expect(f.events.last, f.events[f.events.length - 2]);
      expect(f.c.board!.finance.held, 85000);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
