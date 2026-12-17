import 'package:courier/models.dart';
import 'package:courier/network.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Platform preferences store only the selected language code', () async {
    final bridge = RouteBridge();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? language;
    messenger.setMockMethodCallHandler(RouteBridge.channel, (m) async {
      if (m.method == 'readLanguage') return language;
      expect(m.method, 'saveLanguage');
      expect(m.arguments, {'language': 'en'});
      language = m.arguments['language'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(RouteBridge.channel, null),
    );
    expect(await bridge.savedLanguage(), isNull);
    await bridge.saveLanguage('en');
    expect(await bridge.savedLanguage(), 'en');
  });
  test('HTTPS only, no credentials or query in the endpoint', () {
    for (final bad in [
      'http://test.invalid/api/v1',
      'https://usr@test.invalid/api/v1',
      'https://test.invalid/api/v1?x=1',
      'https://test.invalid/',
    ]) {
      expect(() => CourierApi.validateRoot(bad), throwsArgumentError);
    }
  });
  test('AFN uses exact cents in Dari, Pashto and Latin numerals', () {
    expect(cents('۸۵۰٫۷۵'), 85075);
    expect(cents('٠٫٠٥'), 5);
    expect(decimal(85075), '850.75');
    for (final raw in ['1.001', 'NaN', '∞', '+1', '1e3', '1,000', '']) {
      expect(cents(raw), isNull);
    }
  });
  test(
    'Only authorized assignments expose addresses. Closed deliveries lose contact fields.',
    () {
      final row = sample();
      expect(
        () => Job.from({...row, 'branch_id': courierId}, actor),
        throwsA(Fault.denied),
      );
      expect(
        () => Job.from({...row, 'courier_id': branchId}, actor),
        throwsA(Fault.denied),
      );
      expect(Job.from(sample(state: 'DELIVERED'), actor).destination, isNull);
      expect(Job.from(sample(state: 'FAILED'), actor).destination, isNull);
      expect(
        Destination({
          'recipient_phone': 'tel:+12345678;2',
          'latitude': '91',
          'longitude': '8',
        }).dial,
        isNull,
      );
      expect(Destination({'latitude': '91', 'longitude': '8'}).geo, isNull);
      expect(
        Destination({'recipient_phone': '+۹۳۷۰۰۰۰۰۰۰۰'}).dial?.scheme,
        'tel',
      );
    },
  );
  test(
    'Cash shortages, refusal, failed delivery require reasons. Only administration settles.',
    () {
      final j = Job.from(sample(state: 'IN_TRANSIT', started: true), actor);
      for (final m in [Move.refuse, Move.fail]) {
        expect(() => Attempt(j, m, reason: '  '), throwsA(Fault.missing));
      }
      expect(
        () => Attempt(j, Move.deliver, amount: 82000),
        throwsA(Fault.missing),
      );
      expect(
        () => Attempt(j, Move.deliver, amount: -1, reason: 'x'),
        throwsA(Fault.missing),
      );
      expect(
        Attempt(j, Move.deliver, amount: 80000, reason: '  Short ').body,
        containsPair('reason', 'Short'),
      );
      expect(
        () => Attempt(j, Move.handCash, amount: 85000),
        throwsA(Fault.conflict),
      );
      final pending = Job.from(
        sample(state: 'DELIVERED', handover: 'PENDING', paid: true),
        actor,
      );
      expect(pending.canSubmit, isFalse);
    },
  );
  test(
    'Disallow cash for paid orders, wait for pending electronic verification',
    () {
      final j = Job.from(
        sample(state: 'IN_TRANSIT', started: true, online: true, paid: true),
        actor,
      );
      expect(Attempt(j, Move.deliver, amount: 0).body['amount'], '0.00');
      expect(
        () => Attempt(j, Move.deliver, amount: 85000, reason: 'x'),
        throwsA(Fault.conflict),
      );
      expect(
        Job.from({
          ...sample(online: true),
          'payment_status': 'PENDING',
        }, actor).next,
        isNull,
      );
    },
  );
  test(
    'Platform channel permits only started jobs, no tokens or coordinates in start payload',
    () async {
      final bridge = RouteBridge();
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(RouteBridge.channel, (m) async {
        calls.add(m);
        if (m.method == 'permission') return 'notification';
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(RouteBridge.channel, null),
      );
      expect(
        () => bridge.share(Job.from(sample(), actor), 'message'),
        throwsA(Fault.denied),
      );
      await expectLater(bridge.permission(), throwsA(Fault.notification));
      await bridge.share(
        Job.from(sample(state: 'IN_TRANSIT', started: true), actor),
        'message',
      );
      expect(calls.last.arguments, {
        'id': orderId,
        'message': 'message',
        'interval': 12,
      });
    },
  );
}
