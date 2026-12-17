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

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({this.returnTo, super.key});
  final String? returnTo;
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Object? _submissionError;
  final _edited = <String>{};
  bool _obscure = true;
  bool _submittingGoogle = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(authProvider).isLoading) return;
    if (!validateAndReveal(_formKey.currentState!)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submittingGoogle = false;
      _submissionError = null;
      _edited.clear();
    });
    await ref
        .read(authProvider.notifier)
        .login(_email.text.trim(), _password.text);
    if (!mounted) return;
    final state = ref.read(authProvider);
    if (!state.isLoading && !state.hasError && state.value != null) {
      completeAuthentication(context, widget.returnTo);
    } else if (state.error case ApiException(
      code: 'email_verification_required',
    )) {
      context.push('/account/email/pending', extra: _email.text.trim());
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
        error.fields.keys.any(const {'email', 'password'}.contains);
    return AuthFrame(
      busy: busy,
      footer: AuthModeSwitch(
        prompt: copy.newCustomer,
        label: copy.createAccount,
        onPressed: busy
            ? null
            : () => context.push(
                authenticationLocation(
                  'register',
                  safeReturnLocation(widget.returnTo),
                ),
              ),
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthHeading(
                title: copy.t('ورود به حساب', 'Sign in to your account'),
                body: copy.signInBody,
              ),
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
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                  ],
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
              const SizedBox(height: 8),
              AuthLabeledField(
                label: copy.password,
                trailing: TextButton(
                  key: const Key('auth-recovery'),
                  onPressed: busy
                      ? null
                      : () => context.push(
                          '/account/email/forgot',
                          extra: _email.text.trim(),
                        ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(40, 32),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    copy.forgotPassword,
                    textAlign: TextAlign.end,
                    textDirection: V2.readingDirection(context),
                    style: V2.text(
                      12,
                      color: V2.of(context).action,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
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
                  autofillHints: const [AutofillHints.password],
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
                      value == null || value.isEmpty ? copy.required : null,
                ),
              ),
              if (error != null && !hasFieldErrors)
                AuthFeedback(
                  message: copy.error(error),
                  isError:
                      !(error is GoogleIdentityException && error.isCancelled),
                ),
              const SizedBox(height: 20),
              AuthSubmitButton(
                label: busy && !_submittingGoogle
                    ? copy.signingIn
                    : copy.t('ورود به حساب', 'Sign in'),
                loading: busy && !_submittingGoogle,
                onPressed: busy ? null : _submit,
              ),
              const SizedBox(height: 6),
              if (!customerDemo)
                AuthSeparator(label: copy.t('یا ورود سریع', 'or')),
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
