import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'app_settings.dart';
import 'providers.dart';
import 'pricing_session.dart';
import 'strings.dart';

/// Network reachability comes from our API, not Wi-Fi presence. No background
/// retries or polling while the app is healthy, paused or disposed.
class OfflineNotice extends ConsumerStatefulWidget {
  const OfflineNotice({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<OfflineNotice> createState() => _OfflineNoticeState();
}

class _OfflineNoticeState extends ConsumerState<OfflineNotice>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _attempt = 0;
  bool _foreground = true, _checking = false, _saving = false;
  static const _delays = [3, 6, 12, 24, 45, 60];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(offlineProvider, (previous, offline) {
      _timer?.cancel();
      if (offline) {
        _schedule();
      } else if (previous == true) {
        _attempt = 0;
        scheduleMicrotask(_resume);
      }
    }, fireImmediately: true);
    ref.listenManual(authProvider, (_, next) {
      if (next.value != null) scheduleMicrotask(_syncLanguage);
    }, fireImmediately: true);
  }

  void _schedule() {
    if (!_foreground || !mounted || !ref.read(offlineProvider)) return;
    _timer?.cancel();
    final index = _attempt.clamp(0, _delays.length - 1);
    _timer = Timer(Duration(seconds: _delays[index]), _probe);
  }

  Future<void> _probe() async {
    if (!mounted || !_foreground || _checking || !ref.read(offlineProvider)) {
      return;
    }
    _timer?.cancel();
    setState(() => _checking = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .get<Map<String, dynamic>>('/health/', skipAuthorization: true);
      if (mounted && _foreground && response.data?['status'] == 'ok') {
        ref.read(offlineProvider.notifier).markOnline();
      }
    } on ApiException {
      // Remain usable while the server is unreachable.
    } finally {
      if (mounted) {
        setState(() => _checking = false);
        _attempt++;
        _schedule();
      }
    }
  }

  Future<void> _syncLanguage() async {
    if (!mounted || _saving || ref.read(offlineProvider)) return;
    final user = ref.read(authProvider).value;
    if (user == null) return;
    _saving = true;
    try {
      final choice = await ref
          .read(localCacheProvider)
          .pendingLanguage(user.id);
      if (!mounted ||
          choice == null ||
          ref.read(authProvider).value?.id != user.id) {
        return;
      }
      await ref.read(authProvider.notifier).updatePreferredLanguage(choice);
    } on ApiException {
      // A saved preference is retried on the next resume, never on a loop.
    } finally {
      _saving = false;
    }
  }

  void _resume() {
    if (!mounted || !_foreground || ref.read(offlineProvider)) return;
    final auth = ref.read(authProvider);
    if (!auth.isLoading && auth.value == null && !auth.hasError) {
      ref.invalidate(authProvider);
    } else {
      unawaited(_syncLanguage());
    }
    ref.read(pricingRevisionProvider.notifier).refresh();
    ref.invalidate(categoriesProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _timer?.cancel();
    } else if (ref.read(offlineProvider)) {
      unawaited(_probe());
    } else {
      unawaited(_syncLanguage());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(offlineProvider);
    final colors = Theme.of(context).colorScheme;
    // Keep the Navigator mounted in the same slot across transitions.
    return Column(
      children: [
        Expanded(child: widget.child),
        if (offline && MediaQuery.viewInsetsOf(context).bottom == 0)
          Material(
            color: colors.surfaceContainerHigh,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          DariStrings.t(
                            'اینترنت قطع است. قیمت‌ها مربوط به آخرین بازدید است.',
                            'Offline · Showing saved prices',
                            pashto: 'انټرنېټ نشته. خوندي شوې بیې ښودل کېږي.',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _checking ? null : _probe,
                      child: Text(
                        DariStrings.t(
                          'تلاش دوباره',
                          'Retry',
                          pashto: 'بیا هڅه',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
