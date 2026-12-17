import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_settings.dart';
import '../../core/auth_gate.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/push_session.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import '../cart/cart_components.dart' show cartCount;
import 'notification_copy.dart';
import 'notification_data.dart';
import 'push_runtime.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool unread = false, marking = false;
  String? actionError;
  @override
  void initState() {
    super.initState();
    // Opening the inbox must reconcile counts even when device alerts are off.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(unreadCountProvider);
    });
  }

  Future<void> refresh() async {
    refreshNotifications(ref);
    try {
      await ref.read(inboxProvider(unread).future);
    } catch (_) {}
  }

  Future<void> markAll() async {
    final owner = ref.read(authProvider).value?.id;
    setState(() {
      marking = true;
      actionError = null;
    });
    try {
      await ref
          .read(apiClientProvider)
          .post('/notifications/read-all/', data: const {});
      if (mounted && ref.read(authProvider).value?.id == owner) {
        refreshNotifications(ref);
      }
    } catch (_) {
      if (mounted) {
        setState(() => actionError = NotificationCopy.of(context).failed);
      }
    } finally {
      if (mounted) setState(() => marking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = NotificationCopy.of(context);
    final auth = ref.watch(authProvider);
    final count = ref.watch(unreadCountProvider);
    final data = ref.watch(inboxProvider(unread));
    final topic = ref.watch(inboxTopicProvider);
    final signedIn = !auth.isLoading && !auth.hasError && auth.value != null;
    final canMark = signedIn && !count.hasError && (count.value ?? 0) > 0;
    return Scaffold(
      backgroundColor: V2.of(context).surface,
      appBar: NotificationHeader(
        back: () => context.canPop() ? context.pop() : context.go('/profile'),
        markAll: canMark ? markAll : null,
        marking: marking,
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: refresh,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (signedIn)
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final (value, label, onlyUnread) in [
                              ('', copy.all, false),
                              ('orders', copy.t('سفارش‌ها', 'Orders'), false),
                              (
                                'prescriptions',
                                copy.t('نسخه‌ها', 'Prescriptions'),
                                false,
                              ),
                              ('support', copy.t('پشتیبانی', 'Support'), false),
                              (
                                '',
                                copy.unread(
                                  count.hasValue ? count.value : null,
                                ),
                                true,
                              ),
                            ])
                              ChoiceChip(
                                key: Key(
                                  onlyUnread
                                      ? 'notifications-unread'
                                      : value.isEmpty
                                      ? 'notifications-all'
                                      : 'notifications-topic-$value',
                                ),
                                showCheckmark: false,
                                label: Text(label),
                                labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                selected:
                                    unread == onlyUnread && topic == value,
                                selectedColor: V2.action,
                                backgroundColor: V2.of(context).panel,
                                labelStyle: V2.text(
                                  11,
                                  color: unread == onlyUnread && topic == value
                                      ? Colors.white
                                      : V2.of(context).ink,
                                  weight: FontWeight.w600,
                                ),
                                shape: StadiumBorder(
                                  side: BorderSide(color: V2.of(context).line),
                                ),
                                onSelected: (_) {
                                  setState(() => unread = onlyUnread);
                                  ref
                                      .read(inboxTopicProvider.notifier)
                                      .setTopic(value);
                                },
                              ),
                          ],
                        ),
                      if (signedIn) const PushPermissionNotice(),
                      if (actionError != null)
                        Text(
                          actionError!,
                          style: V2.text(12, color: V2.of(context).danger),
                        ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
              if (auth.isLoading)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (!signedIn)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: NotificationEmpty(
                    title: copy.signIn,
                    body: '',
                    action: TextButton(
                      onPressed: () => context.push(
                        authenticationLocation('login', '/notifications'),
                      ),
                      child: Text(copy.login),
                    ),
                  ),
                )
              else
                ...data.when(
                  loading: () => [
                    const SliverFillRemaining(
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (_, _) => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: NotificationEmpty(
                        title: copy.failed,
                        body: '',
                        error: true,
                        action: TextButton(
                          onPressed: refresh,
                          child: Text(copy.retry),
                        ),
                      ),
                    ),
                  ],
                  data: (page) {
                    if (page.items.isEmpty) {
                      return [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: NotificationEmpty(
                            title: unread ? copy.emptyUnread : copy.empty,
                            body: copy.emptyBody,
                          ),
                        ),
                      ];
                    }
                    final now = DateTime.now();
                    final multipleGroups =
                        page.items
                            .map(
                              (item) =>
                                  notificationDateGroup(item.createdAt, now),
                            )
                            .toSet()
                            .length >
                        1;
                    return [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.builder(
                          itemCount: page.items.length,
                          itemBuilder: (context, index) {
                            final item = page.items[index];
                            final group = notificationDateGroup(
                              item.createdAt,
                              now,
                            );
                            final header =
                                index == 0 ||
                                notificationDateGroup(
                                      page.items[index - 1].createdAt,
                                      now,
                                    ) !=
                                    group;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (multipleGroups && header)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 6,
                                      bottom: 7,
                                    ),
                                    child: Text(
                                      [
                                        copy.today,
                                        copy.yesterday,
                                        copy.earlier,
                                      ][group],
                                      style: V2.text(
                                        13,
                                        weight: FontWeight.w700,
                                        color: V2.of(context).ink,
                                      ),
                                    ),
                                  ),
                                NotificationRow(
                                  item: item,
                                  open: () =>
                                      context.push('/notifications/${item.id}'),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (page.more)
                        SliverToBoxAdapter(
                          child: Center(
                            child: page.loadingMore
                                ? const Padding(
                                    padding: EdgeInsets.all(20),
                                    child: CircularProgressIndicator(),
                                  )
                                : TextButton(
                                    key: const Key('notifications-more'),
                                    onPressed: () => ref
                                        .read(inboxProvider(unread).notifier)
                                        .loadMore(),
                                    child: Text(
                                      page.pageError
                                          ? copy.retry
                                          : copy.t('نمایش بیشتر', 'Load more'),
                                    ),
                                  ),
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    ];
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class NotificationHeader extends ConsumerWidget implements PreferredSizeWidget {
  const NotificationHeader({
    required this.back,
    this.markAll,
    this.marking = false,
    super.key,
  });
  final VoidCallback back;
  final VoidCallback? markAll;
  final bool marking;
  @override
  Size get preferredSize =>
      const Size.fromHeight(WorkflowHeader.standardHeight);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(unreadCountProvider);
    final copy = NotificationCopy.of(context);
    return WorkflowHeader(
      copy.title,
      onBack: back,
      backKey: const Key('notifications-back'),
      actions: [
        if (markAll != null)
          TextButton(
            onPressed: marking ? null : markAll,
            child: Text(
              copy.readAll,
              style: V2.text(
                11,
                color: V2.of(context).action,
                weight: FontWeight.w700,
              ),
            ),
          )
        else
          IconButton(
            tooltip: copy.refresh,
            onPressed: () => refreshNotifications(ref),
            icon: Badge(
              isLabelVisible: !count.hasError && (count.value ?? 0) > 0,
              label: Text(cartCount(count.value ?? 0)),
              child: const Icon(Icons.refresh_rounded, size: 22),
            ),
          ),
      ],
    );
  }
}

class PushPermissionNotice extends ConsumerWidget {
  const PushPermissionNotice({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(pushStatusProvider);
    final copy = NotificationCopy.of(context);
    if (status.isLoading) return const SizedBox.shrink();
    final data = status.value ?? {'configured': false};
    final registrationFailed = ref.watch(pushRegistrationProvider) == false;
    final appAllowed =
        ref.watch(appSettingsProvider).value?.notifications ?? true;
    if (!registrationFailed &&
        data['configured'] == true &&
        data['allowed'] == true &&
        data['channels'] == true &&
        appAllowed) {
      return const SizedBox.shrink();
    }
    final configured = data['configured'] == true;
    final denied = data['permissionDenied'] == true;
    return Container(
      key: const Key('push-permission-notice'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: V2.of(context).surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            Icons.notifications_none_outlined,
            size: 19,
            color: V2.of(context).muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              denied
                  ? '${copy.disabled} ${configured ? '' : copy.unavailable}'
                  : configured && !registrationFailed
                  ? copy.disabled
                  : copy.unavailable,
              style: V2.text(10.5, color: V2.of(context).muted),
            ),
          ),
          if (configured || denied)
            TextButton(
              onPressed: () async {
                if (denied && !configured) {
                  await pushChannel.invokeMethod<void>('settings');
                  return;
                }
                if (registrationFailed) {
                  ref.invalidate(pushStatusProvider);
                  return;
                }
                final settings = await ref.read(appSettingsProvider.future);
                if (!settings.notifications) {
                  await ref
                      .read(appSettingsProvider.notifier)
                      .save(settings.copyWith(notifications: true));
                }
                try {
                  if (data['allowed'] != true || data['channels'] == false) {
                    await pushChannel.invokeMethod<void>(
                      data['asked'] == true || data['channels'] == false
                          ? 'settings'
                          : 'requestPermission',
                    );
                  }
                } catch (_) {}
                ref.invalidate(pushStatusProvider);
              },
              child: Text(
                denied && !configured
                    ? copy.settings
                    : registrationFailed
                    ? copy.retry
                    : !appAllowed
                    ? copy.enable
                    : data['asked'] == true
                    ? copy.settings
                    : copy.enable,
                style: V2.text(10.5, color: V2.of(context).action),
              ),
            ),
        ],
      ),
    );
  }
}

class NotificationRow extends ConsumerWidget {
  const NotificationRow({required this.item, required this.open, super.key});
  final AppNotification item;
  final VoidCallback open;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pashto = Localizations.localeOf(context).languageCode == 'ps';
    final semantic = notificationSemantic(item, V2.of(context));
    return InkWell(
      onTap: open,
      key: Key('notification-${item.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: V2.of(context).panel,
          borderRadius: V2.cardRadius,
          border: Border.all(
            color: item.isRead
                ? V2.of(context).line
                : V2.of(context).action.withValues(alpha: .24),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: item.isRead ? V2.of(context).ice : V2.of(context).tint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(semantic.$1, color: semantic.$3, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (pashto &&
                      (item.titlePs.trim().isEmpty ||
                          item.messagePs.trim().isEmpty))
                    Text(
                      'د پیغام اصلي متن',
                      style: V2.text(11, color: V2.of(context).muted),
                    ),
                  Text(
                    pashto && item.titlePs.isNotEmpty
                        ? item.titlePs
                        : item.displayTitle,
                    style: V2.text(
                      12.5,
                      weight: item.isRead ? FontWeight.w500 : FontWeight.w700,
                      color: V2.of(context).ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    pashto && item.messagePs.isNotEmpty
                        ? item.messagePs
                        : item.displayMessage,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: V2.text(11.5, color: V2.of(context).muted),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    NotificationCopy.of(context).time(item.createdAt),
                    style: V2.text(9.5, color: V2.of(context).muted),
                  ),
                ],
              ),
            ),
            if (!item.isRead)
              const Padding(
                padding: EdgeInsetsDirectional.only(start: 9, top: 8),
                child: CircleAvatar(radius: 3.5, backgroundColor: V2.action),
              ),
          ],
        ),
      ),
    );
  }
}

(IconData, Color, Color) notificationSemantic(
  AppNotification item, [
  CustomerPalette palette = const CustomerPalette.light(),
]) {
  final event = item.eventStatus.isNotEmpty ? item.eventStatus : item.kind;
  if ({'DELIVERED', 'PRESCRIPTION_APPROVED'}.contains(event)) {
    return (
      Icons.check_rounded,
      palette.success.withValues(alpha: .12),
      palette.success,
    );
  }
  if ({
    'CANCELLED',
    'REJECTED',
    'PRESCRIPTION_REJECTED',
    'PRESCRIPTION_CANCELLED',
    'PRESCRIPTION_EXPIRED',
  }.contains(event)) {
    return (Icons.close_rounded, palette.ice, palette.danger);
  }
  if (event == 'CLARIFICATION_REQUESTED') {
    return (Icons.priority_high_rounded, palette.tint, palette.action);
  }
  return (
    item.supportId != null
        ? Icons.headset_mic_outlined
        : item.orderId != null
        ? StitchSymbols.localShipping
        : Icons.description_outlined,
    palette.ice,
    palette.muted,
  );
}

class NotificationEmpty extends StatelessWidget {
  const NotificationEmpty({
    required this.title,
    required this.body,
    this.action,
    this.error = false,
    super.key,
  });
  final String title, body;
  final Widget? action;
  final bool error;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 30),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(
            color: V2.of(context).surface,
            shape: BoxShape.circle,
          ),
          child: Icon(
            error ? StitchSymbols.error : Icons.notifications_none_outlined,
            size: 46,
            color: error ? V2.of(context).danger : V2.of(context).action,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: V2.text(
            19,
            weight: FontWeight.w700,
            color: V2.of(context).ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: V2.text(12.5, color: V2.of(context).muted),
        ),
        ?action,
        const SizedBox(height: 38),
      ],
    ),
  );
}
