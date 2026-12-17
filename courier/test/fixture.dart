import 'dart:convert';
import 'dart:typed_data';

import 'package:courier/controller.dart';
import 'package:courier/models.dart';
import 'package:courier/network.dart';
import 'package:dio/dio.dart';

const courierId = '00000000-0000-4000-a000-000000000008';
const branchId = '00000000-0000-4000-a000-000000000002';
const orderId = '00000000-0000-4000-a000-000000000001';
const actor = Person(courierId, 'Courier A', branchId, 'Kabul QA', true);
const stamp = '2026-12-13T10:20:00Z';

Json sample({
  String state = 'ASSIGNED',
  bool accepted = false,
  bool started = false,
  bool paid = false,
  bool online = false,
  int index = 1,
  String handover = 'NONE',
}) => {
  'id': orderId.substring(0, 35) + index.toString(),
  'courier_id': courierId,
  'branch_id': branchId,
  'order_number': 'QA-120$index',
  'state': state,
  'accepted_at': accepted || started ? stamp : null,
  'started_at': started ? stamp : null,
  'updated_at': stamp,
  'payment_method': online ? 'BANK_TRANSFER' : 'CASH_ON_DELIVERY',
  'payment_status': paid ? 'PAID' : 'UNPAID',
  'handover_status': handover,
  'expected': online ? '0.00' : '850.00',
  'delivery_fee': '50.00',
  'collected': !online && state == 'DELIVERED' ? '850.00' : '0.00',
  'outstanding': !online && state != 'DELIVERED' ? '850.00' : '0.00',
  'remitted': handover == 'CONFIRMED' ? '850.00' : null,
  'destination': {
    'recipient_name': 'مشتری آزمایشی $index',
    'recipient_phone': '+93000000000',
    'province': 'کابل',
    'district': 'ناحیه سوم',
    'street_address': 'سرک نمونه $index',
    'landmark': 'نزدیک پارک نمونه',
    'latitude': '34.513000',
    'longitude': '69.180000',
  },
};

class Device extends RouteBridge {
  bool authenticated = false;
  int begins = 0, stops = 0, starts = 0, logoutCount = 0, alerts = 0;
  String? tracking;
  String? language;
  String? theme;
  final retries = <String, String>{};
  @override
  Future<String?> savedTheme() async => theme;
  @override
  Future<void> saveTheme(String mode) async {
    theme = mode;
  }

  @override
  Future<String?> readRetry(String scope) async => retries[scope];
  @override
  Future<void> saveRetry(String scope, String? value) async {
    if (value == null) {
      retries.remove(scope);
    } else {
      retries[scope] = value;
    }
  }

  @override
  Future<String?> savedLanguage() async => language;
  @override
  Future<void> saveLanguage(String language) async {
    this.language = language;
  }

  Fault? permissionError;
  bool saved = false;
  Future<void>? resumeGate;
  @override
  Future<bool> resume(String root) async {
    await resumeGate;
    return authenticated = saved;
  }

  Future<void>? permissionGate;
  String state = 'live';
  @override
  Future<void> begin(String root, String access, String refresh) async {
    saved = true;
    authenticated = true;
    begins++;
  }

  @override
  Future<String> token() async =>
      authenticated ? 'test-session' : throw Fault.expired;
  @override
  Future<void> logout() async {
    saved = false;
    authenticated = false;
    tracking = null;
    logoutCount++;
  }

  @override
  Future<void> stop() async {
    tracking = null;
    stops++;
  }

  @override
  Future<void> share(Job job, String msg) async {
    if (!job.tracking || !authenticated) throw Fault.denied;
    starts++;
    tracking = job.id;
  }

  @override
  Future<Json> status() async => {
    'state': state,
    'id': tracking,
    'accuracy': 11.0,
    'last': DateTime.now().millisecondsSinceEpoch,
  };
  @override
  Future<void> permission({bool location = true}) async {
    if (permissionGate != null) await permissionGate;
    if (permissionError != null) throw permissionError!;
  }

  @override
  Future<void> notify(String msg) async {
    alerts++;
  }
}

class Fixture implements HttpClientAdapter {
  Fixture({List<Json>? jobs}) : jobs = jobs ?? [sample()] {
    final dio = Dio()..httpClientAdapter = this;
    c = Dispatch(
      CourierApi(
        device,
        transport: dio,
        root: 'https://courier.invalid/api/v1',
      ),
    );
  }
  final Device device = Device();
  late final Dispatch c;
  final List<Json> jobs;
  final List<RequestOptions> requests = [];
  final List<Json> events = [];
  final Set<String> references = {};
  bool loseReply = false, available = true, offline = false, revoked = false;
  int lostStatus = 503;
  bool historyOffline = false;
  Future<void>? historyGate;
  bool ledgerOffline = false;
  String ledgerAction = 'DELIVER';
  String? wrongReplyId;
  String role = 'COURIER';
  int offices = 1;
  Future<void> login() =>
      c.login('courier@example.invalid', 'local-test', '123456');
  Job get job => c.board!.jobs.first;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    ResponseBody json(dynamic data, [int code = 200]) =>
        ResponseBody.fromString(
          jsonEncode(data),
          code,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
    final uri = options.uri;
    if (uri.host != 'courier.invalid' || options.followRedirects) {
      return json({}, 400);
    }
    if (offline) return json({}, 503);
    if (uri.path == '/api/v1/health/') {
      return json({'service': 'darmalton-api', 'status': 'ok'});
    }
    if (uri.path == '/api/v1/auth/login/') {
      return json({
        'access': 'test-access',
        'refresh': 'test-refresh',
        'user': {
          'id': courierId,
          'role': role,
          'first_name': 'پیک',
          'last_name': 'آزمایشی',
        },
      });
    }
    if (revoked || options.headers['Authorization'] != 'Bearer test-session') {
      return json({}, 403);
    }
    final path = uri.path.replaceFirst('/api/v1/', '');
    if (path == 'auth/me/') {
      return json({
        'id': courierId,
        'role': role,
        'first_name': 'Courier',
        'last_name': 'A',
      });
    }
    const root = CourierApi.endpoint;
    if (path == 'notifications/unread-count/') return json({'count': 0});
    if (path == '${root}updates/') {
      return json([
        {
          'order_number': 'QA-1201',
          'action': 'ASSIGN',
          'created_at': stamp,
          'amount': null,
        },
      ]);
    }
    if (path == '${root}context/') {
      return json(
        List.generate(
          offices,
          (_) => {
            'branch_id': branchId,
            'branch_name': 'دواخانه نمونه کابل',
            'duty': 'COURIER',
            'available': available,
          },
        ),
      );
    }
    if (path == '${root}availability/') {
      available = options.data['available'];
      return json({}, 204);
    }
    if (path == '${root}finances/') {
      final completed = jobs.where((j) => j['state'] == 'DELIVERED');
      final moneyHeld = completed
          .where((row) => row['remitted'] == null)
          .fold(0, (sum, row) => sum + requiredMoney(row['collected']));
      return json({
        'completed_today': completed.length,
        'collected_today': decimal(moneyHeld),
        'remitted_today': '0.00',
        'held': decimal(moneyHeld),
        'outstanding': decimal(moneyHeld),
      });
    }
    if (path == '${root}transactions/') {
      if (ledgerOffline) return json({}, 503);
      return json([
        for (final j in jobs.where((j) => j['state'] == 'DELIVERED'))
          {
            'order_number': j['order_number'],
            'created_at': stamp,
            'action': ledgerAction,
            'amount': j['collected'],
          },
      ]);
    }
    if (path == root) {
      if (uri.queryParameters['active'] != 'true') await historyGate;
      if (historyOffline && uri.queryParameters['active'] != 'true') {
        return json({}, 503);
      }
      return json({
        'results': jobs
            .where(
              (j) =>
                  uri.queryParameters['active'] != 'true' ||
                  j['state'] != 'CANCELLED' &&
                      j['state'] != 'DECLINED' &&
                      j['remitted'] == null &&
                      !(j['payment_method'] != 'CASH_ON_DELIVERY' &&
                          j['state'] == 'DELIVERED'),
            )
            .toList(),
        'next': null,
      });
    }
    if (path.endsWith('/event/')) {
      final body = Json.from(options.data);
      final j = jobs.firstWhere((j) => path.contains(j['id']));
      events.add(body);
      if (references.add(body['reference'])) {
        switch (body['action']) {
          case 'ACCEPT':
            j['accepted_at'] = stamp;
          case 'DECLINE':
            j['state'] = 'DECLINED';
          case 'PICKUP':
            j['state'] = 'IN_TRANSIT';
          case 'START':
            j['started_at'] = stamp;
          case 'DELIVER':
            j['state'] = 'DELIVERED';
            j['collected'] = body['amount'];
            j['outstanding'] = decimal(
              requiredMoney(j['expected']) - requiredMoney(body['amount']),
            );
            if (j['outstanding'] == '0.00') j['payment_status'] = 'PAID';
          case 'FAIL':
            j['state'] = 'FAILED';
          case 'REFUSE':
            j['state'] = 'REFUSED';
          case 'HANDOVER_CASH':
            j['handover_status'] = 'PENDING';
          default:
            return json({}, 400);
        }
      }
      if (loseReply) {
        loseReply = false;
        return json({}, lostStatus);
      }
      if (wrongReplyId != null) return json({...j, 'id': wrongReplyId});
      return json(j);
    }
    return json({}, 404);
  }
}
