import 'package:courier/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixture.dart';

void main() {
  test(
    'Authentication requires COURIER and exactly one courier membership',
    () async {
      for (final pair in [
        ('ADMIN', 1),
        ('CUSTOMER', 1),
        ('COURIER', 0),
        ('COURIER', 2),
      ]) {
        final f = Fixture()
          ..role = pair.$1
          ..offices = pair.$2;
        await f.login();
        expect(f.c.fault, Fault.denied);
        expect(f.c.board, isNull);
        expect(f.device.authenticated, isFalse);
        f.c.dispose();
      }
    },
  );
  test(
    'Dio integration from login through start, lost collection response, safe replay and independent settlement',
    () async {
      final f = Fixture(), c = f.c;
      addTearDown(c.dispose);
      await f.login();
      expect(c.fault, isNull);
      for (final m in [Move.accept, Move.pickup, Move.start]) {
        expect(f.job.next, m);
        await c.submit(Attempt(f.job, m));
      }
      expect(f.device.starts, 1);
      expect(c.trackingState(f.job), 'live');
      f.loseReply = true;
      await c.submit(Attempt(f.job, Move.deliver, amount: 85000));
      expect(c.pending, isNotNull);
      expect(f.device.tracking, isNull);
      expect(c.fault, Fault.retry);
      expect(c.board!.finance.held, 0);
      expect(f.job.state, 'IN_TRANSIT');
      await c.retry();
      expect(c.pending, isNull);
      expect(f.events[3], f.events[4]);
      expect(f.job.state, 'DELIVERED');
      expect(f.job.destination, isNull);
      expect(c.board!.finance.held, 85000);
      await c.submit(Attempt(f.job, Move.handCash, amount: 85000));
      expect(f.job.handover, 'PENDING');
      expect(c.board!.finance.held, 85000);
      expect(f.requests.any((r) => r.uri.path.endsWith('/settle/')), isFalse);
      f.jobs.first
        ..['remitted'] = '850.00'
        ..['handover_status'] = 'CONFIRMED';
      await c.refresh();
      expect(c.board!.finance.held, 0);
      expect(c.board!.jobs, isEmpty);
      expect(f.device.alerts, 1);
      await c.showHistory();
      expect(c.archive.single.handover, 'CONFIRMED');
      await c.daily(-1);
      expect(c.transactions.single.number, 'QA-1201');
      await c.logout();
      expect(f.device.authenticated, isFalse);
      expect(c.archive, isEmpty);
      expect(c.transactions, isEmpty);
    },
  );
  test(
    'Electronic paid workflow reports zero collected and never holds cash',
    () async {
      final f = Fixture(
        jobs: [
          sample(state: 'IN_TRANSIT', started: true, online: true, paid: true),
        ],
      );
      addTearDown(f.c.dispose);
      await f.login();
      await f.c.submit(Attempt(f.job, Move.deliver, amount: 0));
      expect(f.events.single['amount'], '0.00');
      expect(f.c.board!.finance.held, 0);
      expect(f.c.board!.jobs, isEmpty);
    },
  );
  test(
    'Permissions and disabled location block START. Offline recovery checks authorization. Cancellation and revocation stop tracking.',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', accepted: true)]);
      final c = f.c;
      addTearDown(c.dispose);
      await f.login();
      for (final issue in [
        Fault.permissions,
        Fault.notification,
        Fault.disabled,
      ]) {
        f.device.permissionError = issue;
        await c.submit(Attempt(f.job, Move.start));
        expect(c.fault, issue);
        expect(f.events, isEmpty);
      }
      f.device.permissionError = null;
      await c.submit(Attempt(f.job, Move.start));
      expect(f.device.tracking, orderId);
      c.gps['last'] = DateTime.now().millisecondsSinceEpoch - 46000;
      expect(c.trackingState(f.job), 'stale');
      f.offline = true;
      await c.refresh();
      expect(c.fault, Fault.offline);
      f.offline = false;
      f.jobs.first['state'] = 'CANCELLED';
      await c.refresh();
      expect(c.board!.jobs, isEmpty);
      expect(f.device.tracking, isNull);
      f.revoked = true;
      await c.refresh();
      expect(c.board, isNull);
      expect(c.fault, Fault.expired);
      expect(f.device.authenticated, isFalse);
    },
  );
  test(
    'Refusal ends location and starts return custody, no amount sent',
    () async {
      final f = Fixture(jobs: [sample(state: 'IN_TRANSIT', started: true)]);
      addTearDown(f.c.dispose);
      await f.login();
      await f.c.share(f.job);
      await f.c.submit(
        Attempt(f.job, Move.refuse, reason: 'Customer declined'),
      );
      expect(f.device.tracking, isNull);
      expect(f.job.returning, isTrue);
      expect(f.events.single.containsKey('amount'), isFalse);
    },
  );
}
