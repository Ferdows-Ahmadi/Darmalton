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

  @override
  void initState() {
    super.initState();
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
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      var welcome = false;
      if (auth.hasValue && auth.value == null) {
        try {
          welcome = await ref.read(guestAccountPromptProvider.future);
        } catch (_) {
          // A preference-storage failure must never become a login wall.
        }
      }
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
    backgroundColor: V2.brand,
    body: SafeArea(
      child: Stack(
        children: [
          Center(
            child: Image.asset(
              'assets/stitch/wordmark.webp',
              color: V2.wordmark,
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
                Text(
                  Localizations.localeOf(context).languageCode == 'en'
                      ? 'A product by'
                      : 'محصولی از',
                  style: const TextStyle(color: V2.muted, fontSize: 11),
                ),
                const SizedBox(height: 8),
                ColoredBox(
                  color: V2.imageSurface,
                  child: Image.asset(
                    'assets/stitch/naqsh.webp',
                    height: 23,
                    semanticLabel: 'Naqsh',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
