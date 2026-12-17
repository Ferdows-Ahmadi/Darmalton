import 'package:darmalton_pharmacy/src/core/home_back.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
    'Android Back returns to Home from a nested route and exits only inside the two-second window',
    (tester) async {
      var exits = 0;
      final messages = GlobalKey<ScaffoldMessengerState>();
      final platform = tester.binding.defaultBinaryMessenger;
      platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.pop') exits++;
        return null;
      });
      addTearDown(
        () => platform.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final saving = ValueNotifier(false);
      addTearDown(saving.dispose);
      final router = GoRouter(
        initialLocation: '/catalogue',
        routes: [
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: '/profile',
            builder: (_, _) => const Scaffold(body: Text('Profile')),
          ),
          GoRoute(
            path: '/checkout',
            builder: (_, _) => ValueListenableBuilder(
              valueListenable: saving,
              builder: (_, hold, _) => SavingPopScope(
                saving: hold,
                canPop: !hold,
                child: const Scaffold(body: Text('Payment')),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        AndroidHomeBack(
          navigator: router.routerDelegate.navigatorKey,
          messenger: messages,
          prompt: 'Press Back again to close the app.',
          atHome: () =>
              !router.canPop() && router.state.uri.path == '/catalogue',
          goHome: () => router.go('/catalogue'),
          child: MaterialApp.router(
            routerConfig: router,
            scaffoldMessengerKey: messages,
            onNavigationNotification: AndroidHomeBack.handleNavigation,
          ),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/profile');
      await tester.pumpAndSettle();
      router.push('/checkout');
      saving.value = true;
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Payment'), findsOneWidget);
      saving.value = false;
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(exits, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(exits, 1);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Press Back again to close the app.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exits, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
