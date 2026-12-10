import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final auth = ref.watch(authProvider);
  final owner = !auth.isLoading && !auth.hasError ? auth.value?.id : null;
  if (owner == null) return 0;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(
          '/notifications/',
          query: {'unread': 'true'},
        );
    if (!ref.mounted || ref.read(authProvider).value?.id != owner) {
      throw StateError('Request superseded');
    }
    final count = response.data?['count'];
    if (count is! int || count < 0) {
      throw const FormatException('Invalid unread count');
    }
    return count;
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        ref.mounted &&
        ref.read(authProvider).value?.id == owner) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
}, retry: (_, _) => null);

final inboxTopicProvider = NotifierProvider<InboxTopic, String>(InboxTopic.new);

class InboxTopic extends Notifier<String> {
  @override
  String build() => '';
  void setTopic(String topic) => state = topic;
}

class InboxPage {
  const InboxPage(
    this.items,
    this.more, {
    this.loadingMore = false,
    this.pageError = false,
  });
  final List<AppNotification> items;
  final bool more;
  final bool loadingMore;
  final bool pageError;
}

final inboxProvider = AsyncNotifierProvider.autoDispose
    .family<InboxController, InboxPage, bool>(
      InboxController.new,
      retry: (_, _) => null,
    );

class InboxController extends AsyncNotifier<InboxPage> {
  InboxController(this.unread);
  final bool unread;
  String? owner;
  int page = 1;
  @override
  Future<InboxPage> build() async {
    final auth = ref.watch(authProvider);
    owner = !auth.isLoading && !auth.hasError ? auth.value?.id : null;
    ref.watch(inboxTopicProvider);
    page = 1;
    if (owner == null) return const InboxPage([], false);
    return fetch(1);
  }

  Future<InboxPage> fetch(int number) async {
    final current = owner;
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(
          '/notifications/',
          query: {
            'page': number,
            if (unread) 'unread': 'true',
            if (ref.read(inboxTopicProvider).isNotEmpty)
              'topic': ref.read(inboxTopicProvider),
          },
        );
    if (!ref.mounted || ref.read(authProvider).value?.id != current) {
      throw StateError('Request superseded');
    }
    final data = response.data!;
    return InboxPage(
      (data['results'] as List)
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList(),
      data['next'] != null,
    );
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.more || current.loadingMore) return;
    state = AsyncData(InboxPage(current.items, true, loadingMore: true));
    try {
      final next = await fetch(page + 1);
      if (!ref.mounted) return;
      page++;
      final items = {
        for (final e in current.items) e.id: e,
        for (final e in next.items) e.id: e,
      };
      state = AsyncData(InboxPage(items.values.toList(), next.more));
    } catch (_) {
      if (ref.mounted) {
        state = AsyncData(InboxPage(current.items, true, pageError: true));
      }
    }
  }
}

void refreshNotifications(WidgetRef ref) {
  ref.invalidate(unreadCountProvider);
  ref.invalidate(notificationsProvider);
  ref.invalidate(inboxProvider(false));
  ref.invalidate(inboxProvider(true));
}
