import '../../core/customer_demo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_gate.dart';
import '../../core/api_client.dart';
import '../../core/form_validation.dart';
import '../../core/google_identity_service.dart';
import '../../core/phone_number.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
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
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  Object? _submissionError;
  final _edited = <String>{};
  bool _obscure = true;
  bool _submittingGoogle = false;

  @override
  void dispose() {
    for (final controller in [_first, _last, _email, _phone, _password]) {
      controller.dispose();
    }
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
    await ref.read(authProvider.notifier).register({
      'preferred_language': Localizations.localeOf(context).languageCode,
      'first_name': _first.text.trim(),
      'last_name': _last.text.trim(),
      'email': _email.text.trim(),
      'phone': _phone.text.trim().isEmpty
          ? null
          : normalizeAfghanPhone(_phone.text),
      'password': _password.text,
    });
    if (!mounted) return;
    final state = ref.read(authProvider);
    if (!state.isLoading && !state.hasError && state.value != null) {
      completeAuthentication(context, widget.returnTo);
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
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthHeading(title: copy.createTitle, body: copy.createBody),
              if (!customerDemo)
                GoogleAuthButton(
                  label: copy.google,
                  enabled: !busy,
                  loading: busy && _submittingGoogle,
                  onPressed: _submitGoogle,
                ),
              if (!customerDemo) const AuthSeparator(),
              Text(
                copy.nameOptional,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('auth-first-name'),
                      controller: _first,
                      forceErrorText: _edited.contains('first_name')
                          ? null
                          : copy.fieldError(error, 'first_name'),
                      onChanged: (_) {
                        if (error != null) {
                          setState(() => _edited.add('first_name'));
                        }
                      },
                      enabled: !busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.givenName],
                      decoration: authFieldDecoration(
                        copy.firstName,
                        Icons.person_outline_rounded,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('auth-last-name'),
                      controller: _last,
                      forceErrorText: _edited.contains('last_name')
                          ? null
                          : copy.fieldError(error, 'last_name'),
                      onChanged: (_) {
                        if (error != null) {
                          setState(() => _edited.add('last_name'));
                        }
                      },
                      enabled: !busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.familyName],
                      decoration: authFieldDecoration(
                        copy.lastName,
                        Icons.person_outline_rounded,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('auth-email'),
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
                  copy.email,
                  Icons.mail_outline_rounded,
                ),
                validator: (value) =>
                    RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(value?.trim() ?? '')
                    ? null
                    : copy.emailInvalid,
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('auth-phone'),
                controller: _phone,
                forceErrorText: _edited.contains('phone')
                    ? null
                    : copy.fieldError(error, 'phone'),
                onChanged: (_) {
                  if (error != null) setState(() => _edited.add('phone'));
                },
                enabled: !busy,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: authFieldDecoration(
                  copy.phone,
                  Icons.phone_outlined,
                ),
                validator: (value) {
                  try {
                    normalizeAfghanPhone(value ?? '', allowBlank: true);
                    return null;
                  } on FormatException {
                    return copy.phoneInvalid;
                  }
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('auth-password'),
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
                  copy.password,
                  Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    key: const Key('auth-password-visibility'),
                    tooltip: _obscure ? copy.showPassword : copy.hidePassword,
                    onPressed: busy
                        ? null
                        : () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 21,
                    ),
                  ),
                ),
                validator: (value) =>
                    (value?.length ?? 0) >= 8 ? null : copy.passwordLength,
              ),
              if (error != null && !hasFieldErrors)
                AuthFeedback(
                  message: copy.error(error),
                  isError:
                      !(error is GoogleIdentityException && error.isCancelled),
                ),
              const SizedBox(height: 24),
              AuthSubmitButton(
                label: busy && !_submittingGoogle
                    ? copy.creating
                    : copy.createAccount,
                loading: busy && !_submittingGoogle,
                onPressed: busy ? null : _submit,
              ),
              const SizedBox(height: 8),
              AuthModeSwitch(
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
              TextButton(
                key: const Key('auth-guest'),
                onPressed: busy ? null : () => continueAsGuest(context),
                child: Text(copy.guest, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
