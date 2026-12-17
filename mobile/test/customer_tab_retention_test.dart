import 'package:darmalton_pharmacy/src/core/customer_navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
    'switching tabs retains the category search draft and mirrors the navigation',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/categories',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, nav) => nav,
            branches: [
              for (final tab in CustomerDestination.primary)
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: tab.route,
                      builder: (_, _) => Scaffold(
                        body: tab == CustomerDestination.categories
                            ? const TextField(key: Key('category-draft'))
                            : Text(tab.name),
                        bottomNavigationBar: V2Navigation(
                          destination: tab,
                          languageCode: 'fa',
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('category-draft')), 'آهن');
      final home = find.byKey(const Key('nav-home'));
      expect(
        tester.getCenter(home).dx,
        greaterThan(tester.getCenter(find.byKey(const Key('nav-account'))).dx),
      );
      await tester.tap(home);
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nav-categories')));
      await tester.pumpAndSettle();
      expect(find.text('آهن'), findsOneWidget);
      expect(find.byKey(const Key('nav-orders')), findsOneWidget);
      expect(find.byKey(const Key('nav-favorites')), findsOneWidget);
    },
  );
}
