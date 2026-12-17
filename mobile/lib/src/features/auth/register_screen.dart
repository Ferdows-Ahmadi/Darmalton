import '../../core/customer_demo.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_gate.dart';
import '../../core/api_client.dart';
import '../../core/form_validation.dart';
import '../../core/google_identity_service.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../presentation/v2/tokens.dart';
import 'auth_components.dart';
import 'auth_copy.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({this.returnTo, super.key});
  final String? returnTo;
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  bool _accepted = false;
  final _email = TextEditingController();

  final _password = TextEditingController();
  Object? _submissionError;
  final _edited = <String>{};
  bool _obscure = true;
  bool _submittingGoogle = false;

  @override
  void dispose() {
    for (final controller in [_first, _email, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(authProvider).isLoading || !_accepted) return;
    if (!validateAndReveal(_formKey.currentState!)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submittingGoogle = false;
      _submissionError = null;
      _edited.clear();
    });
    await ref.read(authProvider.notifier).register({
      'preferred_language': Localizations.localeOf(context).languageCode,
      'first_name': _first.text.trim(),

      'email': _email.text.trim(),

      'password': _password.text,
    });
    if (!mounted) return;
    final state = ref.read(authProvider);
    if (!state.isLoading && !state.hasError && state.value != null) {
      completeAuthentication(context, widget.returnTo);
    } else if (state.error case ApiException(
      code: 'email_verification_required',
    )) {
      context.pushReplacement(
        '/account/email/pending',
        extra: _email.text.trim(),
      );
    } else if (state.hasError) {
      setState(() => _submissionError = state.error);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) validateAndReveal(_formKey.currentState!);
      });
    }
  }

  Future<void> _submitGoogle() async {
    if (ref.read(authProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submittingGoogle = true;
      _submissionError = null;
      _edited.clear();
    });
    await ref.read(authProvider.notifier).loginWithGoogle();
    if (!mounted) return;
    final state = ref.read(authProvider);
    if (!state.isLoading && !state.hasError && state.value != null) {
      completeAuthentication(context, widget.returnTo);
    } else if (state.hasError) {
      setState(() => _submissionError = state.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = AuthCopy.of(context);
    final state = ref.watch(authProvider);
    final busy = state.isLoading;
    final error = _submissionError;
    final hasFieldErrors =
        error is ApiException &&
        error.fields.keys.any(
          const {
            'email',
            'password',
            'phone',
            'first_name',
            'last_name',
          }.contains,
        );
    return AuthFrame(
      busy: busy,
      alignFormToTop: true,
      footer: AuthModeSwitch(
        prompt: copy.existingCustomer,
        label: copy.signIn,
        onPressed: busy
            ? null
            : () {
                context.pushReplacement(
                  authenticationLocation(
                    'login',
                    safeReturnLocation(widget.returnTo),
                  ),
                );
              },
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthHeading(
                title: copy.createTitle,
                body: copy.createBody,
                compact: true,
              ),
              AuthLabeledField(
                label: copy.t('نام کامل', 'Full name'),
                field: TextFormField(
                  key: const Key('auth-first-name'),
                  style: V2.text(13, color: V2.of(context).ink),
                  controller: _first,
                  enabled: !busy,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  decoration: authFieldDecoration(
                    context,
                    copy.t('نام کامل', 'Full name'),
                    StitchSymbols.person,
                    hint: '',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              AuthLabeledField(
                label: copy.email,
                field: TextFormField(
                  key: const Key('auth-email'),
                  style: V2.text(13, color: V2.of(context).ink),
                  controller: _email,
                  forceErrorText: _edited.contains('email')
                      ? null
                      : copy.fieldError(error, 'email'),
                  onChanged: (_) {
                    if (error != null) setState(() => _edited.add('email'));
                  },
                  enabled: !busy,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: authFieldDecoration(
                    context,
                    copy.email,
                    StitchSymbols.mail,
                    hint: 'name@example.af',
                  ),
                  validator: (value) =>
                      RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(value?.trim() ?? '')
                      ? null
                      : copy.emailInvalid,
                ),
              ),
              const SizedBox(height: 14),
              AuthLabeledField(
                label: copy.password,
                field: TextFormField(
                  key: const Key('auth-password'),
                  style: V2.text(13, color: V2.of(context).ink),
                  controller: _password,
                  forceErrorText: _edited.contains('password')
                      ? null
                      : copy.fieldError(error, 'password'),
                  onChanged: (_) {
                    if (error != null) setState(() => _edited.add('password'));
                  },
                  enabled: !busy,
                  textDirection: TextDirection.ltr,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.newPassword],
                  onFieldSubmitted: (_) => _submit(),
                  decoration: authFieldDecoration(
                    context,
                    copy.password,
                    StitchSymbols.lock,
                    hint: '••••••••',
                    suffixIcon: IconButton(
                      key: const Key('auth-password-visibility'),
                      tooltip: _obscure ? copy.showPassword : copy.hidePassword,
                      onPressed: busy
                          ? null
                          : () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? StitchSymbols.visibility
                            : StitchSymbols.visibilityOff,
                        size: 21,
                      ),
                    ),
                  ),
                  validator: (value) =>
                      (value?.length ?? 0) >= 8 ? null : copy.passwordLength,
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _password,
                builder: (context, value, _) {
                  final text = value.text;
                  final level = text.isEmpty
                      ? 0
                      : text.length < 8
                      ? 1
                      : text.length >= 12 &&
                            (RegExp(r'[0-9]').hasMatch(text) ||
                                text.contains(' '))
                      ? 3
                      : 2;
                  final label = switch (level) {
                    0 => copy.t('قدرت رمز عبور', 'Password strength'),
                    1 => copy.t('ضعیف', 'Weak'),
                    2 => copy.t('متوسط', 'Fair'),
                    _ => copy.t('قوی', 'Strong'),
                  };
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        for (var i = 0; i < 3; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(end: 4),
                              child: Container(
                                height: 5,
                                decoration: BoxDecoration(
                                  color: i >= level
                                      ? V2.of(context).line
                                      : (level == 3 ? V2.success : V2.action),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            label,
                            style: V2.text(11, color: V2.of(context).muted),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Row(
                children: [
                  Semantics(
                    label: copy.t(
                      'پذیرش شرایط استفاده و حریم خصوصی',
                      'Accept terms and privacy policy',
                    ),
                    child: Checkbox(
                      key: const Key('auth-terms'),
                      value: _accepted,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => _accepted = v ?? false),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          copy.t('با ', 'I accept the '),
                          style: V2.text(12, color: V2.of(context).muted),
                        ),
                        for (final entry in [
                          ('terms', copy.t('شرایط استفاده', 'terms')),
                          ('privacy', copy.t('حریم خصوصی', 'privacy policy')),
                        ]) ...[
                          if (entry.$1 == 'privacy')
                            Text(
                              copy.t(' و ', ' and '),
                              style: V2.text(12, color: V2.of(context).muted),
                            ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(36, 40),
                            ),
                            onPressed: () =>
                                context.push('/settings/${entry.$1}'),
                            child: Text(
                              entry.$2,
                              style: V2.text(12, color: V2.of(context).action),
                            ),
                          ),
                        ],
                        Text(
                          copy.t(' موافقم.', '.'),
                          textDirection: V2.readingDirection(context),
                          style: V2.text(12, color: V2.of(context).muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (error != null && !hasFieldErrors)
                AuthFeedback(
                  message: copy.error(error),
                  isError:
                      !(error is GoogleIdentityException && error.isCancelled),
                ),
              const SizedBox(height: 8),
              AuthSubmitButton(
                label: busy && !_submittingGoogle
                    ? copy.creating
                    : copy.createAccount,
                loading: busy && !_submittingGoogle,
                onPressed: busy || !_accepted ? null : _submit,
              ),
              if (!customerDemo) const AuthSeparator(),
              if (!customerDemo)
                GoogleAuthButton(
                  label: copy.google,
                  enabled: !busy,
                  loading: busy && _submittingGoogle,
                  onPressed: _submitGoogle,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
