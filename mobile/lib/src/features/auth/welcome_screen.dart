import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth_gate.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart' show GoogleAuthButton;
import '../../presentation/v2/tokens.dart';
import 'auth_components.dart';
import 'auth_copy.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({this.returnTo, this.artwork, super.key});
  final String? returnTo;
  final Widget? artwork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AuthCopy.of(context);
    final busy = ref.watch(authProvider).isLoading;
    return Scaffold(
      backgroundColor: V2.surface,
      body: LayoutBuilder(
        builder: (context, b) {
          final h = b.maxHeight;
          return SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(
                  height: h * .57,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      artwork ??
                          Image.asset(
                            'assets/stitch/welcome.webp',
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, .25),
                            key: const Key('welcome-photo'),
                            excludeFromSemantics: true,
                          ),
                      const Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          height: 48,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [V2.transparentSurface, V2.surface],
                              ),
                            ),
                            child: SizedBox.expand(),
                          ),
                        ),
                      ),
                      SafeArea(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 28),
                            child: ColoredBox(
                              color: V2.brand,
                              child: Image.asset(
                                'assets/stitch/wordmark.webp',
                                color: V2.onAction,
                                height: 32,
                                semanticLabel: 'Darmalton',
                              ),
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
                            textAlign: TextAlign.center,
                            style: V2.text(
                              23,
                              weight: FontWeight.bold,
                              color: V2.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.t(
                              'برای پیگیری سفارش‌ها و نسخه‌های خود با ایمیل یا حساب گوگل وارد شوید.',
                              'Sign in with email or Google to manage your orders and prescriptions.',
                            ),
                            textAlign: TextAlign.center,
                            style: V2.text(13, color: V2.muted, height: 1.6),
                          ),
                          const SizedBox(height: 18),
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
                          const SizedBox(height: 8),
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
                              backgroundColor: Colors.white,
                            ),
                            child: Text(c.createAccount),
                          ),
                          const SizedBox(height: 8),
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
                          TextButton(
                            key: const Key('welcome-guest'),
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
                            child: Text(c.guest),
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
