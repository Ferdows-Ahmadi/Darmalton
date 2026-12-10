import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers.dart';

final pricingRevisionProvider = NotifierProvider<PricingRevision, int>(
  PricingRevision.new,
);

class PricingRevision extends Notifier<int> {
  @override
  int build() => 0;
  void refresh() => state++;
}

/// One lifecycle observer and one expiry timer for the application scope.
/// The API supplies expiry relative to server time, avoiding device-clock drift.
final Provider<PricingRefresh>
pricingRefreshProvider = Provider<PricingRefresh>((ref) {
  final service = PricingRefresh(() {
    if (!ref.mounted) return;
    ref.read(pricingRevisionProvider.notifier).refresh();
    if (ref.read(cartProvider).hasValue) {
      unawaited(ref.read(cartProvider.notifier).refresh());
    }
  });
  ref.listen(authProvider.select((state) => state.value?.id), (_, _) {
    ref.read(apiClientProvider).pricingBranchId = null;
    service.clearExpiry();
    // Cart already rebuilds from its owner dependency. Only public price
    // consumers need a separate revision; avoid a duplicate private refresh.
    scheduleMicrotask(() {
      if (ref.mounted) ref.read(pricingRevisionProvider.notifier).refresh();
    });
  });
  ref.onDispose(service.dispose);
  return service;
});

class PricingRefresh with WidgetsBindingObserver {
  PricingRefresh(this.onRefresh) {
    WidgetsBinding.instance.addObserver(this);
  }
  final VoidCallback onRefresh;
  Timer? _timer;
  DateTime? _deadline;
  bool _disposed = false;
  bool _active = true;
  void observe(Object? value) {
    if (_disposed) return;
    if (value is List) {
      for (final child in value) {
        observe(child);
      }
    }
    if (value is! Map) return;
    final expiry = DateTime.tryParse(
      value['quote_expires_at'] as String? ?? '',
    );
    final server = DateTime.tryParse(value['server_time'] as String? ?? '');
    if (expiry != null && server != null) {
      final remaining = expiry.difference(server);
      // Revalidate just before expiry so a healthy connection does not briefly
      // remove an offers shelf while its next fresh quote is in flight.
      final delay = remaining > const Duration(seconds: 4)
          ? remaining - const Duration(seconds: 2)
          : remaining.isNegative
          ? const Duration(seconds: 2)
          : remaining + const Duration(milliseconds: 100);
      final deadline = DateTime.now().add(delay);
      if (_deadline == null || deadline.isBefore(_deadline!)) {
        _deadline = deadline;
        _timer?.cancel();
        _timer = Timer(deadline.difference(DateTime.now()), refresh);
      }
    }
    for (final child in value.values) {
      if (child is Map || child is List) observe(child);
    }
  }

  void refresh() {
    if (_disposed) return;
    clearExpiry();
    if (_active) onRefresh();
  }

  void clearExpiry() {
    _timer?.cancel();
    _deadline = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) refresh();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
