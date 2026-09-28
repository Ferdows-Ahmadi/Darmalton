import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final direction in TextDirection.values) {
    testWidgets(
      'V2 320 header follows $direction and keeps enlarged real wordmark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        DariStrings.configure(direction == TextDirection.rtl ? 'fa' : 'en');
        addTearDown(() => DariStrings.configure('fa'));
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildV2Theme(),
              home: Directionality(
                textDirection: direction,
                child: Scaffold(appBar: const V2CustomerTopBar()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final logo = tester.getRect(find.byKey(const Key('home-wordmark')));
        final menu = tester.getRect(
          find.byKey(const Key('account-menu-button')),
        );
        final notifications = tester.getRect(
          find.byKey(const Key('notification-button')),
        );
        expect(logo.width, 112);
        expect(menu.height, greaterThanOrEqualTo(48));
        expect(menu.right, lessThan(logo.left));
        expect(logo.right, lessThan(notifications.left));
        expect(logo.center.dx, 160);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
