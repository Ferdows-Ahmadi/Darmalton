import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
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
          'نشانی ایمیل حساب خود را وارد کنید تا لینک بازنشانی رمز عبور برای شما ارسال شود.',
          'Enter your account email to request a recovery link.',
        ),
        StitchSymbols.lockReset,
      ),
      'sent': (
        c.t('درخواست بازیابی ارسال شد', 'Check your inbox'),
        c.t(
          'اگر حساب واجد شرایط باشد، لینک بازیابی به ایمیل آن فرستاده می‌شود. پوشه اسپم را نیز بررسی کنید.',
          'If an eligible account exists, a recovery link will be sent. Check your spam folder too.',
        ),
        StitchSymbols.markEmailUnread,
      ),
      'new': (
        c.t('تعیین رمز عبور جدید', 'Set a new password'),
        c.t(
          'رمز عبور جدید باید حداقل ۸ نویسه داشته باشد.',
          'Choose a new password of at least 8 characters.',
        ),
        StitchSymbols.lock,
      ),
      'reset-done': (
        c.t('رمز عبور تغییر یافت', 'Password changed'),
        c.t(
          'رمز عبور جدید شما با موفقیت ذخیره شد. اکنون می‌توانید با رمز جدید وارد حساب شوید.',
          'You can now sign in with your new password.',
        ),
        StitchSymbols.checkCircle,
      ),
      'expired': (
        c.t('لینک نامعتبر یا منقضی است', 'This link is invalid or expired'),
        c.t(
          'ممکن است لینک قبلاً استفاده شده باشد. لینک جدید درخواست کنید.',
          'The link may already have been used. Request a fresh link.',
        ),
        widget.mode == 'reset' ? StitchSymbols.gppMaybe : StitchSymbols.linkOff,
      ),
      'pending': (
        c.t('ایمیل خود را تأیید کنید', 'Verify your email'),
        c.t(
          'لینک تأیید را در صندوق ایمیل خود باز کنید. پوشه اسپم را نیز بررسی کنید.',
          'Open the confirmation link in your email. Check your spam folder too.',
        ),
        StitchSymbols.forwardToInbox,
      ),
      'confirm': (
        c.t('تأیید نشانی ایمیل', 'Confirm your email'),
        c.t(
          'برای تأیید مالکیت این نشانی، دکمه زیر را انتخاب کنید.',
          'Confirm below if you requested this change.',
        ),
        StitchSymbols.markEmailRead,
      ),
      'verified': (
        c.t('ایمیل شما تأیید شد', 'Email verified'),
        c.t(
          'نشانی ایمیل با موفقیت تأیید شد. اکنون می‌توانید با ایمیل خود وارد حساب درملتون شوید.',
          'You can now sign in with your email.',
        ),
        StitchSymbols.verified,
      ),
      'request-verify': (
        c.t('درخواست لینک تأیید', 'Request a verification link'),
        c.t('ایمیل حساب خود را وارد کنید.', 'Enter your account email.'),
        StitchSymbols.mail,
      ),
    };
    final data = texts[stage] ?? texts['expired']!;
    final isField = {'forgot', 'request-verify', 'new'}.contains(stage);
    final done = {'sent', 'reset-done', 'verified'}.contains(stage);
    final success = stage == 'verified' || stage == 'reset-done';
    final mailbox = stage == 'pending' || stage == 'sent';
    final pending = stage == 'pending';
    final newPassword = stage == 'new';
    final resend = TextButton(
      onPressed: busy ? null : act,
      child: Text(c.t('ارسال مجدد لینک', 'Resend link')),
    );
    final editAddress = TextButton(
      style: pending ? _secondaryActionStyle(context) : null,
      onPressed: busy
          ? null
          : () => change(pending ? 'request-verify' : 'forgot'),
      child: Text(c.t('تغییر نشانی ایمیل', 'Change email address')),
    );
    final backToSignIn = TextButton(
      onPressed: busy ? null : () => context.go('/login'),
      style: stage == 'expired' || stage == 'sent'
          ? _secondaryActionStyle(context)
          : null,
      child: Text(c.t('بازگشت به ورود', 'Back to sign in')),
    );
    return AuthFrame(
      busy: busy,
      showBack: !success,
      gutter: isField || stage == 'pending' ? 20 : 24,
      bottomSpace: isField
          ? 12
          : mailbox
          ? 8
          : 64,
      footer: isField || pending
          ? backToSignIn
          : mailbox
          ? Wrap(
              alignment: WrapAlignment.center,
              children: [resend, editAddress],
            )
          : null,
      child: AutofillGroup(
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pending) const SizedBox(height: 8),
              if (!newPassword) ...[
                Align(
                  alignment: isField
                      ? AlignmentDirectional.centerStart
                      : Alignment.center,
                  child: _EmailActionMark(
                    icon: data.$3,
                    field: isField,
                    success: success,
                  ),
                ),
                SizedBox(
                  height: isField
                      ? 12
                      : pending
                      ? 16
                      : 20,
                ),
              ],
              Text(
                data.$1,
                textAlign: isField ? TextAlign.start : TextAlign.center,
                style: V2.text(
                  stage == 'forgot'
                      ? 25
                      : pending
                      ? 22
                      : success || isField
                      ? 24
                      : 23,
                  color: V2.of(context).ink,
                  weight: FontWeight.w700,
                  height: isField ? 1.25 : 1.5,
                ),
              ),
              SizedBox(height: isField || pending ? 6 : 8),
              Text(
                data.$2,
                textAlign: isField ? TextAlign.start : TextAlign.center,
                style: V2.text(13, color: V2.of(context).muted, height: 1.625),
              ),
              if (isField) SizedBox(height: newPassword ? 16 : 24),
              if (stage == 'forgot' || stage == 'request-verify')
                AuthLabeledField(
                  label: c.email,
                  field: TextFormField(
                    style: V2.text(13, color: V2.of(context).ink),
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
                    decoration: authFieldDecoration(
                      context,
                      c.email,
                      StitchSymbols.mail,
                      hint: 'name@example.af',
                    ),
                  ),
                ),
              if (stage == 'new')
                for (final rep in [false, true])
                  Padding(
                    padding: EdgeInsets.only(bottom: rep ? 0 : 14),
                    child: AuthLabeledField(
                      label: rep
                          ? c.t('تکرار رمز عبور جدید', 'Confirm password')
                          : c.t('رمز عبور جدید', 'New password'),
                      field: TextFormField(
                        controller: rep ? repeat : password,
                        style: V2.text(13, color: V2.of(context).ink),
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
                          context,
                          rep
                              ? c.t('تکرار رمز عبور جدید', 'Confirm password')
                              : c.t('رمز عبور جدید', 'New password'),
                          StitchSymbols.lock,
                          hint: '••••••••',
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
                            icon: Icon(
                              (rep ? obscureRepeat : obscure)
                                  ? StitchSymbols.visibility
                                  : StitchSymbols.visibilityOff,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              if (mailbox && email.text.contains('@')) ...[
                SizedBox(height: pending ? 16 : 8),
                Center(
                  child: DecoratedBox(
                    decoration: !pending
                        ? const BoxDecoration()
                        : BoxDecoration(
                            color: V2.of(context).panel,
                            border: Border.all(color: V2.of(context).line),
                            borderRadius: BorderRadius.circular(24),
                          ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: pending ? 8 : 2,
                      ),
                      child: Text(
                        '${email.text.substring(0, 1)}••••@${email.text.split('@').last}',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: V2.text(
                          13,
                          weight: FontWeight.w600,
                          color: V2.of(context).ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (pending) ...[const SizedBox(height: 8), resend],
              if (error != null) AuthFeedback(message: error!),
              if (notice != null)
                AuthFeedback(message: notice!, isError: false),
              SizedBox(
                height: pending
                    ? 10
                    : newPassword
                    ? 18
                    : isField
                    ? 16
                    : 28,
              ),
              AuthSubmitButton(
                loading: busy,
                label: (stage == 'pending' || stage == 'sent')
                    ? c.t('باز کردن برنامه ایمیل', 'Open email app')
                    : stage == 'verified'
                    ? c.t('ورود به درملتون', 'Sign in')
                    : done
                    ? c.t('ورود به حساب', 'Sign in')
                    : stage == 'new'
                    ? c.t('ذخیره رمز عبور جدید', 'Save new password')
                    : stage == 'confirm'
                    ? c.t('تأیید ایمیل', 'Confirm email')
                    : stage == 'expired'
                    ? c.t('درخواست لینک جدید', 'Request a new link')
                    : stage == 'request-verify'
                    ? c.t('ارسال لینک تأیید', 'Send link')
                    : c.t('ارسال لینک بازیابی', 'Send link'),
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
              if (!isField && !success) ...[
                const SizedBox(height: 8),
                if (pending) editAddress else backToSignIn,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

ButtonStyle _secondaryActionStyle(BuildContext context) => TextButton.styleFrom(
  minimumSize: const Size.fromHeight(44),
  backgroundColor: V2.of(context).panel,
  foregroundColor: V2.of(context).ink,
  side: BorderSide(color: V2.of(context).line),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
);

class _EmailActionMark extends StatelessWidget {
  const _EmailActionMark({
    required this.icon,
    required this.field,
    required this.success,
  });

  final IconData icon;
  final bool field;
  final bool success;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: field ? 56 : 64,
      height: field ? 56 : 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: V2.of(context).tint,
        borderRadius: BorderRadius.circular(field ? 16 : 32),
      ),
      child: success
          ? Icon(
              icon == StitchSymbols.verified
                  ? Icons.verified
                  : Icons.check_circle,
              size: 32,
              color: V2.of(context).success,
            )
          : Icon(
              icon,
              size: field ? 26 : 32,
              color: V2.of(context).deepTintInk,
            ),
    );
    if (field) return mark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: V2.of(context).line),
      ),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: (success ? V2.of(context).success : V2.of(context).action)
                .withValues(alpha: .30),
          ),
        ),
        child: mark,
      ),
    );
  }
}
