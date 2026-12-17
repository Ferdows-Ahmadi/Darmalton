import '../../presentation/v2/tokens.dart';
import 'package:flutter/material.dart' hide Text;
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system.dart';
import '../../core/api_client.dart';
import '../../core/form_validation.dart';
import '../auth/auth_copy.dart';
import '../../core/localized_text.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';

class SecuritySettingsScreen extends ConsumerStatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  ConsumerState<SecuritySettingsScreen> createState() =>
      _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState
    extends ConsumerState<SecuritySettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  final _newEmail = TextEditingController(),
      _emailPassword = TextEditingController();
  bool _mailBusy = false;
  bool _saving = false;
  final _errors = <String, String>{};

  @override
  void dispose() {
    _newEmail.dispose();
    _emailPassword.dispose();
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (!validateAndReveal(_formKey.currentState!)) return;
    final owner = ref.read(authProvider).value?.id;
    setState(() => _saving = true);
    try {
      await ref
          .read(authProvider.notifier)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
          );
      if (!mounted || ref.read(authProvider).value?.id != owner) return;
      _current.clear();
      _next.clear();
      _confirm.clear();
      final router = GoRouter.of(context);
      final messenger = ScaffoldMessenger.of(context);
      final message = DariStrings.t(
        'رمز عبور تغییر کرد. دوباره وارد حساب خود شوید.',
        'Password changed. Please sign in again.',
      );
      await ref.read(authProvider.notifier).sessionExpired();
      router.go('/login');
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      final copy = AuthCopy.of(context);
      final fields = {
        for (final field in ['current_password', 'new_password'])
          if (copy.fieldError(error, field) case final String message)
            field: message,
      };
      if (fields.isEmpty) {
        _showFailure(error);
      } else {
        setState(() => _errors.addAll(fields));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) validateAndReveal(_formKey.currentState!);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showFailure(Object error) {
    final message = error is ApiException && error.statusCode == 429
        ? DariStrings.rateLimit()
        : DariStrings.t(
            'تغییر ذخیره نشد. معلومات حساب را بررسی و دوباره کوشش کنید.',
            'Could not save this change. Check your account details and try again.',
          );
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _changeEmail() async {
    if (_mailBusy) return;
    final c = AuthCopy.of(context);
    if (!RegExp(
          r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
        ).hasMatch(_newEmail.text.trim()) ||
        _emailPassword.text.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(c.invalidFields)));
      return;
    }
    setState(() => _mailBusy = true);
    try {
      await ref
          .read(apiClientProvider)
          .post<void>(
            '/auth/me/change-email/',
            data: {
              'email': _newEmail.text.trim(),
              'current_password': _emailPassword.text,
            },
          );
      _emailPassword.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              c.t(
                'برای تأیید، لینک را در ایمیل جدید خود باز کنید.',
                'Open the confirmation link in your new inbox.',
              ),
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              c.fieldError(e, 'current_password') ??
                  c.fieldError(e, 'email') ??
                  c.error(e),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _mailBusy = false);
    }
  }

  Future<void> _deactivate() async {
    final user = ref.read(authProvider).value;
    if (user == null) return;
    final password = TextEditingController();
    final email = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          DariStrings.t('درخواست حذف حساب', 'Request account deletion'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              DariStrings.t(
                'پس از ثبت درخواست حذف، ورود به حساب متوقف می‌شود. تیم درملتون درخواست را بررسی می‌کند. سوابق سفارش محفوظ می‌ماند.',
                'Your account will be disabled while the pharmacy reviews your deletion request. Historical order records are retained.',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: DariStrings.t(
                  'برای تأیید بنویسید: ${user.email}',
                  'Type ${user.email} to confirm',
                  pashto: 'د تایید لپاره ${user.email} ولیکئ',
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: password,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: DariStrings.t('رمز عبور فعلی', 'Current password'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DarmaltonColors.danger,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(DariStrings.t('ثبت درخواست', 'Submit request')),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      password.dispose();
      email.dispose();
      return;
    }
    try {
      await ref
          .read(authProvider.notifier)
          .deactivateAccount(
            currentPassword: password.text,
            confirmation: email.text,
          );
      if (mounted) context.go('/catalogue');
    } catch (error) {
      if (mounted) _showFailure(error);
    } finally {
      password.dispose();
      email.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('امنیت حساب')),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                ref.watch(authProvider).value?.emailVerified == true
                    ? Icons.verified_user
                    : StitchSymbols.mail,
              ),
              title: Text(
                (ref.watch(authProvider).value?.emailVerified ?? false)
                    ? DariStrings.t('ایمیل تأیید شده', 'Verified email')
                    : DariStrings.t('ایمیل حساب', 'Account email'),
              ),
              subtitle: Text(
                ref.watch(authProvider).value?.email ?? '',
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    DariStrings.t('تغییر نشانی ایمیل', 'Change email address'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newEmail,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: DariStrings.t('ایمیل جدید', 'New email'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailPassword,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: DariStrings.t(
                        'رمز عبور فعلی',
                        'Current password',
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _mailBusy ? null : _changeEmail,
                    child: Text(
                      DariStrings.t(
                        'ارسال لینک تأیید',
                        'Send confirmation link',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push(
                      '/account/email/forgot',
                      extra: ref.read(authProvider).value?.email,
                    ),
                    child: Text(
                      DariStrings.t(
                        'تنظیم یا بازیابی رمز عبور',
                        'Set or recover password',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const _AccountHeader(
            icon: StitchSymbols.lock,
            title: 'تغییر رمز عبور',
            subtitle: 'یک رمز یکتا و حداقل هشت‌حرفی انتخاب کنید.',
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _current,
            forceErrorText: _errors['current_password'],
            onChanged: (_) {
              if (_errors.containsKey('current_password')) {
                setState(() => _errors.remove('current_password'));
              }
            },
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: DariStrings.t('رمز عبور فعلی', 'Current password'),
            ),
            validator: (value) => value?.isEmpty == true
                ? DariStrings.translate('رمز فعلی را وارد کنید.')
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _next,
            forceErrorText: _errors['new_password'],
            onChanged: (_) {
              if (_errors.containsKey('new_password')) {
                setState(() => _errors.remove('new_password'));
              }
            },
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: DariStrings.t('رمز عبور جدید', 'New password'),
            ),
            validator: (value) => (value?.length ?? 0) < 8
                ? DariStrings.translate('رمز جدید باید حداقل هشت حرف باشد.')
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _confirm,
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: DariStrings.translate('تکرار رمز جدید'),
            ),
            validator: (value) => value != _next.text
                ? DariStrings.translate('دو رمز جدید یکسان نیست.')
                : null,
          ),
          const SizedBox(height: 20),
          GradientButton(
            label: 'تغییر رمز عبور',
            icon: Icons.password_rounded,
            loading: _saving,
            onPressed: _saving ? null : _changePassword,
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: V2.of(context).danger,
              side: BorderSide(color: V2.of(context).danger),
            ),
            onPressed: _deactivate,
            icon: const Icon(Icons.person_off_outlined),
            label: Text(
              DariStrings.t('درخواست حذف حساب', 'Request account deletion'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => DarmaltonCard(
    child: Row(
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: V2.of(context).ice,
          foregroundColor: V2.of(context).action,
          child: Icon(icon, size: 30),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              Text(subtitle),
            ],
          ),
        ),
      ],
    ),
  );
}
