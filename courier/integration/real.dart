// Host-only contract test launched by backend_contract.py. No device permissions,
// network exceptions or credentials here are part of the release app.
import 'dart:io';
import 'package:courier/controller.dart';
import 'package:courier/models.dart';
import 'package:courier/network.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

String setting(String key) => Platform.environment[key]!;
Json login(String role) => {
  'email': setting('${role}_EMAIL'),
  'password': setting('${role}_PASSWORD'),
  if (role != 'BUYER') 'mfa_code': setting('${role}_MFA_CODE'),
};

class Host extends RouteBridge {
  String? access, refresh, active;
  final pending = <String, String>{};
  @override
  Future<String?> readRetry(String scope) async => pending[scope];
  @override
  Future<void> saveRetry(String scope, String? value) async {
    if (value == null) {
      pending.remove(scope);
    } else {
      pending[scope] = value;
    }
  }

  @override
  Future<void> begin(String root, String access, String refresh) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<String> token() async => access ?? (throw Fault.expired);
  @override
  Future<void> logout() async {
    access = refresh = active = null;
  }

  @override
  Future<void> permission({bool location = true}) async {}
  @override
  Future<void> notify(String msg) async {}
  @override
  Future<void> stop() async {
    active = null;
  }

  @override
  Future<void> share(Job job, String msg) async {
    active = job.id;
  }

  @override
  Future<Json> status() async => {'id': active, 'state': 'waiting', 'last': 0};
}

void main() {
  test(
    'PostgreSQL · password + MFA, dispatch, scoped location, replay, remittance and account revocation',
    () async {
      final origin = Uri.parse(setting('LOOPBACK'));
      if (!{'localhost', '127.0.0.1'}.contains(origin.host) ||
          origin.scheme != 'http' ||
          !origin.hasPort) {
        throw StateError('Loopback test only');
      }
      final d = Host(), http = Dio();
      final api = CourierApi(
        d,
        transport: http,
        root: 'https://courier.invalid/api/v1',
      );
      final base = '${origin.origin}/api/v1/';
      http.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, next) {
            if (request.uri.host != 'courier.invalid') {
              throw StateError('Invalid test host');
            }
            request.baseUrl = base;
            next.next(request);
          },
        ),
      );
      final c = Dispatch(api);
      addTearDown(c.dispose);
      await c.checkConnection();
      expect(c.fault, isNull);
      final rider = login('RIDER');
      await c.login(rider['email'], rider['password'], '');
      expect(c.fault, Fault.login);
      await c.login(rider['email'], rider['password'], rider['mfa_code']);
      expect(c.fault, isNull);
      expect(c.board!.jobs.single.destination?.phone, isNotEmpty);
      await c.loadUpdates();
      expect(c.updates!.single.action, 'ASSIGN');
      final previous = d.refresh;
      final rotation = await api.request(
        'auth/refresh/',
        body: {'refresh': previous},
        login: true,
      );
      d.access = rotation['access'];
      d.refresh = rotation['refresh'];
      expect(d.refresh != previous, isTrue);
      Job job() => c.board!.jobs.single;
      final current = job().id;
      final path = '${CourierApi.endpoint}$current/';
      final order = setting('ORDER_ID');
      final buyer = Dio(BaseOptions(baseUrl: base, followRedirects: false));
      final admin = Dio(BaseOptions(baseUrl: base, followRedirects: false));
      addTearDown(() {
        for (final client in [buyer, admin, http]) {
          client.close();
        }
      });
      for (final pair in [(buyer, 'BUYER'), (admin, 'ADMIN')]) {
        final bearer = await pair.$1.post('auth/login/', data: login(pair.$2));
        pair.$1.options.headers['Authorization'] =
            'Bearer ${bearer.data['access']}';
      }
      Future<Json> location() async =>
          (await buyer.get('tracking/$order/')).data as Json;
      Json fix() => {
        'latitude': '34.510000',
        'longitude': '69.150000',
        'accuracy': '11.2',
        'recorded_at': DateTime.now().toUtc().toIso8601String(),
      };
      for (final m in [Move.accept, Move.pickup, Move.start]) {
        expect(job().next, m);
        await c.submit(Attempt(job(), m));
        expect(d.pending, isEmpty);
        expect(c.fault, isNull);
      }
      expect(d.active, current);
      expect((await location())['stale'], isTrue);
      final sample = fix();
      await api.request('${path}location/', body: sample);
      await api.request('${path}location/', body: sample);
      expect((await location())['stale'], isFalse);
      expect((await location()).containsKey('destination'), isFalse);
      await api.request('${path}location/', body: fix());
      await expectLater(
        api.request('${path}location/', body: sample),
        throwsA(Fault.rejected),
      );
      final attempt = Attempt(job(), Move.deliver, amount: job().expected);
      await c.submit(attempt);
      expect(c.fault, isNull);
      expect(d.active, isNull);
      expect((await location())['active'], isFalse);
      expect((await location())['latitude'], isNull);
      expect(job().destination, isNull);
      expect(job().cleared, isTrue);
      await api.event(c.board!.courier, attempt);
      expect(c.board!.finance.held, job().expected);
      await c.submit(Attempt(job(), Move.handCash, amount: job().collected));
      expect(job().handover, 'PENDING');
      final body = {
        'reference': 'admin-confirmed',
        'amount': decimal(job().expected),
      };
      await expectLater(
        api.request('${path}settle/', body: body),
        throwsA(Fault.expired),
      );
      await admin.post('${path}settle/', data: body);
      await c.refresh();
      expect(c.board!.jobs, isEmpty);
      expect(c.board!.finance.held, 0);
      await c.daily(0);
      expect(c.transactions.map((entry) => entry.action), [
        'SETTLE',
        'HANDOVER_CASH',
        'DELIVER',
      ]);
      await c.showHistory();
      expect(c.archive.single.handover, 'CONFIRMED');
      await expectLater(
        api.request('${path}location/', body: fix()),
        throwsA(Fault.expired),
      );
      final directory = setting('BARRIER');
      File('$directory/revoke').createSync();
      for (
        int attempt = 0;
        attempt < 100 && !File('$directory/revoked').existsSync();
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await c.refresh();
      expect(c.board, isNull);
      expect(c.archive, isEmpty);
      expect(c.fault, Fault.expired);
      expect(d.access, isNull);
    },
  );
}
