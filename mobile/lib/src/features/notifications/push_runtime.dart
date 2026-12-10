import '../../core/customer_demo.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app.dart' show routerProvider;
import '../../core/app_settings.dart';
import '../../core/providers.dart';
import '../../core/push_session.dart';
import 'notification_copy.dart';
import 'notification_data.dart';

final notificationMessengerKey = GlobalKey<ScaffoldMessengerState>();
final pushRegistrationProvider = NotifierProvider<PushRegistrationState, bool?>(
  PushRegistrationState.new,
);

class PushRegistrationState extends Notifier<bool?> {
  @override
  bool? build() => null;
  void set(bool? value) => state = value;
}

final pushStatusProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  try {
    return await pushChannel.invokeMapMethod<String, dynamic>('status') ??
        {'configured': false};
  } catch (_) {
    return {'configured': false};
  }
});

String newPushBinding() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class NotificationRuntime extends ConsumerStatefulWidget {
  const NotificationRuntime({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<NotificationRuntime> createState() =>
      _NotificationRuntimeState();
}

class _NotificationRuntimeState extends ConsumerState<NotificationRuntime>
    with WidgetsBindingObserver {
  StreamSubscription<dynamic>? events;
  Future<void> queue = Future.value();
  String? binding, owner;
  Map<String, dynamic>? pendingTap;
  int revision = 0;
  final received = <String>{};
  @override
  void initState() {
    super.initState();
    if (customerDemo) return;
    WidgetsBinding.instance.addObserver(this);
    try {
      events = const EventChannel('darmalton/push_events')
          .receiveBroadcastStream()
          .listen(
            (value) => event(Map<String, dynamic>.from(value as Map)),
            onError: (_) {},
          );
    } catch (_) {
      /* Unsupported test platform. */
    }
    ref.listenManual(authProvider, (previous, next) {
      if (previous?.value != null && previous!.value?.id != next.value?.id) {
        binding = owner = null;
        unawaited(
          pushChannel.invokeMethod<void>('clear').catchError((Object _) {}),
        );
      }
      if (!next.isLoading && previous?.value?.id != next.value?.id) {
        ref.read(pushSessionProvider).paused = false;
      }
      if (!next.isLoading) schedule();
    }, fireImmediately: true);
    ref.listenManual(pushStatusProvider, (_, _) => schedule());
    ref.listenManual(appSettingsProvider, (_, _) => schedule());
    unawaited(initialTap());
  }

  Future<void> initialTap() async {
    try {
      pendingTap = await pushChannel.invokeMapMethod<String, dynamic>(
        'initialTap',
      );
      schedule();
    } catch (_) {
      /* No native push support. */
    }
  }

  void schedule() {
    final next = ++revision;
    queue = queue.then((_) => sync(next)).catchError((Object _) {
      if (mounted && next == revision) {
        ref.read(pushRegistrationProvider.notifier).set(false);
      }
    });
  }

  Future<void> sync(int ticket) async {
    if (!mounted || ticket != revision) return;
    if (ref.read(pushSessionProvider).paused) return;
    final auth = ref.read(authProvider);
    if (auth.isLoading) return;
    final user = auth.hasError ? null : auth.value;
    if (user == null) {
      binding = owner = null;
      try {
        await pushChannel.invokeMethod<void>('clear');
      } catch (_) {}
      if (pendingTap != null && mounted) {
        final id = pendingTap!['notification_id'];
        pendingTap = null;
        if (validNotificationId(id)) {
          ref.read(routerProvider).push('/notifications/$id');
        }
      }
      return;
    }
    // An existing Android alert remains navigable when permission is later
    // disabled or sending is unavailable. The resolver re-checks ownership.
    if (pendingTap != null) {
      final id = pendingTap!['notification_id'];
      pendingTap = null;
      if (validNotificationId(id)) {
        ref.read(routerProvider).push('/notifications/$id');
      }
    }
    final status = await ref.read(pushStatusProvider.future);
    if (!mounted || ticket != revision || status['configured'] != true) return;
    final settings = await ref.read(appSettingsProvider.future);
    if (!settings.notifications || status['allowed'] != true) {
      binding = owner = null;
      await ref
          .read(pushSessionProvider)
          .clear(ref.read(apiClientProvider), pause: false);
      return;
    }
    final identity = await pushChannel.invokeMapMethod<String, dynamic>(
      'identity',
    );
    if (!mounted || ticket != revision || identity == null) return;
    owner = user.id;
    binding = identity['owner'] == user.id && identity['binding'] is String
        ? identity['binding'] as String
        : newPushBinding();
    final token = await pushChannel.invokeMethod<String>('token');
    if (!mounted ||
        ticket != revision ||
        token == null ||
        ref.read(pushSessionProvider).paused) {
      return;
    }
    await pushChannel.invokeMethod<void>('bind', {
      'owner': user.id,
      'binding': binding,
      'language': settings.languageCode,
    });
    await ref
        .read(apiClientProvider)
        .post(
          '/push/registration/',
          data: {
            'installation_id': identity['installation_id'],
            'secret': identity['secret'],
            'binding': binding,
            'token': token,
          },
        );
    if (!mounted ||
        ticket != revision ||
        ref.read(pushSessionProvider).paused) {
      await pushChannel.invokeMethod<void>('clear');
      return;
    }
    if (pendingTap != null) {
      final tap = pendingTap!;
      pendingTap = null;
      event(tap);
    }
    ref.read(pushRegistrationProvider.notifier).set(true);
  }

  void event(Map<String, dynamic> value) {
    if (!mounted) return;
    if (value['type'] == 'token_changed') {
      schedule();
      return;
    }
    if (ref.read(authProvider).isLoading) {
      if (value['type'] == 'tap') pendingTap = value;
      return;
    }
    if (value['binding'] != binding ||
        owner == null ||
        ref.read(authProvider).value?.id != owner) {
      return;
    }
    final id = value['notification_id'];
    if (!validNotificationId(id)) return;
    if (value['type'] != 'tap' && received.contains(id)) return;
    refreshNotifications(ref);
    if (value['type'] == 'tap') {
      ref.read(routerProvider).push('/notifications/$id');
    } else if (received.add(id as String)) {
      final copy = NotificationCopy.of(context);
      notificationMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(copy.arrival),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: copy.view,
            onPressed: () =>
                ref.read(routerProvider).push('/notifications/$id'),
          ),
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(pushStatusProvider);
      if (ref.read(authProvider).value != null) refreshNotifications(ref);
      schedule();
    }
  }

  @override
  void dispose() {
    revision++;
    unawaited(events?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

bool validNotificationId(Object? id) =>
    id is String &&
    RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(id);
