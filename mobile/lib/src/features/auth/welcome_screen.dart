import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth_gate.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart' show GoogleAuthButton;
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'auth_components.dart';
import 'auth_copy.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({this.returnTo, this.artwork, super.key});
  final String? returnTo;
  final Widget? artwork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AuthCopy.of(context);
    final surface = V2.of(context).surface;
    final busy = ref.watch(authProvider).isLoading;
    return Scaffold(
      backgroundColor: V2.of(context).surface,
      body: LayoutBuilder(
        builder: (context, b) {
          final h = b.maxHeight;
          return SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(
                  height: h * .605,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      artwork ??
                          Image.asset(
                            'assets/stitch/welcome.webp',
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            key: const Key('welcome-photo'),
                            excludeFromSemantics: true,
                          ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          height: 48,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [surface.withAlpha(0), surface],
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 128,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                surface.withAlpha(0xd9),
                                surface.withAlpha(0x66),
                                surface.withAlpha(0x00),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SafeArea(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 32),
                            child: Image.asset(
                              'assets/stitch/wordmark.webp',
                              color: V2.of(context).dark
                                  ? V2.of(context).ink
                                  : null,
                              width: 66,
                              height: 44,
                              fit: BoxFit.contain,
                              semanticLabel: 'Darmalton',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            c.t(
                              'مراقبت صحی، ساده و مطمئن',
                              'Pharmacy care, made effortless',
                            ),
                            textDirection: c.readingDirection,
                            textAlign: TextAlign.center,
                            style: V2.text(
                              24,
                              weight: FontWeight.bold,
                              color: V2.of(context).ink,
                              height: 1.375,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.t(
                              'برای پیگیری سفارش‌ها و نسخه‌های خود با ایمیل یا حساب گوگل وارد شوید.',
                              'Sign in with email or Google to manage your orders and prescriptions.',
                            ),
                            textDirection: c.readingDirection,
                            textAlign: TextAlign.center,
                            style: V2.text(
                              13,
                              color: V2.of(context).muted,
                              height: 1.625,
                            ),
                          ),
                          const SizedBox(height: 20),
                          AuthSubmitButton(
                            label: c.t('ورود با ایمیل', 'Sign in with email'),
                            onPressed: busy
                                ? null
                                : () => context.push(
                                    authenticationLocation(
                                      'login',
                                      safeReturnLocation(returnTo),
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => context.push(
                                    authenticationLocation(
                                      'register',
                                      safeReturnLocation(returnTo),
                                    ),
                                  ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              backgroundColor: V2.of(context).panel,
                              foregroundColor: V2.of(context).ink,
                              side: BorderSide(color: V2.of(context).line),
                            ),
                            child: Text(c.createAccount),
                          ),
                          const SizedBox(height: 10),
                          GoogleAuthButton(
                            label: c.google,
                            enabled: !busy,
                            loading: busy,
                            onPressed: () async {
                              await ref
                                  .read(authProvider.notifier)
                                  .loginWithGoogle();
                              if (!context.mounted) return;
                              final state = ref.read(authProvider);
                              if (state.value != null) {
                                completeAuthentication(context, returnTo);
                              } else if (state.hasError) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(c.error(state.error))),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 6),
                          TextButton.icon(
                            key: const Key('welcome-guest'),
                            style: TextButton.styleFrom(
                              foregroundColor: V2.of(context).muted,
                              textStyle: V2.text(
                                13,
                                weight: FontWeight.w500,
                                color: V2.of(context).muted,
                              ),
                            ),
                            onPressed: busy
                                ? null
                                : () async {
                                    await ref
                                        .read(
                                          guestAccountPromptProvider.notifier,
                                        )
                                        .markSeen();
                                    if (context.mounted) {
                                      context.go('/catalogue');
                                    }
                                  },
                            icon: const Icon(
                              StitchSymbols.arrowForward,
                              size: 16,
                            ),
                            iconAlignment: IconAlignment.end,
                            label: Text(c.guest),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
