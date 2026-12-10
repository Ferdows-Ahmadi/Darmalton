import '../../presentation/v2/care_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_settings.dart';
import '../../core/auth_gate.dart';
import '../../core/widgets.dart' show DarmaltonWordmark;
import '../../presentation/v2/tokens.dart';
import 'auth_copy.dart';

/// Nested authentication retains the app's fixed physical Back geometry.
class AuthFrame extends StatelessWidget {
  const AuthFrame({required this.child, this.busy = false, super.key});
  final Widget child;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final copy = AuthCopy.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      body: AuthBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 460,
                    minHeight: (constraints.maxHeight - 16).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 56,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                const DarmaltonWordmark(height: 28),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: IconButton(
                                    key: const Key('auth-back'),
                                    tooltip: copy.back,
                                    style: IconButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      side: const BorderSide(color: V2.line),
                                      shape: const CircleBorder(),
                                      padding: const EdgeInsets.all(12),
                                    ),
                                    onPressed: () =>
                                        cancelAuthentication(context),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      size: 22,
                                      color: V2.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(decoration:careSurface(radius:22),padding:const EdgeInsets.symmetric(horizontal:18,vertical:20),child:child),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 22),
                        child: AuthLanguageChoices(enabled: !busy),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Local Auth treatment; the shared app palette and frozen screens stay intact.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: ExcludeSemantics(
          child: Image.asset(
            'assets/auth/pharmacy-background.webp',
            key: const Key('auth-pharmacy-background'),
            fit: BoxFit.cover,
            alignment: Alignment.center,
            cacheWidth: 1080,
          ),
        ),
      ),
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99b8d0fa), Color(0xd5f0f4ff), Color(0xfaf4f6fc)],
              stops: [0, .55, 1],
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

class AuthHeading extends StatelessWidget {
  const AuthHeading({required this.title, required this.body, super.key});
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          width: 28,
          height: 3,
          decoration: BoxDecoration(
            color: V2.action,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        title,
        style: V2.text(26, weight: FontWeight.w700, color: V2.ink, height: 1.3),
      ),
      const SizedBox(height: 8),
      Text(body, style: V2.text(14, color: V2.muted, height: 1.6)),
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

InputDecoration authFieldDecoration(
  String label,
  IconData icon, {
  Widget? suffixIcon,
  String? errorText,
}) => InputDecoration(
  labelText: label,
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
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [V2.action, Color(0xFF0542B5)],
      ),
      borderRadius: BorderRadius.circular(16),
      boxShadow: onPressed == null
          ? const []
          : [
              BoxShadow(
                color: V2.action.withValues(alpha: .14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
    ),
    child: FilledButton(
      key: const Key('auth-submit'),
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Colors.transparent,
        disabledForegroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: V2.text(
          15,
          weight: FontWeight.w600,
          color: Colors.white,
          height: 1.4,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading) ...[
            SizedBox.square(
              dimension: 18,
              child: MediaQuery.disableAnimationsOf(context)
                  ? const Icon(
                      Icons.hourglass_empty_rounded,
                      size: 18,
                      color: Colors.white,
                    )
                  : const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    ),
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
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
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

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F6FC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: V2.line),
          ),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final code in ['en', 'fa']) ...[
                TextButton(
                  key: Key('auth-language-$code'),
                  onPressed: enabled ? () => select(code) : null,
                  style: TextButton.styleFrom(
                    foregroundColor: current == code ? V2.action : V2.muted,
                    backgroundColor: current == code
                        ? Colors.white
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: TextStyle(
                      fontWeight: current == code
                          ? FontWeight.w600
                          : FontWeight.w400,
                      fontSize: 13,
                    ),
                  ),
                  child: Text(code == 'en' ? 'English' : 'دری'),
                ),
              ],
            ],
          ),
        ),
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
