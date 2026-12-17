import 'dart:async';
import 'package:courier/controller.dart';
import 'package:courier/main.dart';
import 'package:courier/models.dart';
import 'package:courier/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixture.dart';

void main() {
  test(
    'process death revalidates identity, duty and server state before showing work',
    () async {
      final f = Fixture();
      await f.login();
      expect(f.device.saved, isTrue);
      f.c.dispose();
      f.device.authenticated = false;
      final fresh = Dispatch(f.c.api);
      addTearDown(fresh.dispose);
      f.requests.clear();
      await fresh.restoreSession();
      expect(f.requests.first.uri.path, '/api/v1/auth/me/');
      expect(f.requests.every((r) => r.method == 'GET'), isTrue);
      expect(fresh.board?.courier.id, courierId);
      expect(f.device.begins, 1);
      expect(f.device.starts, 0);
      expect(fresh.pending, isNull);
      await fresh.logout();
      expect(f.device.saved, isFalse);
      await fresh.restoreSession();
      expect(fresh.board, isNull);
      expect(fresh.restoring, isFalse);
    },
  );

  test(
    'network loss locks the board and a retry restores the same interrupted action',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', started: true)]);
      await f.login();
      f.offline = true;
      final attempt = Attempt(f.job, Move.deliver, amount: 85000);
      await f.c.submit(attempt);
      f.c.dispose();
      final fresh = Dispatch(f.c.api);
      addTearDown(fresh.dispose);
      await fresh.restoreSession();
      expect(fresh.board, isNull);
      expect(fresh.fault, Fault.offline);
      expect(f.device.saved, isTrue);
      expect(fresh.restoring, isTrue);
      f.offline = false;
      await fresh.restoreSession();
      expect(fresh.board, isNotNull);
      expect(fresh.pending?.body, attempt.body);
      expect(f.events, isEmpty);
      expect(f.device.starts, 0);
      await fresh.retry();
      expect(f.events, [attempt.body]);
    },
  );

  test(
    'revocation, loss of duty and role changes erase saved access',
    () async {
      for (final condition in ['revoked', 'role', 'duty']) {
        final f = Fixture();
        await f.login();
        f.c.dispose();
        if (condition == 'revoked') f.revoked = true;
        if (condition == 'role') f.role = 'CUSTOMER';
        if (condition == 'duty') f.offices = 0;
        final fresh = Dispatch(f.c.api);
        await fresh.restoreSession();
        expect(fresh.board, isNull);
        expect(fresh.restoring, isFalse);
        expect(f.device.saved, isFalse);
        fresh.dispose();
      }
    },
  );

  test('logout wins if secure storage was still opening', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    final waiting = Completer<void>();
    f.device.saved = true;
    f.device.resumeGate = waiting.future;
    final request = f.c.restoreSession();
    await f.c.logout();
    waiting.complete();
    await request;
    expect(f.c.board, isNull);
    expect(f.device.saved, isFalse);
    expect(f.requests, isEmpty);
  });

  testWidgets(
    'system Back goes directly to Deliveries then exits without signing out',
    (tester) async {
      final f = Fixture();
      f.c.lang = Language.en;
      final login = f.login();
      await tester.pumpAndSettle();
      await login;
      f.c.tab(3);
      f.c.open(f.job);
      var exits = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.pop') exits++;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [dispatchProvider.overrideWith((ref) => f.c)],
          child: const Courier(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(f.c.section, 0);
      expect(f.c.selected, isNull);
      expect(exits, 0);
      expect(find.text('Press Back again to close the app.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exits, 0);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exits, 1);
      expect(f.device.saved, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
