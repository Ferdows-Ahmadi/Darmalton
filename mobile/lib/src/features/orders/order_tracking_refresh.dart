import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import 'order_tracking_state.dart';

final trackingRouteObserver = RouteObserver<PageRoute<dynamic>>();

// Private, screen-lifetime state, keyed to authentication. Never public cache.
final trackingOrderProvider = FutureProvider.autoDispose.family<Order, String>((
  ref,
  id,
) async {
  final auth = ref.watch(authProvider);
  final user = auth.isLoading
      ? await ref.read(authProvider.future)
      : auth.value;
  if (!ref.mounted) {
    throw StateError('Tracking request superseded by authentication change');
  }
  if (user == null) {
    throw const ApiException('Authentication required', statusCode: 401);
  }
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>('/orders/$id/');
    return Order.fromJson(response.data!);
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        ref.mounted &&
        ref.read(authProvider).value?.id == user.id) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
}, retry: (_, _) => null);

/// Order status reads. Courier coordinates have a separate screen-scoped lifecycle.
/// One timer, no overlapping reads, and no retries after a failed automatic read.
class TrackingRefreshLoop {
  TrackingRefreshLoop(
    this.refresh, {
    this.interval = const Duration(seconds: 20),
  });
  final Future<void> Function() refresh;
  final Duration interval;
  Timer? _timer;
  bool _disposed = false, _busy = false, _failed = false;
  bool _visible = false, _foreground = false, _authenticated = false;
  String _state = '';
  bool get _eligible =>
      !_disposed &&
      !_busy &&
      !_failed &&
      _visible &&
      _foreground &&
      _authenticated &&
      trackingActive(_state);
  void update({
    required bool visible,
    required bool foreground,
    required bool authenticated,
    required String state,
  }) {
    _visible = visible;
    _foreground = foreground;
    _authenticated = authenticated;
    _state = state;
    _schedule();
  }

  void _schedule() {
    if (!_eligible) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer(interval, () {
      _timer = null;
      request();
    });
  }

  Future<void> request() async {
    if (_disposed || _busy || !_visible || !_foreground || !_authenticated) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    _busy = true;
    try {
      await refresh();
      _failed = false;
    } catch (_) {
      _failed = true;
    } finally {
      _busy = false;
      _schedule();
    }
  }

  void failed() {
    _failed = true;
    _schedule();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
