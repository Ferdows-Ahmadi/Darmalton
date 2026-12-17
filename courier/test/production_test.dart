import 'dart:convert';
import 'package:courier/controller.dart';
import 'package:courier/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixture.dart';

void main() {
  test('connection test never submits credentials or private data', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    f.offline = true;
    await f.c.checkConnection();
    expect(f.c.fault, Fault.offline);
    f.offline = false;
    await f.c.checkConnection();
    expect(f.c.fault, isNull);
    for (final request in f.requests) {
      expect(request.uri.path, '/api/v1/health/');
      expect(request.method, 'GET');
      expect(request.headers, isNot(contains('Authorization')));
      expect(request.data, isNull);
    }
  });
  test(
    'an unconfirmed cash request resumes only after fresh sign-in',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', started: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      f.offline = true;
      final cash = Attempt(
        f.job,
        Move.deliver,
        amount: 80000,
        reason: 'Short payment',
      );
      await f.c.submit(cash);
      expect(f.c.pending, same(cash));
      final json = jsonDecode(f.device.retries.values.single) as Json;
      expect(json.keys, isNot(contains('destination')));
      expect(json.keys, isNot(contains('phone')));
      expect(json.keys, isNot(contains('user')));
      await f.c.logout();
      f.offline = false;
      final next = Dispatch(f.c.api);
      addTearDown(next.dispose);
      expect(next.pending, isNull);
      await next.login('courier@example.invalid', 'test', '654321');
      expect(next.pending!.body, cash.body);
      expect(next.selected, cash.job.id);
      expect(f.events, isEmpty);
      expect(f.device.tracking, isNull);
      await next.retry();
      expect(f.events, [cash.body]);
      expect(f.device.retries, isEmpty);
      expect(next.board!.finance.held, 80000);
    },
  );
  test(
    'newer server state rules out replay after the first receipt is lost',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.login();
      f.loseReply = true;
      final accept = Attempt(f.job, Move.accept);
      await f.c.submit(accept);
      expect(f.device.retries, isNotEmpty);
      await f.c.logout();
      await f.login();
      expect(f.c.pending, isNull);
      expect(f.job.accepted, isTrue);
      expect(f.device.retries, isEmpty);
      await f.c.retry();
      expect(f.events, [accept.body]);
    },
  );
  test(
    'same job state but new server revision never authorizes a stale replay',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.login();
      final old = Attempt(f.job, Move.accept).recovery;
      f.jobs.first['updated_at'] = '2026-12-17T11:10:50Z';
      await f.c.refresh();
      expect(Attempt.recover(f.c.board!, old), isNull);
    },
  );
  test(
    'decline is reasoned, pre-acceptance and independent from customer refusal',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.login();
      expect(() => Attempt(f.job, Move.decline), throwsA(Fault.missing));
      expect(
        () => Attempt(
          Job.from(sample(accepted: true), actor),
          Move.decline,
          reason: 'late',
        ),
        throwsA(Fault.conflict),
      );
      await f.c.submit(Attempt(f.job, Move.decline, reason: 'Cannot travel'));
      expect(f.events.single['action'], 'DECLINE');
      expect(f.c.board!.jobs, isEmpty);
    },
  );
  test(
    'appearance persists independently of recent courier decisions',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.login();
      await f.c.chooseTheme(ThemeMode.dark);
      await f.c.loadUpdates();
      expect(f.c.updates!.single.action, 'ASSIGN');
      await f.c.logout();
      expect(f.c.updates, isNull);
      final restored = Dispatch(f.c.api);
      addTearDown(restored.dispose);
      await restored.restoreLanguage();
      expect(restored.theme, ThemeMode.dark);
      expect(restored.board, isNull);
    },
  );
}
