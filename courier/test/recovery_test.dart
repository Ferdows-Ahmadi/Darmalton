import 'dart:async';

import 'package:courier/controller.dart';
import 'package:courier/models.dart';
import 'package:courier/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixture.dart';

void main() {
  test(
    'A late history read cannot reopen history after changing tabs',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.login();
      final gate = Completer<void>();
      f.historyGate = gate.future;
      final opening = f.c.showHistory();
      f.c.tab(3);
      gate.complete();
      await opening;
      expect(f.c.section, 3);
      expect(f.c.history, isFalse);
      expect(f.c.archive, isEmpty);
    },
  );

  test(
    'Ledger retry loads the requested day without reusing older rows',
    () async {
      final f = Fixture(jobs: [sample(state: 'DELIVERED')]);
      addTearDown(f.c.dispose);
      await f.login();
      f.c.section = 2;
      await f.c.refresh();
      final today = f.c.ledgerDate;
      expect(f.c.transactions, hasLength(1));
      expect(f.c.ledgerReady, isTrue);
      f.ledgerOffline = true;
      await f.c.daily(-1);
      final requested = f.c.ledgerDate;
      expect(requested, isNot(today));
      expect(f.c.ledgerReady, isFalse);
      expect(f.c.transactions, isEmpty);
      expect(f.c.fault, Fault.offline);
      f.ledgerOffline = false;
      await f.c.retry();
      final last = f.requests.lastWhere(
        (r) => r.uri.path.endsWith('/transactions/'),
      );
      expect(last.uri.queryParameters['date'], requested);
      expect(f.c.ledgerReady, isTrue);
      expect(f.c.fault, isNull);
      await f.c.logout();
      expect(f.c.ledgerReady, isFalse);
      expect(f.c.transactions, isEmpty);
    },
  );

  test(
    'Language survives controller recreation without restoring a session',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.login();
      f.c.language(Language.ps);
      await f.c.logout();
      final restarted = Dispatch(f.c.api);
      addTearDown(restarted.dispose);
      await restarted.restoreLanguage();
      expect(restarted.lang, Language.ps);
      expect(restarted.board, isNull);
      expect(f.device.authenticated, isFalse);
      f.device.language = 'bad-data';
      await restarted.restoreLanguage();
      expect(restarted.lang, Language.fa);
    },
  );
  test(
    'Cancellation stops tracking before an unavailable history request',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', started: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      await f.c.share(f.job);
      await f.c.showHistory();
      f.historyOffline = true;
      f.jobs.first['state'] = 'CANCELLED';
      await f.c.refresh();
      expect(f.device.tracking, isNull);
      expect(f.c.archive, isEmpty);
      expect(f.c.fault, Fault.offline);
    },
  );

  test(
    'An interrupted permission prompt cannot start a trip in a new session',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', accepted: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      final permission = Completer<void>();
      f.device.permissionGate = permission.future;
      final old = f.c.submit(Attempt(f.job, Move.start));
      await f.c.logout();
      await f.login();
      permission.complete();
      await old;
      expect(f.events, isEmpty);
      expect(f.device.tracking, isNull);
      expect(f.job.started, isFalse);
      expect(f.c.pending, isNull);
    },
  );

  test(
    'A timeout after acceptance keeps its original reference across resume',
    () async {
      final f = Fixture()
        ..lostStatus = 408
        ..loseReply = true;
      addTearDown(f.c.dispose);
      await f.login();
      final attempt = Attempt(f.job, Move.accept);
      await f.c.submit(attempt);
      expect(f.c.pending, same(attempt));
      f.c.lifecycle(false);
      f.c.lifecycle(true);
      await f.c.submit(Attempt(f.job, Move.accept));
      expect(f.events, hasLength(1));
      expect(f.c.fault, Fault.retry);
      await f.c.retry();
      expect(f.events, [attempt.body, attempt.body]);
      expect(f.references, hasLength(1));
      expect(f.job.next, Move.pickup);
    },
  );

  test(
    'A successful response for another assignment cannot acknowledge a mutation',
    () async {
      final f = Fixture(jobs: [sample(), sample(index: 2)]);
      addTearDown(f.c.dispose);
      await f.login();
      f.wrongReplyId = f.c.board!.jobs.last.id;
      final attempt = Attempt(f.job, Move.accept);
      await f.c.submit(attempt);
      expect(f.c.pending, same(attempt));
      expect(f.c.fault, Fault.retry);
      expect(f.job.accepted, isFalse);
      f.wrongReplyId = null;
      await f.c.retry();
      expect(f.job.accepted, isTrue);
      expect(f.c.board!.jobs.last.accepted, isFalse);
      expect(f.references, hasLength(1));
    },
  );

  test(
    'Lost partial collection response preserves the discrepancy and blocks handover',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', started: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      await f.c.share(f.job);
      final attempt = Attempt(
        f.job,
        Move.deliver,
        amount: 80000,
        reason: 'Short',
      );
      f.loseReply = true;
      await f.c.submit(attempt);
      expect(f.device.tracking, isNull);
      await f.c.retry();
      expect(f.events, [attempt.body, attempt.body]);
      expect(f.references, hasLength(1));
      expect(f.job.outstanding, 5000);
      expect(f.job.canSubmit, isFalse);
      expect(f.job.cleared, isFalse);
      expect(
        () => Attempt(f.job, Move.handCash, amount: 80000),
        throwsA(Fault.conflict),
      );
    },
  );

  test(
    'Repeated handover taps and a lost response create one pending reference',
    () async {
      final f = Fixture(jobs: [sample(state: 'DELIVERED', paid: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      f.loseReply = true;
      final first = Attempt(f.job, Move.handCash, amount: f.job.collected);
      final second = Attempt(f.job, Move.handCash, amount: f.job.collected);
      await Future.wait([f.c.submit(first), f.c.submit(second)]);
      expect(f.c.pending, same(first));
      await f.c.retry();
      expect(f.events, [first.body, first.body]);
      expect(f.references, hasLength(1));
      expect(f.job.handover, 'PENDING');
      expect(f.job.canSubmit, isFalse);
      expect(f.c.board!.finance.held, 85000);
    },
  );

  test(
    'An interrupted failed delivery stops tracking and removes customer details on retry',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', started: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      await f.c.share(f.job);
      f.loseReply = true;
      await f.c.submit(Attempt(f.job, Move.fail, reason: 'Not reachable'));
      expect(f.device.tracking, isNull);
      await f.c.retry();
      expect(f.job.returning, isTrue);
      expect(f.job.destination, isNull);
      expect(f.events.last, f.events.first);
      expect(f.events.last.containsKey('amount'), isFalse);
    },
  );
}
