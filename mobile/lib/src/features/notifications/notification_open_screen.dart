import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth_gate.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import 'notification_copy.dart';
import 'notification_data.dart';
import 'notifications_screen.dart';
import 'push_runtime.dart' show validNotificationId;

class NotificationOpenScreen extends ConsumerStatefulWidget {
  const NotificationOpenScreen({required this.id, super.key});
  final String id;
  @override
  ConsumerState<NotificationOpenScreen> createState() =>
      _NotificationOpenScreenState();
}

class _NotificationOpenScreenState
    extends ConsumerState<NotificationOpenScreen> {
  String? openingOwner;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    ref.listenManual(authProvider, (_, auth) {
      if (!auth.isLoading &&
          !auth.hasError &&
          auth.value != null &&
          openingOwner != auth.value!.id) {
        openingOwner = auth.value!.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) open();
        });
      }
    }, fireImmediately: true);
  }

  Future<void> open() async {
    final owner = ref.read(authProvider).value?.id;
    if (owner == null) return;
    try {
      if (!validNotificationId(widget.id)) {
        throw const FormatException('Invalid event');
      }
      final api = ref.read(apiClientProvider);
      final response = await api.get<Map<String, dynamic>>(
        '/notifications/${widget.id}/',
      );
      final item = AppNotification.fromJson(response.data!);
      String? destination;
      if (item.orderId != null && validNotificationId(item.orderId)) {
        await api.get<Map<String, dynamic>>('/orders/${item.orderId}/');
        destination = '/orders/${item.orderId}';
      } else if (item.prescriptionId != null &&
          validNotificationId(item.prescriptionId)) {
        await api.get<Map<String, dynamic>>(
          '/prescriptions/${item.prescriptionId}/',
        );
        destination = '/prescription?record=${item.prescriptionId}';
      } else if (item.supportId != null && validNotificationId(item.supportId)) {
        destination = '/settings/help?conversation=${item.supportId}';
      }
      if (!mounted ||
          ref.read(authProvider).value?.id != owner ||
          ref.read(authProvider).isLoading) {
        return;
      }
      if (!item.isRead) {
        await api.post('/notifications/${item.id}/read/', data: const {});
      }
      if (!mounted ||
          ref.read(authProvider).value?.id != owner ||
          ref.read(authProvider).isLoading) {
        return;
      }
      refreshNotifications(ref);
      if (destination == null) {
        setState(() => failed = true);
      } else {
        // Replace the resolver, retaining the previous inbox/browsing context.
        context.pushReplacement(destination);
      }
    } catch (_) {
      if (mounted && ref.read(authProvider).value?.id == owner) {
        setState(() => failed = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final copy = NotificationCopy.of(context);
    final signedIn = !auth.isLoading && !auth.hasError && auth.value != null;
    return Scaffold(
      appBar: NotificationHeader(
        back: () =>
            context.canPop() ? context.pop() : context.go('/notifications'),
      ),
      body: SafeArea(
        child: auth.isLoading || signedIn && !failed
            ? const Center(child: CircularProgressIndicator())
            : NotificationEmpty(
                title: signedIn ? copy.inaccessible : copy.signIn,
                body: '',
                action: TextButton(
                  onPressed: () {
                    if (signedIn) {
                      context.go('/notifications');
                    } else {
                      context.push(
                        authenticationLocation(
                          'login',
                          '/notifications/${widget.id}',
                        ),
                      );
                    }
                  },
                  child: Text(signedIn ? copy.title : copy.login),
                ),
              ),
      ),
    );
  }
}
