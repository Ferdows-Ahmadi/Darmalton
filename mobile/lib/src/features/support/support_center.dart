import 'dart:async';
import '../../presentation/v2/stitch_symbols.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/auth_gate.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import '../prescription/prescription_picker.dart';
import '../prescription/private_document.dart';
import '../home/published_content.dart';

typedef Json = Map<String, dynamic>;
final _t = DariStrings.t;
final _channels = FutureProvider.autoDispose<Json>(
  (r) async =>
      (await r.watch(apiClientProvider).get<Json>('/support/channels/')).data!,
);
final _topics = {
  'prescription': (
    Icons.medication_outlined,
    'دوا و نسخه',
    'Medicine and prescriptions',
  ),
  'order': (
    StitchSymbols.localShipping,
    'سفارش و تحویل',
    'Orders and delivery',
  ),
  'payment': (StitchSymbols.payments, 'کمک در پرداخت', 'Payment help'),
  'return': (
    Icons.assignment_return_outlined,
    'بازگشت و شکایات',
    'Returns and feedback',
  ),
  'account': (Icons.person_outline, 'کمک در مورد حساب', 'Account help'),
  'availability': (
    Icons.inventory_2_outlined,
    'موجودی محصول',
    'Product availability',
  ),
  'delivery': (StitchSymbols.localShipping, 'مشکل تحویل', 'Delivery problem'),
  'complaint': (Icons.feedback_outlined, 'ثبت شکایت', 'Complaint'),
  'general': (Icons.help_outline, 'پرسش عمومی', 'General question'),
};

const _legacyTopics = ['prescription', 'order', 'payment', 'return'];

/// Older deployments accept only the original four conversation topics.
List<String> supportTopicsFor(Object? advertised) => [
  ..._legacyTopics,
  if (advertised is List)
    for (final key in _topics.keys)
      if (!_legacyTopics.contains(key) && advertised.contains(key)) key,
];

String supportTopicTitle(Object? topic) {
  final t = _topics[topic];
  return t == null ? _t('پشتیبانی', 'Support') : _t(t.$2, t.$3);
}

String _key() {
  final r = Random.secure(), a = List.generate(16, (_) => r.nextInt(256));
  a[6] = (a[6] & 15) | 64;
  a[8] = (a[8] & 63) | 128;
  final s = a.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

final _threadPage = FutureProvider.autoDispose.family<Json, (String, int)>((
  r,
  key,
) async {
  if (r.watch(authProvider).asData?.value?.id != key.$1) {
    throw StateError('Session changed');
  }
  return (await r
          .watch(apiClientProvider)
          .get<Json>('/support/conversations/', query: {'page': key.$2}))
      .data!;
});

class SupportCenter extends ConsumerStatefulWidget {
  const SupportCenter({super.key, this.initialThread, this.compose = false});
  final bool compose;
  final String? initialThread;
  @override
  ConsumerState<SupportCenter> createState() => _CenterState();
}

class _CenterState extends ConsumerState<SupportCenter> {
  int page = 1;
  Future<void> open(
    String topic, {
    String? id,
    List<String> options = _legacyTopics,
  }) async {
    var owner = ref.read(authProvider).asData?.value?.id;
    if (owner == null) {
      await context.push(authenticationLocation('login', '/settings/help'));
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => SupportChat(
          key: ValueKey(owner),
          topic: topic,
          thread: id,
          options: options,
          owner: owner,
        ),
      ),
    );
    if (mounted) ref.invalidate(_threadPage);
  }

  @override
  Widget build(BuildContext context) {
    final channels = ref.watch(_channels),
        owner = ref.watch(authProvider).asData?.value?.id;
    final initial = widget.initialThread;
    if (initial != null && owner != null) {
      return SupportChat(
        key: ValueKey('$owner-$initial'),
        topic: '',
        thread: initial,
        owner: owner,
      );
    }
    final accepting = channels.asData?.value['accepting_messages'] == true;
    final options = supportTopicsFor(channels.asData?.value['support_topics']);
    if (widget.compose && owner != null && accepting) {
      return SupportChat(
        key: ValueKey(owner),
        topic: 'order',
        owner: owner,
        options: options,
      );
    }
    final phone = channels.asData?.value['phone'] as String? ?? '';
    return Scaffold(
      appBar: WorkflowHeader(
        _t('پشتیبانی مشتریان', 'Customer support'),
        fallback: '/profile',
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(_channels);
          ref.invalidate(_threadPage);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 164,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/stitch/support.webp',
                      fit: BoxFit.cover,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xBB16191b)],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      bottom: 14,
                      start: 14,
                      end: 14,
                      child: Text(
                        _t(
                          'همیشه در کنار شما برای راهنمایی',
                          'Help from your pharmacy',
                        ),
                        style: V2.text(
                          19,
                          color: Colors.white,
                          weight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (ref
                    .watch(publishedPagesProvider)
                    .asData
                    ?.value
                    .where((item) => item.slug == 'contact')
                    .firstOrNull
                case final contact?)
              Card(
                child: ListTile(
                  title: Text(contact.displayTitle),
                  subtitle: Text(contact.displayBody),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t('تیم فارمسست‌های درملتون', 'Darmalton pharmacy team'),
                      style: V2.of(context).text(16, weight: FontWeight.bold),
                    ),
                    Text(
                      channels.isLoading
                          ? _t('در حال بررسی…', 'Checking availability…')
                          : accepting
                          ? _t(
                              'پیام بگذارید. پاسخ در همین گفت‌وگو می‌آید.',
                              'Leave a message. Your reply will appear here.',
                            )
                          : _t(
                              'دریافت پیام تازه فعلاً در دسترس نیست.',
                              'New conversations are currently unavailable.',
                            ),
                      textDirection: V2.readingDirection(context),
                      style: V2.of(context).text(12),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: accepting
                              ? () => open('prescription')
                              : null,
                          icon: const Icon(StitchSymbols.chat),
                          label: Text(_t('گفت‌وگو', 'Message')),
                        ),
                        if (RegExp(r'^\+?[0-9 ()-]{6,24}$').hasMatch(phone))
                          OutlinedButton.icon(
                            onPressed: () async {
                              if (!await launchUrl(
                                    Uri(scheme: 'tel', path: phone),
                                  ) &&
                                  context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(SnackBar(content: Text(phone)));
                              }
                            },
                            icon: const Icon(StitchSymbols.call),
                            label: Text(_t('تماس تلفنی', 'Call')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _t('انتخاب موضوع', 'Choose a topic'),
              style: V2.of(context).text(15, weight: FontWeight.bold),
            ),
            LayoutBuilder(
              builder: (context, box) => Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final topic in options)
                    SizedBox(
                      width: (box.maxWidth - 8) / 2,
                      child: OutlinedButton.icon(
                        onPressed: accepting
                            ? () => open(topic, options: options)
                            : null,
                        icon: Icon(_topics[topic]!.$1, size: 18),
                        label: Text(supportTopicTitle(topic)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _t('سوالات متداول', 'Frequently asked questions'),
              style: V2.of(context).text(15, weight: FontWeight.bold),
            ),
            Card(
              child: Column(
                children: [
                  for (final q in [
                    (
                      'چگونه سفارش را پیگیری کنم؟',
                      'How can I track my order?',
                      'در بخش سفارش‌ها، سفارش خود را باز کنید تا آخرین تغییر ثبت‌شده را ببینید.',
                      'Open your order in Orders to see its latest recorded status.',
                    ),
                    (
                      'نسخه را چگونه ارسال کنم؟',
                      'How do I send a prescription?',
                      'در بخش ارسال نسخه، عکس خوانا یا فایل PDF را انتخاب و برای بررسی ارسال کنید.',
                      'Choose a clear photo or PDF in Upload prescription and submit it for review.',
                    ),
                    (
                      'در مورد بازپرداخت چگونه بپرسم؟',
                      'How can I ask about a refund?',
                      'از بخش سفارش‌ها، رسید را باز کنید یا شماره سفارش را در پیام پشتیبانی بنویسید.',
                      'Open the order receipt or include its reference in a support message.',
                    ),
                  ])
                    ExpansionTile(
                      title: Text(
                        _t(q.$1, q.$2),
                        textDirection: V2.readingDirection(context),
                        style: V2.of(context).text(13),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            _t(q.$3, q.$4),
                            textDirection: V2.readingDirection(context),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _t('گفت‌وگوهای پشتیبانی', 'Support conversations'),
              style: V2.of(context).text(15, weight: FontWeight.bold),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.push('/settings/privacy?tab=support'),
                icon: const Icon(StitchSymbols.history, size: 18),
                label: Text(_t('تاریخچه پشتیبانی', 'Support history')),
              ),
            ),
            if (owner == null)
              TextButton(
                onPressed: () => open('order'),
                child: Text(
                  _t(
                    'ورود برای دیدن گفت‌وگوها',
                    'Sign in to see conversations',
                  ),
                ),
              )
            else
              ref
                  .watch(_threadPage((owner, page)))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => TextButton(
                      onPressed: () => ref.invalidate(_threadPage),
                      child: Text(_t('تلاش مجدد', 'Try again')),
                    ),
                    data: (data) {
                      final list = (data['results'] as List).cast<Json>();
                      return Column(
                        children: [
                          if (list.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _t(
                                  'هنوز گفت‌وگویی ندارید.',
                                  'You have no conversations yet.',
                                ),
                              ),
                            ),
                          for (final x in list)
                            Card(
                              child: ListTile(
                                title: Text(supportTopicTitle(x['topic'])),
                                subtitle: Text(
                                  x['closed'] == true
                                      ? _t('حل‌شده', 'Closed')
                                      : _t('فعال', 'Active'),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => open(x['topic'], id: x['id']),
                              ),
                            ),
                          Wrap(
                            children: [
                              if (page > 1)
                                TextButton(
                                  onPressed: () => setState(() => page--),
                                  child: Text(_t('قبلی', 'Previous')),
                                ),
                              if (data['next'] != null)
                                TextButton(
                                  onPressed: () => setState(() => page++),
                                  child: Text(_t('بعدی', 'Next')),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}

class SupportHistoryScreen extends ConsumerStatefulWidget {
  const SupportHistoryScreen({
    super.key,
    required this.privacyNotice,
    required this.showPrivacyFirst,
  });

  final String privacyNotice;
  final bool showPrivacyFirst;

  @override
  ConsumerState<SupportHistoryScreen> createState() => _SupportHistoryState();
}

class _SupportHistoryState extends ConsumerState<SupportHistoryScreen> {
  late bool privacy = widget.showPrivacyFirst;
  bool? closed;
  int page = 1;

  Widget section({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: selected ? V2.action : V2.of(context).panel,
          foregroundColor: selected ? Colors.white : V2.of(context).ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(authProvider).asData?.value?.id;
    return Scaffold(
      backgroundColor: V2.of(context).surface,
      appBar: WorkflowHeader(
        _t('تاریخچه پشتیبانی و حریم خصوصی', 'Support history and privacy'),
        fallback: '/profile',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: V2.of(context).panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: V2.of(context).line),
            ),
            child: Row(
              children: [
                section(
                  label: _t('گفت‌وگوهای پشتیبانی', 'Support conversations'),
                  selected: !privacy,
                  onTap: () => setState(() => privacy = false),
                ),
                section(
                  label: _t('حریم خصوصی و داده‌ها', 'Privacy and data'),
                  selected: privacy,
                  onTap: () => setState(() => privacy = true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (privacy)
            for (final paragraph in widget.privacyNotice.split('\n\n'))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: V2.of(context).panel,
                    border: Border.all(color: V2.of(context).line),
                    borderRadius: V2.cardRadius,
                  ),
                  child: Text(paragraph, style: V2.of(context).text(14)),
                ),
              )
          else ...[
            if (owner == null)
              TextButton(
                onPressed: () => context.push(
                  authenticationLocation(
                    'login',
                    '/settings/privacy?tab=support',
                  ),
                ),
                child: Text(
                  _t(
                    'ورود برای دیدن گفت‌وگوها',
                    'Sign in to see conversations',
                  ),
                ),
              )
            else
              ref
                  .watch(_threadPage((owner, page)))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => TextButton(
                      onPressed: () =>
                          ref.invalidate(_threadPage((owner, page))),
                      child: Text(_t('تلاش مجدد', 'Try again')),
                    ),
                    data: (data) {
                      final threads = (data['results'] as List).cast<Json>();
                      final filtered = threads
                          .where(
                            (thread) =>
                                closed == null || thread['closed'] == closed,
                          )
                          .toList();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final filter in [false, true])
                                FilterChip(
                                  selected: closed == filter,
                                  showCheckmark: false,
                                  label: Text(
                                    filter
                                        ? _t('حل‌شده', 'Resolved')
                                        : _t('فعال', 'Active'),
                                  ),
                                  onSelected: (selected) => setState(
                                    () => closed = selected ? filter : null,
                                  ),
                                  side: BorderSide(color: V2.of(context).line),
                                  backgroundColor: V2.of(context).panel,
                                  selectedColor: V2.of(context).tint,
                                  shape: const StadiumBorder(),
                                ),
                            ],
                          ),
                          if (filtered.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                _t(
                                  'در این صفحه گفت‌وگویی نیست.',
                                  'No conversations on this page.',
                                ),
                                textDirection: V2.readingDirection(context),
                                style: V2.of(context).text(13),
                              ),
                            ),
                          for (final thread in filtered)
                            _HistoryConversation(
                              thread: thread,
                              onOpen: () async {
                                await context.push(
                                  Uri(
                                    path: '/settings/help',
                                    queryParameters: {
                                      'conversation': thread['id'] as String,
                                    },
                                  ).toString(),
                                );
                                if (mounted) {
                                  ref.invalidate(_threadPage((owner, page)));
                                }
                              },
                            ),
                          Wrap(
                            children: [
                              if (page > 1)
                                TextButton(
                                  onPressed: () => setState(() => page--),
                                  child: Text(_t('قبلی', 'Previous')),
                                ),
                              if (data['next'] != null)
                                TextButton(
                                  onPressed: () => setState(() => page++),
                                  child: Text(_t('بعدی', 'Next')),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: () => context.push('/settings/help'),
              style: FilledButton.styleFrom(
                backgroundColor: V2.action,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(StitchSymbols.chat, size: 18),
              label: Text(_t('شروع گفت‌وگوی جدید', 'Start a new conversation')),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryConversation extends StatelessWidget {
  const _HistoryConversation({required this.thread, required this.onOpen});

  final Json thread;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final resolved = thread['closed'] == true;
    final updated = DateTime.tryParse(
      thread['updated_at'] as String? ?? '',
    )?.toLocal();
    return Card(
      color: V2.of(context).panel,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: V2.cardRadius,
        side: BorderSide(
          color: resolved
              ? V2.of(context).line
              : V2.of(context).action.withValues(alpha: .42),
        ),
      ),
      child: ListTile(
        onTap: onOpen,
        minVerticalPadding: 12,
        title: Text(
          supportTopicTitle(thread['topic']),
          style: V2.of(context).text(14, weight: FontWeight.bold),
        ),
        subtitle: updated == null
            ? null
            : Text(
                MaterialLocalizations.of(context).formatShortDate(updated),
                style: V2.text(11, color: V2.of(context).muted),
              ),
        trailing: DecoratedBox(
          decoration: BoxDecoration(
            color: resolved ? V2.of(context).ice : V2.of(context).tint,
            borderRadius: BorderRadius.circular(40),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            child: Text(
              resolved ? _t('حل‌شده', 'Resolved') : _t('فعال', 'Active'),
              style: V2.text(
                11,
                color: resolved
                    ? V2.of(context).success
                    : V2.of(context).deepTintInk,
                weight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SupportChat extends ConsumerStatefulWidget {
  const SupportChat({
    super.key,
    required this.owner,
    required this.topic,
    this.thread,
    this.options = _legacyTopics,
  });
  final String owner, topic;
  final List<String> options;
  final String? thread;
  @override
  ConsumerState<SupportChat> createState() => _ChatState();
}

class _ChatState extends ConsumerState<SupportChat> {
  late String selectedTopic = widget.topic;
  final editor = TextEditingController();
  String? thread, notice;
  String requestKey = _key();
  String? fingerprint;
  List<Json> messages = [];
  PrescriptionDocument? file;
  bool busy = false, loading = false, closed = false, more = false;
  int page = 1;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    thread = widget.thread;
    refresh();
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!busy &&
          !loading &&
          page == 1 &&
          ModalRoute.of(context)?.isCurrent == true) {
        refresh(silent: true);
      }
    });
  }

  bool get valid =>
      mounted && ref.read(authProvider).asData?.value?.id == widget.owner;
  Future<void> refresh({bool older = false, bool silent = false}) async {
    if (thread == null || loading || !valid) return;
    final api = ref.read(apiClientProvider), p = older ? page + 1 : 1;
    if (!silent) setState(() => loading = true);
    try {
      final responses = await Future.wait([
        api.get<Json>('/support/conversations/$thread/'),
        api.get<Json>(
          '/support/conversations/$thread/messages/',
          query: {'page': p},
        ),
      ]);
      if (!valid) return;
      final data = responses.last.data!,
          m = (data['results'] as List).cast<Json>();
      setState(() {
        closed = responses.first.data!['closed'] == true;
        page = p;
        messages = older
            ? {
                for (final e in [...messages, ...m]) e['id']: e,
              }.values.toList()
            : m;
        more = data['next'] != null;
        notice = null;
      });
    } catch (_) {
      if (valid) {
        setState(
          () => notice = _t(
            'دریافت پیام‌ها ممکن نشد.',
            'Could not load messages.',
          ),
        );
      }
    } finally {
      if (valid) setState(() => loading = false);
    }
  }

  Future<void> attach() async {
    try {
      final picked = await ref
          .read(prescriptionPickerProvider)
          .pick(PrescriptionPickSource.file);
      if (valid && picked != null) setState(() => file = picked);
    } catch (_) {
      if (valid) {
        setState(
          () => notice = _t(
            'عکس یا PDF تا ۱۰ مگابایت انتخاب کنید.',
            'Choose an image or PDF up to 10 MB.',
          ),
        );
      }
    }
  }

  Future<void> send() async {
    final body = editor.text.trim(), f = file;
    if (busy || !valid || closed || (body.isEmpty && f == null)) return;
    final mark = '$thread|$body|${f?.path}';
    if (mark != fingerprint) {
      requestKey = _key();
      fingerprint = mark;
    }
    setState(() => busy = true);
    try {
      final api = ref.read(apiClientProvider);
      final data = {
        'body': body,
        'client_id': requestKey,
        if (thread == null) 'topic': selectedTopic,
      };
      final path = thread == null
          ? '/support/conversations/'
          : '/support/conversations/$thread/messages/';
      final res = f == null
          ? await api.post<Json>(path, data: data)
          : await api.postFile<Json>(
              path,
              filePath: f.path,
              filename: f.name,
              fields: data,
            );
      if (!valid) return;
      thread ??= res.data!['id'] as String;
      editor.clear();
      setState(() {
        file = null;
        notice = null;
      });
      await f?.deleteIfTemporary();
      await refresh();
    } catch (_) {
      if (valid) {
        setState(
          () => notice = _t(
            'پیام فرستاده نشد. دوباره تلاش کنید.',
            'Message could not be sent. Please retry.',
          ),
        );
      }
    } finally {
      if (valid) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    editor.dispose();
    file?.deleteIfTemporary();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(authProvider).asData?.value?.id;
    return Scaffold(
      appBar: WorkflowHeader(
        _t('پشتیبانی و مشاوره درملتون', 'Darmalton support'),
        onBack: () => Navigator.maybePop(context),
        actions: [
          IconButton(
            onPressed: loading ? null : () => refresh(),
            icon: const Icon(StitchSymbols.refresh),
            tooltip: _t('تازه‌سازی', 'Refresh'),
          ),
        ],
      ),
      body: owner != widget.owner
          ? const SizedBox.shrink()
          : SafeArea(
              child: Column(
                children: [
                  if (thread == null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: selectedTopic,
                        items: [
                          for (final key in widget.options)
                            DropdownMenuItem(
                              value: key,
                              child: Text(supportTopicTitle(key)),
                            ),
                        ],
                        onChanged: (key) {
                          if (key != null) setState(() => selectedTopic = key);
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: V2.of(context).panel,
                        border: Border.all(color: V2.of(context).line),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          _t(
                            'پیام‌ها و پیوست‌های شما فقط به کارکنان مجاز نشان داده می‌شود.',
                            'Only authorized pharmacy staff can see your messages and attachments.',
                          ),
                          textAlign: TextAlign.center,
                          textDirection: V2.readingDirection(context),
                          style: V2.text(11, color: V2.of(context).muted),
                        ),
                      ),
                    ),
                  ),
                  if (loading) const LinearProgressIndicator(),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ListView.builder(
                        reverse: true,
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length + (more ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (i == messages.length) {
                            return TextButton(
                              onPressed: loading
                                  ? null
                                  : () => refresh(older: true),
                              child: Text(
                                _t('پیام‌های قبلی', 'Earlier messages'),
                              ),
                            );
                          }
                          final m = messages[i],
                              staff = m['from_staff'] == true;
                          final sent = DateTime.tryParse(
                            m['created_at'] as String? ?? '',
                          )?.toLocal();
                          return Align(
                            alignment: staff
                                ? AlignmentDirectional.centerStart
                                : AlignmentDirectional.centerEnd,
                            child: Column(
                              crossAxisAlignment: staff
                                  ? CrossAxisAlignment.start
                                  : CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.sizeOf(context).width * .76,
                                  ),
                                  decoration: BoxDecoration(
                                    color: staff
                                        ? V2.of(context).panel
                                        : V2.action,
                                    borderRadius: BorderRadius.circular(14),
                                    border: staff
                                        ? Border.all(color: V2.of(context).line)
                                        : null,
                                  ),
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if ((m['body'] as String).isNotEmpty)
                                        SelectableText(
                                          m['body'],
                                          style: V2.text(
                                            13,
                                            color: staff
                                                ? V2.of(context).ink
                                                : Colors.white,
                                          ),
                                        ),
                                      if (m['mime'] != '')
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            foregroundColor: staff
                                                ? V2.of(context).action
                                                : Colors.white,
                                          ),
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => PrivateDocumentView(
                                                owner: widget.owner,
                                                load: () => ref
                                                    .read(apiClientProvider)
                                                    .privateDocument(
                                                      '/support/conversations/$thread/attachments/${m['id']}/',
                                                    ),
                                              ),
                                            ),
                                          ),
                                          icon: const Icon(
                                            StitchSymbols.attachFile,
                                          ),
                                          label: Text(
                                            _t('دیدن پیوست', 'View attachment'),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (sent != null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Text(
                                      MaterialLocalizations.of(
                                        context,
                                      ).formatTimeOfDay(
                                        TimeOfDay.fromDateTime(sent),
                                      ),
                                      style: V2.text(
                                        10,
                                        color: V2.of(context).muted,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (notice != null)
                    Text(
                      notice!,
                      style: V2.text(12, color: V2.of(context).danger),
                    ),
                  if (closed)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _t(
                          'این گفت‌وگو بسته شده است.',
                          'This conversation is closed.',
                        ),
                      ),
                    )
                  else ...[
                    if (file != null)
                      InputChip(
                        label: Text(file!.name),
                        onDeleted: busy
                            ? null
                            : () => setState(() => file = null),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: busy ? null : attach,
                            icon: const Icon(StitchSymbols.attachFile),
                            tooltip: _t('افزودن پیوست', 'Attach file'),
                          ),
                          Expanded(
                            child: TextField(
                              controller: editor,
                              enabled: !busy,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 3000,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: _t(
                                  'پیام خود را بنویسید…',
                                  'Write a message…',
                                ),
                              ),
                            ),
                          ),
                          IconButton.filled(
                            onPressed: busy ? null : send,
                            icon: const Icon(StitchSymbols.send),
                            tooltip: _t('ارسال', 'Send'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
