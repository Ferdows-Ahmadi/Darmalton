import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/legacy.dart';

import 'models.dart';
import 'network.dart';
import 'strings.dart';

final dispatchProvider = ChangeNotifierProvider<Dispatch>(
  (ref) => Dispatch(CourierApi(RouteBridge())),
);

/// Only a server response changes the authoritative delivery and financial data.
/// One in-flight mutation per session. A timeout retains the exact request.
class Dispatch extends ChangeNotifier {
  Dispatch(this.api);
  final CourierApi api;
  Board? board;
  bool restoring = false;
  bool _mustForget = false;
  Language lang = Language.fa;
  ThemeMode theme = ThemeMode.system;
  Future<void> chooseTheme(ThemeMode mode) async {
    theme = mode;
    _update();
    try {
      await api.device.saveTheme(mode.name);
    } catch (_) {
      // Retain the choice for the current process if storage is unavailable.
    }
  }

  Fault? fault;
  bool busy = false,
      visible = true,
      history = false,
      hasMore = false,
      change = false;
  String? selected, mapId;
  int section = 0, page = 1, _generation = 0, _navigation = 0;
  int? _unread;
  int get unread => _unread ?? 0;
  List<Job> archive = [];
  List<Transaction> transactions = [];
  DateTime? day;
  String? _transactionsFor;
  String get ledgerDate => dayOf(day ?? kabul(DateTime.now()));
  bool get ledgerReady => _transactionsFor == ledgerDate;
  Attempt? pending;
  Json gps = {};
  Timer? _poll, _report;
  bool _disposed = false;
  Job? get focus =>
      board?.find(selected) ??
      archive.where((j) => j.id == selected).firstOrNull;
  Job? get target =>
      board?.jobs.where((j) => j.active && j.id == mapId).firstOrNull ??
      board?.jobs.where((j) => j.active).firstOrNull;
  bool get blocked => busy || pending != null;
  bool get backable => selected != null || history || section != 0;
  bool get isToday =>
      day == null || dayOf(day!) == dayOf(kabul(DateTime.now()));
  void _update() {
    if (!_disposed) notifyListeners();
  }

  void language(Language value) {
    lang = value;
    _update();
    unawaited(_saveLanguage(value));
  }

  Future<void> restoreLanguage() async {
    try {
      final name = await api.device.savedTheme();
      theme =
          ThemeMode.values.where((v) => v.name == name).firstOrNull ??
          ThemeMode.system;
    } catch (_) {
      theme = ThemeMode.system;
    }
    try {
      final name = await api.device.savedLanguage();
      lang =
          Language.values.where((v) => v.name == name).firstOrNull ??
          Language.fa;
    } catch (_) {
      // Language preferences must never prevent authentication.
      lang = Language.fa;
    }
  }

  Future<void> _saveLanguage(Language value) async {
    try {
      await api.device.saveLanguage(value.name);
    } catch (_) {
      // Retain the selection for this session if device storage is unavailable.
    }
  }

  void report(Fault value) {
    fault = value;
    _update();
  }

  void dismiss() {
    change = false;
    _update();
  }

  void open(Job j) {
    _navigation++;
    selected = j.id;
    _update();
  }

  void back() {
    _navigation++;
    if (selected != null) {
      selected = null;
    } else if (history) {
      history = false;
      archive = [];
    } else {
      tab(0);
      return;
    }
    _update();
  }

  void tab(int n, {String? address}) {
    _navigation++;
    history = false;
    archive = [];
    selected = null;
    section = n;
    if (address != null) mapId = address;
    _update();
    if (n == 2 && board != null) unawaited(refresh());
  }

  Future<void> showHistory([int index = 1]) async {
    if (index < 1 || blocked || board == null) return;
    await _guard(() async {
      final generation = _generation;
      final destination = _navigation;
      final list = await api.page(board!.courier, index);
      if (generation != _generation || destination != _navigation) return;
      archive = list.$1;
      hasMore = list.$2;
      page = index;
      history = true;
      selected = null;
    });
  }

  void lifecycle(bool active) {
    visible = active;
    if (active && restoring && !busy) {
      unawaited(restoreSession());
      return;
    }
    if (active && board != null) {
      unawaited(refresh());
      unawaited(status());
    }
  }

  Future<void> _guard(Future<void> Function() fn, {bool quiet = false}) async {
    if (busy || _disposed) return;
    final initial = _generation;
    busy = true;
    if (!quiet && pending == null) fault = null;
    _update();
    try {
      await fn();
    } catch (e) {
      if (initial != _generation) return;
      final issue = e is Fault ? e : Fault.unavailable;
      if (issue == Fault.denied || issue == Fault.expired) {
        await logout(issue);
        return;
      }
      fault = pending == null ? issue : Fault.retry;
    } finally {
      if (initial == _generation) {
        busy = false;
        _update();
      }
    }
  }

  Future<void> checkConnection() => _guard(api.checkConnection);

  Future<void> login(String email, String password, String factor) =>
      _guard(() async {
        final session = _generation;
        final result = await api.login(email, password, factor);
        await _activate(result, session);
      });

  Future<void> restoreSession() async {
    if (_disposed || busy || board != null) return;
    if (_mustForget) {
      await logout();
      return;
    }
    restoring = true;
    await _guard(() async {
      final generation = _generation;
      final verified = await api.resume();
      if (_disposed || generation != _generation) return;
      if (verified == null) {
        restoring = false;
        return;
      }
      await _activate(verified, generation);
    });
  }

  Future<void> _activate(Board result, int generation) async {
    if (_disposed || generation != _generation) return;
    final restored = await api.restore(result);
    if (_disposed || generation != _generation) return;
    board = result;
    restoring = false;
    pending = restored.$2;
    if (restored.$1) {
      selected = pending?.job.id;
      fault = pending != null ? Fault.retry : Fault.conflict;
    }
    _schedule();
    await _alerts(false);
  }

  void _schedule() {
    _poll?.cancel();
    _report?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 36), (_) {
      if (visible) unawaited(refresh(quiet: true));
    });
    _report = Timer.periodic(const Duration(seconds: 6), (_) {
      if (visible && board?.jobs.any((j) => j.tracking) == true) {
        unawaited(status());
      }
    });
  }

  Future<void> status() async {
    final generation = _generation;
    try {
      final result = await api.device.status();
      if (generation != _generation || board == null) return;
      gps = result;
      if (result['id'] != null && board?.find(result['id'])?.tracking != true) {
        await _stop();
      }
    } catch (_) {
      if (generation != _generation) return;
      gps = {};
    }
    _update();
  }

  String trackingState(Job j) {
    if (gps['id'] != j.id || !j.tracking) return 'stopped';
    final state = gps['state'] ?? 'stopped';
    final last = gps['last'] as int? ?? 0;
    if (last != 0 &&
        DateTime.now().millisecondsSinceEpoch - last > 45000 &&
        {'waiting', 'live'}.contains(state)) {
      return 'stale';
    }
    return state;
  }

  Future<void> _stop() async {
    gps = {};
    await api.device.stop();
  }

  Future<void> _alerts(bool changed) async {
    final generation = _generation;
    try {
      final count = await api.unread();
      if (generation != _generation) return;
      changed = changed || (_unread != null && count > _unread!);
      _unread = count;
    } on Fault catch (f) {
      if (f == Fault.expired || f == Fault.denied) rethrow;
    }
    if (changed && board != null && generation == _generation) {
      change = true;
      try {
        await api.device.notify(lang.change);
      } catch (_) {
        /* The in-app banner remains. */
      }
    }
  }

  String _signature(Board b) => b.jobs
      .map(
        (j) =>
            '${j.id}/${j.phase}/${j.handover}/${j.payment}/${j.collected}/${j.updated}',
      )
      .join('|');
  Future<void> _load({bool notify = false}) async {
    final before = board!;
    final generation = _generation;
    if (section == 2) _clearLedger();
    final next = await api.load(before.courier.id, before.courier.name);
    if (generation != _generation) return;
    board = next;
    // Stop immediately on cancellation, even if a later history read fails.
    if (before.jobs.any(
      (j) => j.tracking && next.find(j.id)?.tracking != true,
    )) {
      await _stop();
      if (generation != _generation) return;
    }
    if (history) {
      // Hide historical detail until the current access check succeeds.
      archive = [];
      final result = await api.page(next.courier, page);
      if (generation != _generation) return;
      if (history) {
        archive = result.$1;
        hasMore = result.$2;
      }
    }
    if (focus == null) selected = null;
    if (section == 2) {
      await _loadLedger();
      if (generation != _generation) return;
    }
    await _alerts(notify && _signature(before) != _signature(next));
    if (generation != _generation) return;
    if (fault == Fault.offline || fault == Fault.conflict) fault = null;
  }

  Future<void> refresh({bool quiet = false}) async {
    if (board == null || pending != null) return;
    await _guard(() => _load(notify: true), quiet: quiet);
  }

  Future<void> daily(int step) async {
    if (blocked || board == null || step > 0 && isToday) return;
    final next = (day ?? kabul(DateTime.now())).add(Duration(days: step));
    await _guard(() async {
      day = dayOf(next) == dayOf(kabul(DateTime.now())) ? null : next;
      await _loadLedger();
    });
  }

  void _clearLedger() {
    _transactionsFor = null;
    transactions = [];
  }

  Future<void> _loadLedger() async {
    final generation = _generation;
    final date = ledgerDate;
    _clearLedger();
    final rows = await api.transactions(date);
    if (generation != _generation || ledgerDate != date) return;
    transactions = rows;
    _transactionsFor = date;
  }

  Future<void> toggle(bool available) => _guard(() async {
    if (pending != null) return;
    final generation = _generation;
    await api.available(board!.courier, available);
    if (generation != _generation) return;
    await _load();
  });
  Future<void> notifications() =>
      _guard(() => api.device.permission(location: false));
  List<Transaction>? updates;
  Future<void> loadUpdates() => _guard(() async {
    if (board == null) return;
    final generation = _generation;
    updates = null;
    final rows = await api.updates();
    if (generation == _generation && board != null) updates = rows;
  });
  Future<void> share(Job j) => _guard(() async {
    if (pending != null) return;
    final generation = _generation;
    await api.device.permission();
    if (generation != _generation) return;
    await _load();
    if (generation != _generation) return;
    final fresh = board?.find(j.id);
    if (fresh == null || !fresh.tracking) throw Fault.conflict;
    await api.device.share(fresh, lang.routeMessage);
    if (generation != _generation) return;
    await status();
  });
  Future<void> submit(Attempt a) => _guard(() async {
    if (board == null || pending != null && pending != a) throw Fault.conflict;
    final generation = _generation;
    final job = board!.find(a.job.id);
    if (job == null ||
        job.phase != a.job.phase ||
        job.payment != a.job.payment ||
        job.handover != a.job.handover ||
        job.expected != a.job.expected ||
        job.collected != a.job.collected) {
      throw Fault.conflict;
    }
    if (a.move == Move.start) await api.device.permission();
    if (a.move.terminal) await _stop();
    // Android permission and stop callbacks can outlive sign-out and re-login.
    if (generation != _generation || board == null) return;
    final owner = board!.courier;
    await api.remember(owner, a);
    if (generation != _generation || board == null) return;
    pending = a;
    final Job result;
    try {
      result = await api.event(board!.courier, a);
    } on Fault catch (e) {
      if (generation != _generation) return;
      if (e != Fault.offline && e != Fault.unavailable) {
        pending = null;
        if (e != Fault.denied && e != Fault.expired) {
          await api.remember(owner, null);
        }
      }
      if (generation != _generation || board == null) return;
      if (e == Fault.conflict || e == Fault.rejected) await _load();
      rethrow;
    }
    if (generation != _generation || board == null) return;
    pending = null;
    fault = null;
    final b = board!;
    board = Board(b.courier, [
      for (final row in b.jobs) row.id == result.id ? result : row,
    ], b.finance);
    if (a.move.terminal || a.move == Move.handCash || a.move == Move.decline) {
      selected = null;
      history = false;
      archive = [];
    }
    await api.remember(owner, null);
    if (generation != _generation || board == null) return;
    if (a.move == Move.start && result.tracking) {
      await api.device.share(result, lang.routeMessage);
      if (generation != _generation) return;
      await status();
      if (generation != _generation) return;
    }
    await _load();
  });
  Future<void> retry() => pending == null ? refresh() : submit(pending!);
  Future<void> logout([Fault? reason]) async {
    _generation++;
    _poll?.cancel();
    _report?.cancel();
    board = null;
    restoring = false;
    selected = null;
    mapId = null;
    pending = null;
    archive = [];
    _clearLedger();
    updates = null;
    gps = {};
    day = null;
    _unread = null;
    section = 0;
    history = false;
    change = false;
    fault = reason;
    busy = true;
    _update();
    final generation = _generation;
    try {
      await api.close();
      _mustForget = false;
    } catch (_) {
      if (generation == _generation) {
        // Stay locked until the device confirms removal of the saved session.
        _mustForget = true;
        restoring = true;
        fault = Fault.unavailable;
      }
    } finally {
      if (generation == _generation) {
        busy = false;
        _update();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _poll?.cancel();
    _report?.cancel();
    api.cancelRequests();
    super.dispose();
  }
}
