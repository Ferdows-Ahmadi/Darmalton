import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localized_text.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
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
        context.go(welcome ? '/welcome' : '/catalogue');
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFE7EFFF)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DarmaltonWordmark(height: 72),
            const SizedBox(height: 20),
            const Text(
              'داروخانه آنلاین شما',
              style: TextStyle(color: V2.muted, fontSize: 16),
            ),
            const SizedBox(height: 28),
            SizedBox.square(
              dimension: 28,
              child: MediaQuery.disableAnimationsOf(context)
                  ? const Icon(Icons.hourglass_empty_rounded, color: V2.action)
                  : const CircularProgressIndicator(strokeWidth: 3),
            ),
          ],
        ),
      ),
    ),
  );
}
