import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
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
          MaterialApp(
            theme: buildV2Theme(),
            home: Directionality(
              textDirection: direction,
              child: Scaffold(
                appBar: V2TopBar(
                  onMenu: () {},
                  onAddress: () {},
                  onNotifications: () {},
                  addressLabel: 'Choose address',
                  unread: 2,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final logo = tester.getRect(find.byKey(const Key('home-wordmark')));
        final menu = tester.getRect(
          find.byKey(const Key('account-menu-button')),
        );
        final address = tester.getRect(find.byKey(const Key('home-address')));
        final notifications = tester.getRect(
          find.byKey(const Key('notification-button')),
        );
        expect(logo.width, 112);
        expect(menu.height, greaterThanOrEqualTo(48));
        if (direction == TextDirection.ltr) {
          expect(logo.right, lessThan(address.left));
          expect(address.right, lessThanOrEqualTo(notifications.left));
        } else {
          expect(logo.left, greaterThan(address.right));
          expect(address.left, greaterThanOrEqualTo(notifications.right));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
