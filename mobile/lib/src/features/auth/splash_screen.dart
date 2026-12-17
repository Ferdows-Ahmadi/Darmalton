import 'dart:async';
import '../home/hero_preload.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localized_text.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

import '../../presentation/v2/tokens.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _routing = false;
  Timer? _slowRestore;

  @override
  void dispose() {
    _slowRestore?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The first guest has no session, so normal onboarding remains immediate.
    // An existing slow session must not hold public browsing behind auth/me.
    _slowRestore = Timer(const Duration(milliseconds: 650), () async {
      if (!mounted || _routing || !ref.read(authProvider).isLoading) return;
      _routing = true;
      await warmHomeHero();
      if (!mounted) return;
      if (GoRouter.of(context).state.uri.path == '/splash') {
        context.go('/catalogue');
      }
    });
    // Startup may mount after authentication has already resolved.
    ref.listenManual(
      authProvider,
      (_, next) => _continue(next),
      fireImmediately: true,
    );
  }

  void _continue(AsyncValue<User?> auth) {
    if (_routing || auth.isLoading) return;
    _routing = true;
    // Auth can resolve after the last splash frame. Waiting for an unscheduled
    // frame strands the user until the next lifecycle event or screen change.
    // A microtask runs after the current synchronous build, even when idle.
    scheduleMicrotask(() async {
      if (!mounted) return;
      var welcome = false;
      if (auth.hasValue && auth.value == null) {
        try {
          welcome = await ref.read(guestAccountPromptProvider.future);
        } catch (_) {
          // A preference-storage failure must never become a login wall.
        }
      }
      if (!welcome) await warmHomeHero();
      if (!mounted) return;
      final current = ref.read(authProvider);
      if (current.isLoading) {
        _routing = false;
        return;
      }
      if (current.value != null) welcome = false;
      if (GoRouter.of(context).state.uri.path == '/splash') {
        context.go(welcome ? '/onboarding' : '/catalogue');
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: V2.of(context).surface,
    body: SafeArea(
      child: Stack(
        children: [
          Center(
            child: Image.asset(
              'assets/stitch/wordmark.webp',
              color: V2.of(context).dark ? V2.of(context).ink : null,
              height: 54,
              semanticLabel: 'Darmalton',
            ),
          ),
          Positioned(
            bottom: 32,
            left: 0,
            right: 0,
            child: Column(
              children: [
                Text(switch (Localizations.localeOf(context).languageCode) {
                  'en' => 'A product by',
                  'ps' => 'د نقـش محصول',
                  _ => 'محصولی از',
                }, style: TextStyle(color: V2.of(context).muted, fontSize: 11)),
                const SizedBox(height: 8),
                Image.asset(
                  'assets/stitch/naqsh.webp',
                  color: V2.of(context).dark ? V2.of(context).ink : null,
                  height: 23,
                  semanticLabel: 'Naqsh',
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
