import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/auth_gate.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_category_presentation.dart';
import 'package:flutter/material.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class GuestAuth extends AuthController {
  @override
  Future<User?> build() async => null;
}

class EnglishSettings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

void main() {
  test(
    'Home category aliases preserve supplied Dari and unknown backend names',
    () {
      const known = Category(
        id: 'one',
        name: 'Antibiotic',
        nameDari: '',
        slug: 'antibiotic',
      );
      const translated = Category(
        id: 'two',
        name: 'Antibiotic',
        nameDari: 'نام دری',
        slug: 'antibiotic',
      );
      const unknown = Category(
        id: 'three',
        name: 'Unmapped category',
        nameDari: '',
        slug: 'unmapped',
      );
      DariStrings.configure('fa');
      addTearDown(() => DariStrings.configure('fa'));
      expect(homeCategoryLabel(known), 'آنتی‌بیوتیک');
      expect(homeCategoryLabel(translated), 'نام دری');
      expect(homeCategoryLabel(unknown), unknown.name);
      DariStrings.configure('en');
      expect(homeCategoryLabel(known), 'Antibiotics');
    },
  );

  test('shared destinations map descendants to their intended parent', () {
    expect(CustomerDestination.primary.map((d) => d.route), [
      '/catalogue',
      '/categories',
      '/prescription',
      '/orders',
      '/profile',
    ]);
    expect(
      CustomerDestination.forPath('/orders/one'),
      CustomerDestination.orders,
    );
    expect(
      CustomerDestination.forPath('/notifications'),
      CustomerDestination.account,
    );
    expect(
      CustomerDestination.forPath('/settings/profile'),
      CustomerDestination.account,
    );
    expect(
      CustomerDestination.forPath('/medicines/one'),
      CustomerDestination.categories,
    );
    expect(
      CustomerDestination.forPath('/prescription?medicineId=one'),
      CustomerDestination.prescriptions,
    );
    expect(CustomerDestination.forPath('/checkout'), CustomerDestination.cart);
  });

  testWidgets(
    'all primary destinations navigate with one bar and correct selection',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/catalogue',
        routes: [
          for (final d in CustomerDestination.primary)
            GoRoute(
              path: d.route,
              builder: (_, _) =>
                  MainScaffold(destination: d, child: Text('BODY ${d.name}')),
            ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appSettingsProvider.overrideWith(EnglishSettings.new)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      for (final d in CustomerDestination.primary) {
        await tester.tap(find.byKey(ValueKey('nav-${d.name}')));
        await tester.pumpAndSettle();
        expect(find.text('BODY ${d.name}'), findsOneWidget);
        expect(find.byType(V2Navigation), findsOneWidget);
        expect(
          tester
              .widget<V2Navigation>(find.byType(V2Navigation))
              .destination,
          d,
        );
      }
    },
  );

  testWidgets('guest prescription gate retains exact query through sign-in', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final router = GoRouter(
      initialLocation: '/prescription?medicineId=exact-sku',
      routes: [
        GoRoute(
          path: '/prescription',
          builder: (_, state) => ProtectedRoute(
            destination: state.uri.toString(),
            child: const Text('PRIVATE'),
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, state) => Text(state.uri.queryParameters['returnTo']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(GuestAuth.new),
          appSettingsProvider.overrideWith(EnglishSettings.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE'), findsNothing);
    expect(find.byType(V2Navigation), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('/prescription?medicineId=exact-sku'), findsOneWidget);
  });
}
