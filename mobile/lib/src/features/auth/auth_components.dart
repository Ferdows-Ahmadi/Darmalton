import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_settings.dart';
import '../../core/auth_gate.dart';
import '../../presentation/v2/tokens.dart';
import 'auth_copy.dart';

/// Nested authentication retains the app's fixed physical Back geometry.
class AuthFrame extends StatelessWidget {
  const AuthFrame({
    required this.child,
    this.busy = false,
    this.footer,
    this.alignFormToTop = false,
    this.showBack = true,
    super.key,
  });
  final Widget child;
  final bool busy, alignFormToTop;
  final bool showBack;
  final Widget? footer;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfffaf7f2),
    body: SafeArea(
      child: Column(
        children: [
          Container(
            height: 56,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Center(
                  child: Image.asset(
                    'assets/stitch/wordmark.webp',
                    width: 72,
                    height: 32,
                    fit: BoxFit.contain,
                    semanticLabel: 'Darmalton',
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: showBack
                      ? IconButton(
                          key: const Key('auth-back'),
                          tooltip: AuthCopy.of(context).back,
                          onPressed: () => cancelAuthentication(context),
                          padding: EdgeInsets.zero,
                          icon: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: V2.line),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              StitchSymbols.chevronLeft,
                              size: 16,
                            ),
                          ),
                        )
                      : const SizedBox(height: 40),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 20,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 440,
                      minHeight: (bounds.maxHeight - 40).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: footer == null
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (footer != null && !alignFormToTop)
                          const SizedBox.shrink(),
                        child,
                        if (footer != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: footer!,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class AuthHeading extends StatelessWidget {
  const AuthHeading({required this.title, required this.body, super.key});
  final String title, body;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        title,
        style: V2.text(26, weight: FontWeight.bold, color: V2.ink, height: 1.3),
      ),
      const SizedBox(height: 6),
      Text(body, style: V2.text(13, color: V2.muted, height: 1.5)),
      const SizedBox(height: 24),
    ],
  );
}

class AuthSeparator extends StatelessWidget {
  const AuthSeparator({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            AuthCopy.of(context).or,
            style: V2.text(12, color: V2.muted),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

class AuthLabeledField extends StatelessWidget {
  const AuthLabeledField({
    required this.label,
    required this.field,
    this.trailing,
    super.key,
  });
  final String label;
  final Widget field;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: V2.text(12, weight: FontWeight.w600, color: V2.ink),
            ),
          ),
          if (trailing != null)
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: trailing!,
              ),
            ),
        ],
      ),
      const SizedBox(height: 5),
      Semantics(label: label, child: field),
    ],
  );
}

InputDecoration authFieldDecoration(
  String label,
  IconData icon, {
  Widget? suffixIcon,
  String? errorText,
  String? hint,
}) => InputDecoration(
  labelText: hint == null ? label : null,
  hintText: hint,
  hintStyle: V2.text(13, color: V2.muted),
  isDense: hint != null,
  prefixIcon: Icon(icon, size: 20, color: V2.action),
  suffixIcon: suffixIcon,
  errorText: errorText,
  errorMaxLines: 4,
  filled: true,
  fillColor: Colors.white,
  labelStyle: V2.text(14, color: V2.muted, height: 1.4),
  floatingLabelStyle: V2.text(
    13,
    weight: FontWeight.w500,
    color: V2.action,
    height: 1.4,
  ),
  contentPadding: EdgeInsets.symmetric(
    horizontal: 16,
    vertical: hint == null ? 14 : 11,
  ),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: V2.line),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: V2.line),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: V2.action, width: 1.4),
  ),
  errorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: V2.danger),
  ),
  focusedErrorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: V2.danger, width: 1.4),
  ),
);

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  @override
  Widget build(BuildContext context) => FilledButton(
    key: const Key('auth-submit'),
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: V2.action,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    child: loading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Text(label),
  );
}

class AuthFeedback extends StatelessWidget {
  const AuthFeedback({required this.message, this.isError = true, super.key});
  final String message;
  final bool isError;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      key: const Key('auth-feedback'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError
            ? V2.danger.withValues(alpha: .07)
            : const Color(0xFFE7EFFF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? StitchSymbols.error : Icons.info_outline_rounded,
            size: 20,
            color: isError ? V2.danger : V2.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: isError ? V2.danger : V2.muted),
            ),
          ),
        ],
      ),
    ),
  );
}

class AuthLanguageChoices extends ConsumerWidget {
  const AuthLanguageChoices({this.enabled = true, super.key});
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = Localizations.localeOf(context).languageCode;
    Future<void> select(String code) async {
      final settings = await ref.read(appSettingsProvider.future);
      await ref
          .read(appSettingsProvider.notifier)
          .save(settings.copyWith(languageCode: code));
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: V2.surface.withValues(alpha: .95),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: V2.line),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          for (final code in ['fa', 'en']) ...[
            TextButton(
              key: Key('auth-language-$code'),
              onPressed: enabled ? () => select(code) : null,
              style: TextButton.styleFrom(
                foregroundColor: current == code ? Colors.white : V2.ink,
                backgroundColor: current == code
                    ? V2.action
                    : Colors.transparent,
                shape: const StadiumBorder(),
                minimumSize: const Size(44, 32),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: V2.text(
                  11,
                  weight: current == code ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              child: Text(code == 'en' ? 'EN' : 'دری'),
            ),
          ],
        ],
      ),
    );
  }
}

class AuthModeSwitch extends StatelessWidget {
  const AuthModeSwitch({
    required this.prompt,
    required this.label,
    required this.onPressed,
    super.key,
  });
  final String prompt;
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(prompt, style: const TextStyle(fontSize: 13, color: V2.ink)),
      TextButton(
        onPressed: onPressed,
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    ],
  );
}
