import 'dart:async';
import 'package:darmalton_pharmacy/src/features/home/hero_preload.dart';
import 'package:darmalton_pharmacy/src/features/auth/onboarding_screen.dart';
import 'package:darmalton_pharmacy/src/core/auth_gate.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/auth/splash_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/login_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/register_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/welcome_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const authenticatedUser = User(
  id: 'user-id',
  email: 'customer@example.test',
  firstName: 'Customer',
  lastName: 'Test',
  role: 'CUSTOMER',
);

const authenticatedAdmin = User(
  id: 'admin-id',
  email: 'admin@example.test',
  firstName: 'Admin',
  lastName: 'Test',
  role: 'ADMIN',
);

class IdleAuthController extends AuthController {
  IdleAuthController(this.result);
  final Future<User?> result;
  @override
  Future<User?> build() => result;
}

class FixedAuthController extends AuthController {
  FixedAuthController(this.user);

  final User? user;

  @override
  Future<User?> build() async => user;
}

class SuccessfulAuthController extends AuthController {
  SuccessfulAuthController(this.result);

  final User result;

  @override
  Future<User?> build() async => null;

  @override
  Future<void> login(String email, String password) async {
    state = AsyncData(result);
  }

  @override
  Future<void> register(Map<String, dynamic> data) async {
    state = AsyncData(result);
  }
}

class MemoryGuestSessionStore implements GuestSessionStore {
  bool promptSeen = false;
  List<GuestCartEntry> entries = [];

  @override
  Future<bool> hasSeenAccountPrompt() async => promptSeen;

  @override
  Future<List<GuestCartEntry>> loadCart() async => [...entries];

  @override
  Future<void> markAccountPromptSeen() async => promptSeen = true;

  @override
  Future<void> saveCart(List<GuestCartEntry> entries) async {
    this.entries = [...entries];
  }
}

Widget splashHarness(User? user, {MemoryGuestSessionStore? guestStore}) {
  final router = GoRouter(
    initialLocation: '/splash',
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(
        path: '/catalogue',
        builder: (_, _) => const Scaffold(body: Text('خانه عمومی')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authProvider.overrideWith(() => FixedAuthController(user)),
      guestSessionStoreProvider.overrideWithValue(
        guestStore ?? (MemoryGuestSessionStore()..promptSeen = true),
      ),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

Widget authenticationHarness({
  required User result,
  required String initialLocation,
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, state) =>
            LoginScreen(returnTo: state.uri.queryParameters['returnTo']),
      ),
      GoRoute(
        path: '/register',
        builder: (_, state) =>
            RegisterScreen(returnTo: state.uri.queryParameters['returnTo']),
      ),
      GoRoute(
        path: '/catalogue',
        builder: (_, _) => const Scaffold(body: Text('HOME_DESTINATION')),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const Scaffold(body: Text('PROFILE_DESTINATION')),
      ),
      GoRoute(
        path: '/checkout',
        builder: (_, _) => const Scaffold(body: Text('CHECKOUT_DESTINATION')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authProvider.overrideWith(() => SuccessfulAuthController(result)),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      locale: const Locale('fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    ),
  );
}

Future<void> submitLogin(WidgetTester tester) async {
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'person@example.test',
  );
  await tester.enterText(find.byType(TextFormField).at(1), 'ValidPass123!');
  final submit = find.byKey(const Key('auth-submit'));
  expect(
    find.descendant(of: submit, matching: find.text('ورود به حساب')),
    findsOneWidget,
  );
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

class CheckoutContext extends StatefulWidget {
  const CheckoutContext({super.key});
  @override
  State<CheckoutContext> createState() => _CheckoutContextState();
}

class _CheckoutContextState extends State<CheckoutContext> {
  final note = TextEditingController();
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const Text('selected address: exact-address-id'),
        TextField(key: const Key('checkout-context-note'), controller: note),
        FilledButton(
          onPressed: () =>
              context.push(authenticationLocation('login', '/checkout')),
          child: const Text('AUTHENTICATE'),
        ),
      ],
    ),
  );
}

void main() {
  test('return destinations reject external and authentication loops', () {
    expect(
      safeReturnLocation('/checkout?step=address'),
      '/checkout?step=address',
    );
    expect(safeReturnLocation('https://attacker.test'), '/catalogue');
    expect(safeReturnLocation('//attacker.test/path'), '/catalogue');
    expect(safeReturnLocation('/login'), '/catalogue');
    expect(
      authenticationLocation('login', '/orders'),
      '/login?returnTo=%2Forders',
    );
  });

  testWidgets(
    'a settled splash advances on auth completion without waiting for another frame',
    (tester) async {
      await tester.runAsync(warmHomeHero);
      final session = Completer<User?>();
      final router = GoRouter(
        initialLocation: '/splash',
        routes: [
          GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const Scaffold(body: Text('READY')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => IdleAuthController(session.future)),
            guestSessionStoreProvider.overrideWithValue(
              MemoryGuestSessionStore()..promptSeen = true,
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/splash');
      session.complete(null);
      // No pump, lifecycle notification or input is allowed to wake up routing.
      await tester.idle();
      expect(router.routeInformationProvider.value.uri.path, '/catalogue');
      await tester.pumpAndSettle();
      expect(find.text('READY'), findsOneWidget);
    },
  );

  testWidgets('unauthenticated startup opens the public home', (tester) async {
    await tester.runAsync(warmHomeHero);
    await tester.pumpWidget(splashHarness(null));
    await tester.pumpAndSettle();
    expect(find.text('خانه عمومی'), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('authenticated startup also opens the public home', (
    tester,
  ) async {
    await tester.runAsync(warmHomeHero);
    await tester.pumpWidget(splashHarness(authenticatedUser));
    await tester.pumpAndSettle();
    expect(find.text('خانه عمومی'), findsOneWidget);
  });

  testWidgets(
    'first guest sees optional welcome once and returning guest opens Home',
    (tester) async {
      final store = MemoryGuestSessionStore();
      await tester.runAsync(warmHomeHero);
      await tester.pumpWidget(splashHarness(null, guestStore: store));
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('welcome-guest')));
      await tester.tap(find.byKey(const Key('welcome-guest')));
      await tester.pumpAndSettle();
      expect(store.promptSeen, isTrue);
      expect(find.text('خانه عمومی'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(warmHomeHero);
      await tester.pumpWidget(splashHarness(null, guestStore: store));
      await tester.pumpAndSettle();
      expect(find.text('خانه عمومی'), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
    },
  );

  testWidgets('authenticated startup never shows a fresh guest welcome', (
    tester,
  ) async {
    final store = MemoryGuestSessionStore();
    await tester.runAsync(warmHomeHero);
    await tester.pumpWidget(
      splashHarness(authenticatedUser, guestStore: store),
    );
    await tester.pumpAndSettle();
    expect(find.text('خانه عمومی'), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(store.promptSeen, isFalse);
  });

  testWidgets(
    'Splash handles an auth provider that was settled before mounting',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(
            () => FixedAuthController(authenticatedUser),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      await tester.runAsync(warmHomeHero);
      final router = GoRouter(
        initialLocation: '/splash',
        routes: [
          GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const Scaffold(body: Text('SETTLED HOME')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SETTLED HOME'), findsOneWidget);
    },
  );

  testWidgets(
    'contextual sign-in pops back to the same mounted Checkout state',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/checkout',
        routes: [
          GoRoute(
            path: '/checkout',
            builder: (_, _) => const CheckoutContext(),
          ),
          GoRoute(
            path: '/login',
            builder: (_, s) =>
                LoginScreen(returnTo: s.uri.queryParameters['returnTo']),
          ),
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const Scaffold(body: Text('HOME_DESTINATION')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => SuccessfulAuthController(authenticatedUser),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final original = tester.state(find.byType(CheckoutContext));
      await tester.enterText(
        find.byKey(const Key('checkout-context-note')),
        'Leave at the door',
      );
      await tester.tap(find.text('AUTHENTICATE'));
      await tester.pumpAndSettle();
      await submitLogin(tester);
      expect(tester.state(find.byType(CheckoutContext)), same(original));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('checkout-context-note')))
            .controller!
            .text,
        'Leave at the door',
      );
      expect(find.text('selected address: exact-address-id'), findsOneWidget);
      expect(find.text('HOME_DESTINATION'), findsNothing);
    },
  );

  testWidgets('normal customer login always opens Home', (tester) async {
    await tester.pumpWidget(
      authenticationHarness(
        result: authenticatedUser,
        initialLocation: '/login',
      ),
    );
    await tester.pumpAndSettle();
    await submitLogin(tester);
    expect(find.text('HOME_DESTINATION'), findsOneWidget);
    expect(find.text('PROFILE_DESTINATION'), findsNothing);
  });

  testWidgets('normal staff login in the customer app also opens Home', (
    tester,
  ) async {
    await tester.pumpWidget(
      authenticationHarness(
        result: authenticatedAdmin,
        initialLocation: '/login',
      ),
    );
    await tester.pumpAndSettle();
    await submitLogin(tester);
    expect(find.text('HOME_DESTINATION'), findsOneWidget);
    expect(find.text('PROFILE_DESTINATION'), findsNothing);
  });

  testWidgets('login prompted by a protected route preserves that route', (
    tester,
  ) async {
    await tester.pumpWidget(
      authenticationHarness(
        result: authenticatedUser,
        initialLocation: '/login?returnTo=%2Fcheckout',
      ),
    );
    await tester.pumpAndSettle();
    await submitLogin(tester);
    expect(find.text('CHECKOUT_DESTINATION'), findsOneWidget);
  });

  testWidgets('normal registration opens Home', (tester) async {
    await tester.pumpWidget(
      authenticationHarness(
        result: authenticatedUser,
        initialLocation: '/register',
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Customer');
    await tester.enterText(fields.at(1), 'customer@example.test');
    await tester.enterText(fields.at(2), 'ValidPass123!');
    await tester.ensureVisible(find.byKey(const Key('auth-terms')));
    await tester.tap(find.byKey(const Key('auth-terms')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('HOME_DESTINATION'), findsOneWidget);
  });

  testWidgets('protected action explains authentication and preserves intent', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => FixedAuthController(null))],
        child: const MaterialApp(
          locale: Locale('fa'),
          supportedLocales: [Locale('fa'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: ProtectedRoute(
            destination: '/checkout',
            child: Scaffold(body: Text('پرداخت خصوصی')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('برای ادامه وارد حساب شوید'), findsOneWidget);
    expect(find.text('پرداخت خصوصی'), findsNothing);
    expect(find.text('ورود'), findsOneWidget);
    expect(find.text('ایجاد حساب'), findsOneWidget);
  });

  testWidgets('protected action renders complete English account guidance', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => FixedAuthController(null))],
        child: const MaterialApp(
          home: ProtectedRoute(
            destination: '/checkout',
            child: Scaffold(body: Text('PRIVATE_CHECKOUT')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(
      find.text(
        'Browsing is open; this section needs your personal account information.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Back to Home'), findsOneWidget);
    expect(find.text('PRIVATE_CHECKOUT'), findsNothing);
  });

  test('first-time prompt is persisted and appears once', () async {
    final store = MemoryGuestSessionStore();
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(() => FixedAuthController(null)),
        guestSessionStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(guestAccountPromptProvider.future), isTrue);
    await container.read(guestAccountPromptProvider.notifier).markSeen();
    expect(container.read(guestAccountPromptProvider).value, isFalse);

    container.invalidate(guestAccountPromptProvider);
    expect(await container.read(guestAccountPromptProvider.future), isFalse);
  });

  test('first-time prompt is suppressed for authenticated users', () async {
    final store = MemoryGuestSessionStore();
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(() => FixedAuthController(authenticatedUser)),
        guestSessionStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(guestAccountPromptProvider.future), isFalse);
    expect(store.promptSeen, isFalse);
  });

  test('guest money calculations stay exact in minor units', () {
    expect(moneyToMinorUnits('120.50'), 12050);
    expect(minorUnitsToMoney(12050 * 3), '361.50');
  });
}
