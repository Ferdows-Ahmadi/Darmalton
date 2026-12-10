import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth_gate.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../presentation/v2/tokens.dart';
import 'auth_components.dart';
import 'auth_copy.dart';

/// Optional standalone entry. Contextual sign-in bypasses this screen.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({this.returnTo, this.artwork, super.key});
  final String? returnTo;
  final Widget? artwork;

  Future<void> _continue(
    BuildContext context,
    WidgetRef ref,
    bool signIn,
  ) async {
    await ref.read(guestAccountPromptProvider.notifier).markSeen();
    if (!context.mounted) return;
    if (signIn) {
      context.push(
        authenticationLocation('login', safeReturnLocation(returnTo)),
      );
    } else {
      context.go('/catalogue');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = AuthCopy.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      body: AuthBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 460,
                    minHeight: (constraints.maxHeight - 32).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        children: [
                          const SizedBox(height: 30),
                          const DarmaltonWordmark(height: 56),
                          const SizedBox(height: 10),
                          const Text(
                            'Darmalton',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: V2.action,
                            ),
                          ),
                          const SizedBox(height: 48),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Text(
                              copy.entryTitle,
                              textAlign: TextAlign.center,
                              style: V2.text(
                                30,
                                weight: FontWeight.w700,
                                color: V2.ink,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            copy.entryBody,
                            textAlign: TextAlign.center,
                            style: V2.text(14, color: V2.muted, height: 1.65),
                          ),
                        ],
                      ),
                      if (artwork != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 22),
                          child: artwork!,
                        ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AuthSubmitButton(
                            label: copy.entryAction,
                            onPressed: () => _continue(context, ref, true),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            key: const Key('welcome-guest'),
                            onPressed: () => _continue(context, ref, false),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              side: const BorderSide(color: V2.line),
                              backgroundColor: const Color(0xFFF7FAFF),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(copy.guest),
                          ),
                          const SizedBox(height: 20),
                          const AuthLanguageChoices(),
                        ],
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

/// Restrained brand background is intentionally replaceable, with no new art.
class TemporaryWelcomeArtwork extends StatelessWidget {
  const TemporaryWelcomeArtwork({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      key: const Key('welcome-provisional-artwork'),
      width: 210,
      height: 210,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFFDCE8FF), Color(0xFFF3F6FF)],
        ),
        border: Border.all(color: const Color(0xFFE4EAFA)),
      ),
      child: Center(
        child: Container(
          width: 148,
          height: 148,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: V2.line.withValues(alpha: .65)),
            boxShadow: [
              BoxShadow(
                color: V2.action.withValues(alpha: .07),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          padding: const EdgeInsets.all(24),
          child: const DarmaltonWordmark(height: 38),
        ),
      ),
    ),
  );
}
