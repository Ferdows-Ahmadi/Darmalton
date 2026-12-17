import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'models.dart';

const serviceRoot = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://api.darmalton.com/api/v1',
);
const serviceDelay = int.fromEnvironment(
  'COURIER_INTERVAL_SECONDS',
  defaultValue: 12,
);

/// Session rotation and location share one process-local Android credential owner.
class RouteBridge {
  static const channel = MethodChannel('com.darmalton.courier/route');
  Future<T?> invoke<T>(String method, [Json? args]) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'ended' => Fault.expired,
        'offline' => Fault.offline,
        _ => Fault.unavailable,
      };
    }
  }

  Future<void> begin(String root, String access, String refresh) =>
      invoke('begin', {'root': root, 'access': access, 'refresh': refresh});
  Future<bool> resume(String root) async =>
      await invoke<bool>('resume', {'root': root}) ?? false;
  Future<String> token() async =>
      await invoke<String>('token') ?? (throw Fault.expired);
  Future<void> logout() => invoke('logout');
  Future<String?> savedTheme() => invoke<String>('readTheme');
  Future<void> saveTheme(String mode) => invoke('saveTheme', {'theme': mode});
  Future<String?> readRetry(String scope) =>
      invoke<String>('readRetry', {'scope': scope});
  Future<void> saveRetry(String scope, String? value) =>
      invoke('saveRetry', {'scope': scope, 'value': value});
  Future<String?> savedLanguage() => invoke<String>('readLanguage');
  Future<void> saveLanguage(String language) =>
      invoke('saveLanguage', {'language': language});
  Future<void> stop() => invoke('stop');
  Future<void> permission({bool location = true}) async {
    switch (await invoke<String>('permission', {'location': location})) {
      case 'ready':
        return;
      case 'disabled':
        throw Fault.disabled;
      case 'notification':
        throw Fault.notification;
      default:
        throw Fault.permissions;
    }
  }

  Future<void> share(Job job, String msg) {
    if (!job.tracking) throw Fault.denied;
    return invoke('start', {
      'id': job.id,
      'message': msg,
      'interval': serviceDelay.clamp(10, 15),
    });
  }

  Future<void> notify(String msg) => invoke('alert', {'message': msg});
  Future<Json> status() async =>
      Map<String, dynamic>.from(await invoke<Map>('status') ?? {});
}

class CourierApi {
  CourierApi(this.device, {Dio? transport, String root = serviceRoot})
    : root = validateRoot(root),
      http = transport ?? Dio() {
    http.options = BaseOptions(
      baseUrl: this.root,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      sendTimeout: const Duration(seconds: 8),
      followRedirects: false,
      headers: {
        'X-Darmalton-Channel': 'mobile',
        'Accept': 'application/json',
        'Cache-Control': 'no-store',
      },
    );
  }
  static String validateRoot(String raw) {
    final uri = Uri.parse(raw);
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !(uri.path == '/api/v1/' || uri.path == '/api/v1')) {
      throw ArgumentError('HTTPS API root required');
    }
    return uri.replace(path: '/api/v1/').toString();
  }

  final Dio http;
  final RouteBridge device;
  final String root;
  String _scope(Person p) => '$root|${p.id}|${p.branch}';

  Future<void> remember(Person owner, Attempt? attempt) => device.saveRetry(
    _scope(owner),
    attempt == null ? null : jsonEncode(attempt.recovery),
  );

  Future<(bool, Attempt?)> restore(Board board) async {
    final raw = await device.readRetry(_scope(board.courier));
    if (raw == null) return (false, null);
    Attempt? action;
    try {
      action = Attempt.recover(board, jsonDecode(raw) as Json);
    } catch (_) {
      // Invalid or obsolete saved requests must never be submitted.
      action = null;
    }
    if (action == null) await remember(board.courier, null);
    return (true, action);
  }

  static const endpoint = 'operations/deliveries/';
  int epoch = 0;
  CancelToken _sessionRequests = CancelToken();
  Future<dynamic> request(String path, {Json? body, bool login = false}) async {
    final generation = epoch;
    try {
      final token = login ? null : await device.token();
      if (epoch != generation) throw Fault.expired;
      final r = await http.request<dynamic>(
        path,
        data: body,
        cancelToken: _sessionRequests,
        options: Options(
          method: body == null ? 'GET' : 'POST',
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        ),
      );
      if (epoch != generation) throw Fault.expired;
      return r.data;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == null || code >= 500 || code == 408 || code == 429) {
        throw Fault.offline;
      }
      if (login) throw Fault.login;
      if (code == 401 || code == 403) throw Fault.expired;
      if (code == 404 || code == 409) throw Fault.conflict;
      throw Fault.rejected;
    }
  }

  Future<void> checkConnection() async {
    try {
      final data = await request('health/', login: true);
      if (data is! Json ||
          data['status'] != 'ok' ||
          data['service'] != 'darmalton-api') {
        throw Fault.unavailable;
      }
    } on Fault catch (e) {
      throw e == Fault.login ? Fault.unavailable : e;
    }
  }

  Future<Board> login(String email, String password, String factor) async {
    final start = epoch;
    final result =
        await request(
              'auth/login/',
              body: {
                'email': email.trim(),
                'password': password,
                'mfa_code': digits(factor.trim()),
              },
              login: true,
            )
            as Json;
    final user = result['user'];
    if (user['role'] != 'COURIER') throw Fault.denied;
    if (start != epoch) throw Fault.expired;
    await device.begin(
      root,
      result['access'] as String,
      result['refresh'] as String,
    );
    if (start != epoch) throw Fault.expired;
    return _loadUser(user as Json);
  }

  Future<Board?> resume() async {
    final start = epoch;
    if (!await device.resume(root)) return null;
    if (start != epoch) throw Fault.expired;
    final current = await request('auth/me/');
    if (current is! Json || current['role'] != 'COURIER') throw Fault.denied;
    return _loadUser(current);
  }

  Future<Board> _loadUser(Json user) {
    return load(
      uuid(user['id']),
      [
        user['first_name'],
        user['last_name'],
      ].whereType<String>().join(' ').trim(),
    );
  }

  Future<Person> identity(String id, String name) async {
    final rows = (await request('${endpoint}context/') as List)
        .where((r) => r['duty'] == 'COURIER')
        .toList();
    if (rows.length != 1) throw Fault.denied;
    return Person(
      id,
      name,
      uuid(rows.single['branch_id']),
      rows.single['branch_name'],
      rows.single['available'] == true,
    );
  }

  Future<int> unread() async =>
      (await request('notifications/unread-count/'))['count'] as int;
  Future<List<Transaction>> updates() async {
    final rows = await request('${endpoint}updates/') as List;
    return [for (final r in rows) Transaction.from(r)];
  }

  Future<List<Transaction>> transactions(String day) async {
    final rows = await request('${endpoint}transactions/?date=$day') as List;
    return [for (final r in rows) Transaction.from(r)];
  }

  Future<(List<Job>, bool)> page(
    Person courier,
    int page, {
    bool active = false,
  }) async {
    final d =
        await request('$endpoint?page=$page${active ? '&active=true' : ''}')
            as Json;
    return (
      [for (final r in d['results']) Job.from(r, courier)],
      d['next'] != null,
    );
  }

  Future<Board> load(String id, String name) async {
    final actor = await identity(id, name);
    final jobs = <String, Job>{};
    for (int page = 1; ; page++) {
      final data = await request('$endpoint?active=true&page=$page') as Json;
      for (final r in data['results']) {
        final job = Job.from(r, actor);
        jobs[job.id] = job;
      }
      if (data['next'] == null) break;
      if (page >= 50) throw Fault.unavailable;
    }
    final finance = Finance.from(await request('${endpoint}finances/'));
    return Board(actor, jobs.values.toList(), finance);
  }

  Future<Job> event(Person person, Attempt attempt) async {
    final result = await request(
      '$endpoint${attempt.job.id}/event/',
      body: attempt.body,
    );
    final job = Job.from(result, person);
    // A mismatched receipt cannot confirm this attempt. Keep its reference.
    if (job.id != attempt.job.id) throw Fault.unavailable;
    return job;
  }

  Future<void> available(Person courier, bool value) async {
    await request(
      '${endpoint}availability/',
      body: {'branch_id': courier.branch, 'available': value},
    );
  }

  void cancelRequests() {
    epoch++;
    _sessionRequests.cancel();
    _sessionRequests = CancelToken();
  }

  Future<void> close() {
    cancelRequests();
    return device.logout();
  }
}
