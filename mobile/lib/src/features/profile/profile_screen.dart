import '../../core/customer_navigation.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../presentation/v2/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_settings.dart';
import '../../core/providers.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';
import '../cart/cart_components.dart' show CartColors;
import '../settings/settings_screen.dart';
import 'account_components.dart';
import 'account_copy.dart';
import 'account_data.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool signingOut = false;
  String? savedOwner;
  bool logoutFailed = false;

  GoRouter? _router;
  bool _accountVisible = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (identical(router, _router)) return;
    _router?.routerDelegate.removeListener(_routeChanged);
    _router = router;
    _accountVisible =
        router?.routeInformationProvider.value.uri.path == '/profile';
    router?.routerDelegate.addListener(_routeChanged);
  }

  void _routeChanged() {
    final visible =
        _router?.routeInformationProvider.value.uri.path == '/profile';
    if (visible && !_accountVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_accountVisible) return;
        final user = ref.read(authProvider).value;
        if (user != null) {
          for (final path in ['/orders/', '/prescriptions/']) {
            ref.invalidate(accountCountProvider((user.id, path)));
          }
        }
      });
    }
    _accountVisible = visible;
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_routeChanged);
    super.dispose();
  }

  void back() => context.canPop() ? context.pop() : context.go('/catalogue');

  Future<void> open(String route) async {
    final owner = ref.read(authProvider).value?.id;
    setState(() => savedOwner = null);
    final result = await context.push<bool>(route);
    if (!mounted) return;
    if (route == '/notifications') ref.invalidate(accountUnreadCountProvider);
    if (route == '/settings/profile' &&
        result == true &&
        owner != null &&
        ref.read(authProvider).value?.id == owner) {
      setState(() => savedOwner = owner);
    }
  }

  Future<void> logout() async {
    final copy = AccountCopy.of(context);
    final owner = ref.read(authProvider).value?.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(copy.signOut),
        content: Text(copy.confirmSignOut),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(copy.cancel),
          ),
          TextButton(
            key: const Key('account-confirm-signout'),
            style: TextButton.styleFrom(
              foregroundColor: CartColors.destructive,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(copy.signOut),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        owner == null ||
        ref.read(authProvider).value?.id != owner) {
      return;
    }
    setState(() {
      signingOut = true;
      logoutFailed = false;
      savedOwner = null;
    });
    try {
      await ref.read(authProvider.notifier).logout();
    } catch (_) {
      if (mounted) setState(() => logoutFailed = true);
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final copy = AccountCopy.of(context);
    final settings = ref.watch(appSettingsProvider);
    final version = ref.watch(accountVersionProvider);
    final unread = ref.watch(accountUnreadCountProvider);
    final user = auth.isLoading || auth.hasError ? null : auth.value;
    final language = settings.value?.languageCode ?? copy.language;
    AccountRow row(
      String key,
      IconData icon,
      String title,
      String body,
      String route, {
      int? count,
    }) => AccountRow(
      key: Key(key),
      icon: icon,
      title: title,
      subtitle: body,
      count: count,
      open: () => open(route),
    );
    return PopScope(
      canPop: !signingOut && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !signingOut) back();
      },
      child: Scaffold(
        backgroundColor: V2.surface,
        bottomNavigationBar: V2Navigation(
          destination: CustomerDestination.account,
          languageCode: Localizations.localeOf(context).languageCode,
        ),
        appBar: AccountHeader(back: back, enabled: !signingOut),
        body: SafeArea(
          top: false,
          child: auth.isLoading
              ? const Center(child: CircularProgressIndicator())
              : auth.hasError
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(copy.loadFailed, style: V2.text(13)),
                      TextButton(
                        onPressed: () => ref.invalidate(authProvider),
                        child: Text(copy.retry),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  children: [
                    if (user != null)
                      AccountSummary(
                        user: user,
                        open: () => open('/settings/profile'),
                      )
                    else
                      const AccountGuest(),
                    AnimatedSize(
                      duration: V2Motion.of(
                        context,
                        const Duration(milliseconds: 180),
                      ),
                      child: savedOwner != null && savedOwner == user?.id
                          ? Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                copy.saved,
                                style: V2.text(12, color: V2.success),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 10),
                    if (user != null) ...[
                      AccountShortcuts(userId: user.id, open: open),
                      const SizedBox(height: 12),
                      AccountGroup(
                        rows: [
                          row(
                            'account-personal',
                            StitchSymbols.person,
                            copy.t('معلومات شخصی', 'Personal information'),
                            copy.editSubtitle,
                            '/settings/profile',
                          ),
                          row(
                            'account-addresses',
                            StitchSymbols.locationOn,
                            copy.addresses,
                            copy.addressesBody,
                            '/addresses',
                          ),
                          AccountRow(
                            key: const Key('account-payment'),
                            icon: StitchSymbols.payments,
                            title: copy.t('شیوهٔ پرداخت', 'Payment method'),
                            subtitle: copy.t(
                              'پرداخت نقدی هنگام تحویل',
                              'Cash on delivery',
                            ),
                            open: () => showModalBottomSheet<void>(
                              context: context,
                              showDragHandle: true,
                              builder: (_) => SafeArea(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    24,
                                    4,
                                    24,
                                    24,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        StitchSymbols.payments,
                                        color: V2.action,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        copy.t(
                                          'پرداخت نقدی هنگام تحویل',
                                          'Cash on delivery',
                                        ),
                                        style: V2.text(
                                          18,
                                          color: V2.ink,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        copy.t(
                                          'مبلغ نهایی را پیش از ثبت سفارش می‌بینید و هنگام تحویل می‌پردازید.',
                                          'Review the final amount before placing your order and pay when it arrives.',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    AccountGroup(
                      rows: [
                        if (user != null)
                          row(
                            'account-notifications',
                            Icons.notifications_none_outlined,
                            copy.notifications,
                            copy.notificationsBody,
                            '/notifications',
                            count: !unread.isLoading && !unread.hasError
                                ? unread.value
                                : null,
                          ),
                        AccountRow(
                          key: const Key('account-language'),
                          icon: Icons.language_rounded,
                          title: copy.languageLabel,
                          subtitle: language == 'en' ? 'English' : 'دری',
                          open: () {
                            final current = settings.value;
                            if (current != null) {
                              SettingsScreen.selectLanguage(
                                context,
                                ref,
                                current,
                              );
                            }
                          },
                        ),
                        if (user != null)
                          row(
                            'account-security',
                            StitchSymbols.lock,
                            copy.t('امنیت و رمز عبور', 'Password and security'),
                            '',
                            '/settings/security',
                          ),
                        row(
                          'account-settings',
                          Icons.settings_outlined,
                          copy.t('تنظیمات دستگاه', 'Device preferences'),
                          copy.settingsBody,
                          '/settings',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AccountGroup(
                      rows: [
                        row(
                          'account-about',
                          Icons.info_outline,
                          copy.t('دربارهٔ درملتون', 'About Darmalton'),
                          copy.t('معلومات داروخانه', 'Pharmacy information'),
                          '/settings/about',
                        ),
                        row(
                          'account-privacy',
                          Icons.shield_outlined,
                          copy.t('حریم خصوصی', 'Privacy policy'),
                          '',
                          '/settings/privacy',
                        ),
                        row(
                          'account-terms',
                          Icons.gavel_outlined,
                          copy.t('شرایط استفاده', 'Terms of use'),
                          '',
                          '/settings/terms',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: V2.tint,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        key: const Key('account-support'),
                        leading: const Icon(
                          Icons.support_agent_rounded,
                          color: V2.action,
                          size: 29,
                        ),
                        title: Text(
                          copy.support,
                          style: V2.text(
                            15,
                            color: V2.ink,
                            weight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          copy.t(
                            'راهنمای سفارش‌ و نسخه',
                            'Help with orders and prescriptions',
                          ),
                          style: V2.text(12),
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_rounded,
                          color: V2.action,
                          size: 20,
                        ),
                        onTap: () => open('/settings/contact'),
                      ),
                    ),
                    if (user != null) ...[
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          key: const Key('account-signout'),
                          style: TextButton.styleFrom(
                            backgroundColor: CartColors.destructiveSurface,
                            foregroundColor: CartColors.destructive,
                            minimumSize: const Size(48, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: signingOut ? null : logout,
                          icon: signingOut
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.logout_rounded, size: 22),
                          label: Text(
                            copy.signOut,
                            style: V2.text(
                              13,
                              color: CartColors.destructive,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (logoutFailed)
                        Text(
                          copy.signOutFailed,
                          style: V2.text(12, color: CartColors.destructive),
                        ),
                    ],
                    if (!version.isLoading &&
                        !version.hasError &&
                        version.value?.isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      Text(
                        copy.version(version.value!),
                        textAlign: TextAlign.center,
                        style: V2.text(10.5, color: V2.muted),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
