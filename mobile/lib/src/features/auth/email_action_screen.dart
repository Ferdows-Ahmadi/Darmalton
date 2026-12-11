import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import 'auth_components.dart';
import 'auth_copy.dart';

// A changed link or mailbox starts a fresh form. A key printed by diagnostics
// must never include an email address or an action token.
class _EmailRouteKey extends ValueKey<(String, String)> {
  const _EmailRouteKey(super.value);
  @override
  String toString() => '[email action route]';
}

class EmailActionScreen extends ConsumerStatefulWidget {
  const EmailActionScreen({
    required this.stage,
    this.email = '',
    this.token = '',
    this.mode = '',
    super.key,
  });
  factory EmailActionScreen.forRoute(String stage, String email) =>
      EmailActionScreen(
        stage: stage,
        email: email,
        key: _EmailRouteKey((stage, email)),
      );

  factory EmailActionScreen.fromLink(Uri uri) {
    Map<String, String> payload = {};
    try {
      payload = Uri.splitQueryString(uri.fragment);
    } on FormatException {
      /* invalid link */
    }
    final mode = payload['mode'] ?? '';
    final token = payload['token'] ?? '';
    final valid =
        {'verify', 'change', 'reset'}.contains(mode) &&
        RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token);
    return EmailActionScreen(
      key: _EmailRouteKey(('link', uri.fragment)),
      stage: valid ? (mode == 'reset' ? 'new' : 'confirm') : 'expired',
      mode: mode,
      token: valid ? token : '',
    );
  }
  final String stage, email, token, mode;
  @override
  ConsumerState<EmailActionScreen> createState() => _EmailActionState();
}

class _EmailActionState extends ConsumerState<EmailActionScreen> {
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(text: widget.email);
  final password = TextEditingController(), repeat = TextEditingController();
  late String stage = widget.stage;
  bool busy = false, obscure = true, obscureRepeat = true;
  String? error, notice;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  void change(String next) => setState(() {
    stage = next;
    error = null;
    notice = null;
  });
  Future<void> openInbox() async {
    var opened = false;
    try {
      opened =
          await const MethodChannel(
            'darmalton/mail',
          ).invokeMethod<bool>('openInbox') ??
          false;
    } on PlatformException {
      opened = false;
    } on MissingPluginException {
      opened = false;
    }
    if (!opened && mounted) {
      setState(
        () => notice = AuthCopy.of(context).t(
          'صندوق ایمیل خود را در مرورگر یا برنامه ایمیل باز کنید.',
          'Open your inbox in your browser or email app.',
        ),
      );
    }
  }

  Future<void> act() async {
    if (busy || !(form.currentState?.validate() ?? true)) return;
    FocusScope.of(context).unfocus();
    final c = AuthCopy.of(context);
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      if (stage == 'new' || stage == 'confirm') {
        await api.post<void>(
          '/auth/email/confirm/',
          data: {
            'mode': widget.mode,
            'token': widget.token,
            if (stage == 'new') 'new_password': password.text,
          },
        );
        if (!mounted) return;
        password.clear();
        repeat.clear();
        change(widget.mode == 'reset' ? 'reset-done' : 'verified');
      } else {
        final verify = stage == 'request-verify' || stage == 'pending';
        await api.post<void>(
          '/auth/email/request/',
          data: {
            'mode': verify ? 'verify' : 'reset',
            'email': email.text.trim(),
          },
        );
        if (!mounted) return;
        change(verify ? 'pending' : 'sent');
        setState(
          () =>
              notice = c.t('درخواست شما ثبت شد.', 'Your request was received.'),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'invalid_email_link') {
        change('expired');
      } else {
        setState(
          () => error =
              c.fieldError(e, 'new_password') ??
              c.fieldError(e, 'email') ??
              c.error(e),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AuthCopy.of(context);
    final texts = <String, (String, String, IconData)>{
      'forgot': (
        c.t('فراموشی رمز عبور', 'Forgot password'),
        c.t(
          'ایمیل حساب خود را وارد کنید تا لینک بازیابی برای شما ارسال شود.',
          'Enter your account email to request a recovery link.',
        ),
        Icons.lock_reset,
      ),
      'sent': (
        c.t('درخواست بازیابی ارسال شد', 'Check your inbox'),
        c.t(
          'اگر حساب واجد شرایط باشد، لینک بازیابی به ایمیل آن فرستاده می‌شود. پوشه اسپم را نیز بررسی کنید.',
          'If an eligible account exists, a recovery link will be sent. Check your spam folder too.',
        ),
        Icons.mark_email_unread_outlined,
      ),
      'new': (
        c.t('تعیین رمز عبور جدید', 'Set a new password'),
        c.t(
          'رمز عبور جدید باید حداقل ۸ نویسه داشته باشد.',
          'Choose a new password of at least 8 characters.',
        ),
        Icons.lock_outline,
      ),
      'reset-done': (
        c.t('رمز عبور تغییر یافت', 'Password changed'),
        c.t(
          'اکنون می‌توانید با رمز جدید وارد شوید.',
          'You can now sign in with your new password.',
        ),
        Icons.check_circle,
      ),
      'expired': (
        c.t('لینک نامعتبر یا منقضی است', 'This link is invalid or expired'),
        c.t(
          'ممکن است لینک قبلاً استفاده شده باشد. لینک جدید درخواست کنید.',
          'The link may already have been used. Request a fresh link.',
        ),
        Icons.link_off,
      ),
      'pending': (
        c.t('ایمیل خود را تأیید کنید', 'Verify your email'),
        c.t(
          'لینک تأیید را در صندوق ایمیل خود باز کنید. پوشه اسپم را نیز بررسی کنید.',
          'Open the confirmation link in your email. Check your spam folder too.',
        ),
        Icons.mark_email_unread_outlined,
      ),
      'confirm': (
        c.t('تأیید نشانی ایمیل', 'Confirm your email'),
        c.t(
          'برای تأیید مالکیت این نشانی، دکمه زیر را انتخاب کنید.',
          'Confirm below if you requested this change.',
        ),
        Icons.mark_email_read_outlined,
      ),
      'verified': (
        c.t('ایمیل شما تأیید شد', 'Email verified'),
        c.t(
          'اکنون می‌توانید با ایمیل خود وارد شوید.',
          'You can now sign in with your email.',
        ),
        Icons.verified,
      ),
      'request-verify': (
        c.t('درخواست لینک تأیید', 'Request a verification link'),
        c.t('ایمیل حساب خود را وارد کنید.', 'Enter your account email.'),
        Icons.mail_outline,
      ),
    };
    final data = texts[stage] ?? texts['expired']!;
    final isField = {'forgot', 'request-verify', 'new'}.contains(stage);
    final done = {'sent', 'reset-done', 'verified'}.contains(stage);
    return AuthFrame(
      busy: busy,
      child: AutofillGroup(
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: isField
                    ? AlignmentDirectional.centerStart
                    : Alignment.center,
                child: CircleAvatar(
                  radius: isField ? 26 : 40,
                  backgroundColor: stage == 'expired'
                      ? V2.warningSurface
                      : V2.tint,
                  child: Icon(
                    data.$3,
                    color: stage == 'verified' || stage == 'reset-done'
                        ? V2.success
                        : stage == 'expired'
                        ? V2.warning
                        : V2.selectedInk,
                    size: isField ? 26 : 32,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                data.$1,
                textAlign: isField ? TextAlign.start : TextAlign.center,
                style: V2.text(25, color: V2.ink, weight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                data.$2,
                textAlign: isField ? TextAlign.start : TextAlign.center,
                style: V2.text(14, color: V2.muted, height: 1.6),
              ),
              const SizedBox(height: 20),
              if (stage == 'forgot' || stage == 'request-verify')
                TextFormField(
                  controller: email,
                  enabled: !busy,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: (v) =>
                      RegExp(
                        r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                      ).hasMatch(v?.trim() ?? '')
                      ? null
                      : c.emailInvalid,
                  decoration: authFieldDecoration(c.email, Icons.mail_outline),
                ),
              if (stage == 'new')
                for (final rep in [false, true])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: rep ? repeat : password,
                      obscureText: rep ? obscureRepeat : obscure,
                      enabled: !busy,
                      autofillHints: const [AutofillHints.newPassword],
                      textDirection: TextDirection.ltr,
                      validator: (v) => (v?.length ?? 0) < 8
                          ? c.passwordLength
                          : (rep && v != password.text
                                ? c.t(
                                    'دو رمز یکسان نیست.',
                                    'Passwords do not match.',
                                  )
                                : null),
                      decoration: authFieldDecoration(
                        rep
                            ? c.t('تکرار رمز عبور جدید', 'Confirm password')
                            : c.t('رمز عبور جدید', 'New password'),
                        Icons.lock_outline,
                        suffixIcon: IconButton(
                          tooltip: (rep ? obscureRepeat : obscure)
                              ? c.showPassword
                              : c.hidePassword,
                          onPressed: () => setState(() {
                            if (rep) {
                              obscureRepeat = !obscureRepeat;
                            } else {
                              obscure = !obscure;
                            }
                          }),
                          icon: const Icon(Icons.visibility_outlined),
                        ),
                      ),
                    ),
                  ),
              if ((stage == 'pending' || stage == 'sent') &&
                  email.text.contains('@'))
                Text(
                  '${email.text.substring(0, 1)}••••@${email.text.split('@').last}',
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                ),
              if (error != null) AuthFeedback(message: error!),
              if (notice != null)
                AuthFeedback(message: notice!, isError: false),
              const SizedBox(height: 18),
              AuthSubmitButton(
                loading: busy,
                label: (stage == 'pending' || stage == 'sent')
                    ? c.t('باز کردن برنامه ایمیل', 'Open email app')
                    : done
                    ? c.signIn
                    : stage == 'new'
                    ? c.t('ذخیره رمز عبور جدید', 'Save new password')
                    : stage == 'confirm'
                    ? c.t('تأیید ایمیل', 'Confirm email')
                    : stage == 'expired'
                    ? c.t('درخواست لینک جدید', 'Request a new link')
                    : stage == 'pending'
                    ? c.t('ارسال مجدد', 'Resend email')
                    : c.t('ارسال لینک', 'Send link'),
                onPressed: busy
                    ? null
                    : (stage == 'pending' || stage == 'sent')
                    ? openInbox
                    : done
                    ? () => context.go('/login')
                    : stage == 'expired'
                    ? () {
                        if (widget.mode == 'change') {
                          context.go('/settings/security');
                        } else {
                          change(
                            widget.mode == 'reset'
                                ? 'forgot'
                                : 'request-verify',
                          );
                        }
                      }
                    : act,
              ),
              if (stage == 'pending' || stage == 'sent')
                TextButton(
                  onPressed: busy ? null : act,
                  child: Text(c.t('ارسال مجدد لینک', 'Resend link')),
                ),
              if (stage == 'sent')
                TextButton(
                  onPressed: () => context.go('/login'),
                  child: Text(c.signIn),
                ),
              if (stage == 'pending' || stage == 'sent')
                TextButton(
                  onPressed: busy
                      ? null
                      : () => change(
                          stage == 'sent' ? 'forgot' : 'request-verify',
                        ),
                  child: Text(c.t('تغییر نشانی ایمیل', 'Change email address')),
                ),
              if (!done)
                TextButton(
                  onPressed: busy ? null : () => context.go('/login'),
                  child: Text(c.t('بازگشت به ورود', 'Back to sign in')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
