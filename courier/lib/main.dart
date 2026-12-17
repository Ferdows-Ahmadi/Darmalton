import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'controller.dart';
import 'delivery.dart';
import 'finances.dart';
import 'home_back.dart';
import 'kit.dart';
import 'models.dart';
import 'network.dart';
import 'pashto_controls.dart';
import 'route.dart';
import 'strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dispatch = Dispatch(CourierApi(RouteBridge()));
  await dispatch.restoreLanguage();
  unawaited(dispatch.restoreSession());
  runApp(
    ProviderScope(
      overrides: [dispatchProvider.overrideWith((ref) => dispatch)],
      child: const Courier(),
    ),
  );
}

class Courier extends ConsumerStatefulWidget {
  const Courier({super.key});
  @override
  ConsumerState<Courier> createState() => _CourierState();
}

class _CourierState extends ConsumerState<Courier> {
  final navigator = GlobalKey<NavigatorState>();
  final messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(dispatchProvider.select((c) => c.lang));
    return AndroidHomeBack(
      navigator: navigator,
      messenger: messenger,
      atHome: () => !ref.read(dispatchProvider).backable,
      goHome: () => ref.read(dispatchProvider).tab(0),
      prompt: lang.t(
        'Press Back again to close the app.',
        'برای خروج، دکمه برگشت را دوباره فشار دهید.',
        'د وتلو لپاره د شاتګ تڼۍ بیا کېکاږئ.',
      ),
      child: MaterialApp(
        navigatorKey: navigator,
        scaffoldMessengerKey: messenger,
        onNavigationNotification: AndroidHomeBack.enabled
            ? AndroidHomeBack.handleNavigation
            : null,
        title: 'Darmalton Courier',
        debugShowCheckedModeBanner: false,
        theme: const CourierStyle(false).theme,
        darkTheme: const CourierStyle(true).theme,
        themeMode: ref.watch(dispatchProvider.select((c) => c.theme)),
        locale: lang.locale,
        supportedLocales: [
          for (final language in Language.values) language.locale,
        ],
        localizationsDelegates: const [
          PashtoControlsDelegate(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const Shell(),
      ),
    );
  }
}

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      ref.read(dispatchProvider).lifecycle(state == AppLifecycleState.resumed);
  @override
  Widget build(BuildContext context) {
    final ui = CourierStyle.of(context);
    final c = ref.watch(dispatchProvider), l = c.lang, job = c.focus;
    final labels = [l.deliveries, l.map, l.finances, l.profile];
    const icons = [
      Icons.local_shipping_outlined,
      Icons.map_outlined,
      Icons.account_balance_wallet_outlined,
      Icons.person_outline_rounded,
    ];
    if (c.board == null) {
      return Directionality(
        textDirection: l.direction,
        child: c.restoring ? _Restoring(c) : SignIn(c),
      );
    }
    final detail = job != null || c.history;
    final title = job != null
        ? job.number
        : c.history
        ? l.history
        : labels[c.section];
    return PopScope(
      canPop: !c.backable,
      onPopInvokedWithResult: (p, _) {
        if (!p) c.back();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: ui.canvas,
          surfaceTintColor: Colors.transparent,
          leading: detail
              ? BackButton(onPressed: c.back)
              : Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16),
                  child: CircleAvatar(
                    backgroundColor: ui.action,
                    foregroundColor: ui.canvas,
                    child: const Icon(Icons.local_shipping_rounded, size: 22),
                  ),
                ),
          title: Text(title, style: ui.bold.copyWith(fontSize: 21)),
          actions: [
            if (c.unread > 0)
              IconButton(
                tooltip: l.t('Updates', 'تازه‌ها', 'تازه خبرونه'),
                icon: Badge.count(
                  count: c.unread,
                  child: const Icon(Icons.notifications_none_rounded),
                ),
                onPressed: () => c.tab(3),
              ),
            IconButton(
              tooltip: l.retry,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: c.busy ? null : c.retry,
            ),
            const SizedBox(width: 5),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: c.section,
          onDestinationSelected: c.tab,
          destinations: [
            for (int i = 0; i < 4; i++)
              NavigationDestination(
                icon: Icon(icons[i]),
                selectedIcon: Icon(icons[i], color: ui.action),
                label: labels[i],
              ),
          ],
        ),
        body: Directionality(
          textDirection: l.direction,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  children: [
                    SizedBox(
                      height: 2,
                      child: c.busy ? const LinearProgressIndicator() : null,
                    ),
                    if (c.fault != null || c.change)
                      Material(
                        color: ui.soft,
                        child: ListTile(
                          title: Text(
                            c.pending != null
                                ? '${l.move(c.pending!.move)} · ${c.pending!.job.number}\n${l.error(Fault.retry)}'
                                : c.fault != null
                                ? l.error(c.fault!)
                                : l.change,
                            style: ui.type.copyWith(fontSize: 14),
                          ),
                          trailing: c.fault != null
                              ? TextButton(
                                  onPressed: c.busy ? null : c.retry,
                                  child: Text(l.retry),
                                )
                              : IconButton(
                                  onPressed: c.dismiss,
                                  icon: const Icon(Icons.close),
                                ),
                        ),
                      ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: c.retry,
                        child: ListView(
                          key: ValueKey((
                            c.section,
                            c.history,
                            c.page,
                            c.selected,
                          )),
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                          children: job != null
                              ? detailWidgets(context, c, job)
                              : c.history
                              ? historyWidgets(context, c)
                              : switch (c.section) {
                                  0 => assignments(context, c),
                                  1 => mapWidgets(context, c),
                                  2 => financeWidgets(context, c),
                                  _ => profile(context, c),
                                },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Restoring extends StatelessWidget {
  const _Restoring(this.c);
  final Dispatch c;

  @override
  Widget build(BuildContext context) {
    final l = c.lang;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.local_shipping_outlined, size: 48),
                gap,
                Text('Darmalton Courier', style: CourierStyle.of(context).bold),
                space,
                if (c.busy) ...[
                  const CircularProgressIndicator(),
                  space,
                  Text(
                    l.t(
                      'Checking your session…',
                      'در حال بررسی حساب شما…',
                      'ستاسې حساب کتل کېږي…',
                    ),
                  ),
                ] else ...[
                  Text(
                    l.error(c.fault ?? Fault.offline),
                    textAlign: TextAlign.center,
                  ),
                  space,
                  FilledButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: Text(l.retry),
                    onPressed: c.restoreSession,
                  ),
                  TextButton(
                    onPressed: () => c.logout(),
                    child: Text(l.t('Sign out', 'خروج', 'وتل')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SignIn extends StatefulWidget {
  const SignIn(this.c, {super.key});
  final Dispatch c;
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final email = TextEditingController(),
      password = TextEditingController(),
      code = TextEditingController();
  bool hidden = true;
  bool connected = false;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  void login() {
    final c = widget.c;
    if (c.busy) return;
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      c.report(Fault.login);
      return;
    }
    FocusScope.of(context).unfocus();
    connected = false;
    c.login(email.text, password.text, code.text);
    password.clear();
    code.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ui = CourierStyle.of(context);
    final c = widget.c, l = c.lang;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 35,
                      backgroundColor: ui.action,
                      foregroundColor: ui.canvas,
                      child: const Icon(Icons.local_shipping_rounded, size: 36),
                    ),
                  ),
                  gap,
                  Text(
                    'Darmalton Courier',
                    textAlign: TextAlign.center,
                    style: ui.bold.copyWith(fontSize: 27),
                  ),
                  Text(
                    l.t(
                      'Authorized couriers only',
                      'ویژه پیک‌های مجاز',
                      'یوازې مجاز سپارونکي',
                    ),
                    style: ui.mutedType,
                    textAlign: TextAlign.center,
                  ),
                  space,
                  languagePicker(c),
                  space,
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.mail_outline),
                      labelText: l.t('Email', 'ایمیل', 'برېښنالیک'),
                    ),
                  ),
                  gap,
                  TextField(
                    controller: password,
                    obscureText: hidden,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      labelText: l.t('Password', 'رمز عبور', 'پټنوم'),
                      suffixIcon: IconButton(
                        tooltip: l.t(
                          'Password visibility',
                          'نمایش رمز',
                          'پټنوم ښودل',
                        ),
                        onPressed: () => setState(() => hidden = !hidden),
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  gap,
                  TextField(
                    controller: code,
                    obscureText: true,
                    keyboardType: TextInputType.visiblePassword,
                    enableSuggestions: false,
                    autocorrect: false,
                    textDirection: TextDirection.ltr,
                    onSubmitted: (_) => login(),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.shield_outlined),
                      labelText: l.t(
                        'Verification code, if required',
                        'کود تأیید در صورت نیاز',
                        'د اړتیا په صورت کې د تایید کوډ',
                      ),
                    ),
                  ),
                  space,
                  if (c.fault != null) ...[
                    ui.note(
                      Icons.info_outline,
                      l.error(c.fault!),
                      color: ui.action,
                    ),
                    gap,
                  ],
                  FilledButton(
                    onPressed: c.busy ? null : login,
                    child: c.busy
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(),
                          )
                        : Text(l.signIn),
                  ),
                  TextButton.icon(
                    icon: Icon(
                      connected && c.fault == null
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_outlined,
                    ),
                    label: Text(
                      connected && c.fault == null
                          ? l.t(
                              'Connected to Darmalton',
                              'به درملتون وصل شد',
                              'درملتون سره وصل شو',
                            )
                          : l.t(
                              'Check connection',
                              'بررسی اتصال',
                              'اتصال وازمویئ',
                            ),
                    ),
                    onPressed: c.busy
                        ? null
                        : () async {
                            setState(() => connected = false);
                            await c.checkConnection();
                            if (mounted && c.fault == null) {
                              setState(() => connected = true);
                            }
                          },
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.lock_reset),
                    label: Text(
                      l.t(
                        'Activate or recover access',
                        'فعال‌سازی یا بازیابی دسترسی',
                        'لاسرسی فعال یا بېرته واخلئ',
                      ),
                    ),
                    onPressed: c.busy
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(
                                l.t(
                                  'Courier access',
                                  'دسترسی پیک',
                                  'د رسوونکي لاسرسی',
                                ),
                              ),
                              content: Text(
                                l.t(
                                  'Ask your administrator for a personal, one-use invitation. Open staff sign-in, choose Activate or recover access, then set your password and authenticator. Return here to sign in.',
                                  'از مدیر خود دعوت‌نامه یک‌بارمصرف بخواهید. در صفحه ورود کارمندان، فعال‌سازی یا بازیابی دسترسی را انتخاب کنید. پس از تعیین رمز عبور و تنظیم برنامه تأیید هویت، از این‌جا وارد شوید.',
                                  'له مدیر څخه شخصي یوځل کارېدونکې بلنه وغواړئ. د کارکوونکو د ننوتلو پاڼه پرانیزئ او د لاسرسي فعالول یا بېرته ترلاسه کول وټاکئ. پټنوم او د تایید اپلیکیشن تنظیم کړئ او بیا دلته ننوځئ.',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: Text(l.t('Close', 'بستن', 'تړل')),
                                ),
                                FilledButton(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    external(
                                      c,
                                      Uri.https(
                                        'darmalton.com',
                                        '/staff/login',
                                      ),
                                    );
                                  },
                                  child: Text(
                                    l.t(
                                      'Open staff sign-in',
                                      'ورود کارمندان',
                                      'د کارکوونکو ننوتل',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

List<Widget> profile(BuildContext context, Dispatch c) {
  final ui = CourierStyle.of(context);
  final actor = c.board!.courier, l = c.lang;
  return [
    ui.panel([
      Icon(Icons.account_circle_outlined, size: 54, color: ui.action),
      gap,
      Text(
        actor.name.isEmpty ? 'Darmalton Courier' : actor.name,
        textAlign: TextAlign.center,
        style: ui.bold,
      ),
      Text(actor.office, style: ui.mutedType, textAlign: TextAlign.center),
      const Divider(),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(
          l.t('Available for deliveries', 'آماده تحویلی', 'سپارنې ته چمتو'),
        ),
        value: actor.available,
        onChanged: c.blocked ? null : c.toggle,
      ),
    ]),
    space,
    languagePicker(c),
    space,
    ui.panel([
      ui.headed(l.t('Appearance', 'نمای برنامه', 'بڼه')),
      Wrap(
        spacing: 8,
        children: [
          for (final mode in ThemeMode.values)
            ChoiceChip(
              label: Text(switch (mode) {
                ThemeMode.system => l.t('System', 'سیستم', 'سیستم'),
                ThemeMode.light => l.t('Light', 'روشن', 'روښانه'),
                ThemeMode.dark => l.t('Dark', 'تاریک', 'تیاره'),
              }),
              selected: mode == c.theme,
              onSelected: (_) => c.chooseTheme(mode),
            ),
        ],
      ),
    ]),
    space,
    ui.panel([
      ui.headed(
        l.t('Alerts', 'اعلان‌ها', 'خبرتیاوې'),
        action: ui.chip('${c.unread}'),
      ),
      gap,
      ui.note(
        Icons.notifications_outlined,
        l.t(
          'Assignments, changes and cash reviews appear while this app is open.',
          'تغییرات تحویلی و تصفیه هنگام باز بودن برنامه دیده می‌شود.',
          'د اپلیکیشن د پرانیستلو پر مهال د سپارنو او تصفیې بدلونونه ښکاري.',
        ),
      ),
      gap,
      OutlinedButton(
        onPressed: c.busy ? null : c.notifications,
        child: Text(
          l.t('Allow alerts', 'فعال‌سازی اعلان‌ها', 'خبرتیاوې فعالې کړئ'),
        ),
      ),
      OutlinedButton.icon(
        onPressed: c.blocked ? null : c.loadUpdates,
        icon: const Icon(Icons.history_rounded),
        label: Text(
          l.t('Recent updates', 'تازه‌ترین تغییرات', 'وروستي بدلونونه'),
        ),
      ),
      if (c.updates case final records?) ...[
        if (records.isEmpty)
          Text(
            l.t('No recent changes', 'تغییر تازه‌ای نیست', 'نوي بدلونونه نشته'),
          ),
        for (final item in records)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(switch (item.action) {
              'ASSIGN' => l.t('Assignment', 'واگذاری تحویلی', 'د سپارنې دنده'),
              'SETTLE' => l.t('Cash received', 'دریافت پول', 'پیسې ترلاسه شوې'),
              'REJECT_HANDOVER' => l.t(
                'Review cash handover',
                'بررسی تسلیمی پول',
                'د پیسو سپارنه وڅېړئ',
              ),
              _ => l.status('CANCELLED'),
            }),
            subtitle: Text(
              '${item.number} · ${dayOf(item.date)} ${item.date.toIso8601String().substring(11, 16)}',
              textDirection: TextDirection.ltr,
            ),
          ),
      ],
    ]),
    space,
    ui.note(Icons.gps_fixed, l.gpsHint),
    space,
    if (c.pending != null) ...[
      ui.note(Icons.warning_amber, l.error(Fault.retry), color: ui.action),
      gap,
    ],
    OutlinedButton.icon(
      onPressed: () => c.logout(),
      icon: const Icon(Icons.logout),
      label: Text(l.t('Sign out', 'خروج', 'وتل')),
    ),
  ];
}
