import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'package:darmalton_pharmacy/src/features/auth/email_action_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/onboarding_screen.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/google_identity_service.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/auth/auth_components.dart';
import 'package:darmalton_pharmacy/src/features/auth/auth_copy.dart';
import 'package:darmalton_pharmacy/src/features/auth/login_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/register_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/welcome_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/stitch_symbols.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class UiAuth extends AuthController {
  int submissions = 0;
  int googleCalls = 0;
  Map<String, dynamic>? registration;
  Object? failure;
  Completer<void>? pending;
  @override
  Future<User?> build() async => null;
  @override
  Future<void> login(String email, String password) async {
    submissions++;
    state = const AsyncLoading();
    await pending?.future;
    state = AsyncError(
      failure ?? const ApiException('Invalid', statusCode: 401),
      StackTrace.current,
    );
  }

  @override
  Future<void> register(Map<String, dynamic> data) async {
    submissions++;
    registration = data;
    state = AsyncError(
      failure ?? const ApiException('Invalid', statusCode: 400),
      StackTrace.current,
    );
  }

  @override
  Future<void> loginWithGoogle() async {
    googleCalls++;
    state = AsyncError(
      failure ??
          const GoogleIdentityException(
            'Cancelled',
            kind: GoogleIdentityFailure.cancelled,
          ),
      StackTrace.current,
    );
  }
}

class UiSettings extends AppSettingsController {
  UiSettings(this.language);
  final String language;
  AppSettings? persisted;
  @override
  Future<AppSettings> build() async => AppSettings(languageCode: language);
  @override
  Future<void> save(AppSettings next) async {
    persisted = next;
    state = AsyncData(next);
  }
}

class UiGuestStore implements GuestSessionStore {
  bool seen = false;
  @override
  Future<bool> hasSeenAccountPrompt() async => seen;
  @override
  Future<void> markAccountPromptSeen() async => seen = true;
  @override
  Future<List<GuestCartEntry>> loadCart() async => const [];
  @override
  Future<void> saveCart(List<GuestCartEntry> entries) async {}
}

class UiHarness {
  UiHarness({
    this.language = 'en',
    this.register = false,
    this.welcome = false,
    String? initialLocation,
  }) {
    settings = UiSettings(language);
    container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(() => auth),
        appSettingsProvider.overrideWith(() => settings),
        guestSessionStoreProvider.overrideWithValue(guest),
      ],
    );
    router = GoRouter(
      initialLocation:
          initialLocation ??
          (welcome
              ? '/welcome'
              : register
              ? '/register'
              : '/login'),
      routes: [
        GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => const OnboardingScreen(),
        ),
        GoRoute(
          path: '/account/email/:stage',
          builder: (_, s) => EmailActionScreen(
            key: ValueKey(s.uri),
            stage: s.pathParameters['stage']!,
            mode: s.uri.queryParameters['mode'] ?? '',
            email: s.uri.queryParameters['email'] ?? '',
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, s) =>
              LoginScreen(returnTo: s.uri.queryParameters['returnTo']),
        ),
        GoRoute(
          path: '/register',
          builder: (_, s) =>
              RegisterScreen(returnTo: s.uri.queryParameters['returnTo']),
        ),
        GoRoute(
          path: '/catalogue',
          builder: (_, _) => const Scaffold(body: Text('PUBLIC HOME')),
        ),
        GoRoute(
          path: '/settings/help',
          builder: (_, _) => const Scaffold(body: Text('REAL HELP ROUTE')),
        ),
      ],
    );
  }
  final String language;
  final bool register;
  final bool welcome;
  final auth = UiAuth();
  final guest = UiGuestStore();
  late final UiSettings settings;
  late final ProviderContainer container;
  late final GoRouter router;
  Widget get widget =>
      UncontrolledProviderScope(container: container, child: _UiApp(router));
  void dispose() {
    router.dispose();
    container.dispose();
  }
}

class _UiApp extends ConsumerWidget {
  const _UiApp(this.router);
  final GoRouter router;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appSettingsProvider).value?.languageCode ?? 'en';
    return MaterialApp.router(
      routerConfig: router,
      theme: buildV2Theme(),
      darkTheme: buildV2Theme(brightness: Brightness.dark),
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('fa'), Locale('ps', 'AF')],
      localizationsDelegates: const [
        PashtoControlsDelegate(),
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: _stitchCaptureDir.isEmpty
          ? null
          : (_, child) => RepaintBoundary(key: _stitchCaptureKey, child: child),
    );
  }
}

Future<void> pump(WidgetTester tester, UiHarness harness) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(harness.dispose);
  await tester.pumpWidget(harness.widget);
  await tester.pumpAndSettle();
}

const _stitchCaptureDir = String.fromEnvironment('AUTH_FRAME_OUTPUT');
const _stitchCaptureKey = ValueKey('auth-frame-evidence');

void main() {
  if (_stitchCaptureDir.isNotEmpty) {
    setUpAll(() async {
      final font = FontLoader('Vazirmatn');
      for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        font.addFont(rootBundle.load('assets/fonts/Vazirmatn-$name.ttf'));
      }
      await font.load();
      await (FontLoader(
        'StitchSymbols',
      )..addFont(rootBundle.load('assets/fonts/StitchSymbols.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    testWidgets('capture the Stitch authentication states', (tester) async {
      final h = UiHarness(language: 'fa', initialLocation: '/onboarding');
      await pump(tester, h);
      tester.view.physicalSize = const Size(390, 884);
      await tester.runAsync(() async {
        final context = tester.element(find.byKey(_stitchCaptureKey));
        await Future.wait([
          for (final asset in [
            'wordmark',
            'welcome',
            'onboarding-1',
            'onboarding-2',
            'onboarding-3',
          ])
            precacheImage(AssetImage('assets/stitch/$asset.webp'), context),
          precacheImage(
            const AssetImage('assets/branding/google-g.png'),
            context,
          ),
        ]);
      });
      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(_stitchCaptureKey),
          );
          final image = await boundary.toImage();
          try {
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            final output = await Directory(
              _stitchCaptureDir,
            ).create(recursive: true);
            await File(
              '${output.path}/$name.png',
            ).writeAsBytes(png.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      for (final n in [1, 2, 3]) {
        await capture('onboarding-$n');
        await tester.tap(find.byKey(const Key('onboarding-next')));
        await tester.pumpAndSettle();
      }
      await capture('welcome');
      const reviewEmail = 'ahmad.farhad@example.af';
      final snapshots = {
        'register': '/register',
        'login': '/login',
        'forgot': '/account/email/forgot',
        'new-password': '/account/email/new',
        'recovery-sent': '/account/email/sent?email=$reviewEmail',
        'email-check': '/account/email/pending?email=$reviewEmail',
        'email-verified': '/account/email/verified',
        'verification-expired': '/account/email/expired?mode=verify',
        'recovery-expired': '/account/email/expired?mode=reset',
        'password-changed': '/account/email/reset-done',
      };
      for (final entry in snapshots.entries) {
        h.router.go(entry.value);
        await tester.pumpAndSettle();
        switch (entry.key) {
          case 'register':
            await tester.enterText(
              find.byKey(const Key('auth-first-name')),
              'احمد فرهاد',
            );
            await tester.enterText(
              find.byKey(const Key('auth-email')),
              reviewEmail,
            );
          case 'login':
            await tester.enterText(
              find.byKey(const Key('auth-email')),
              reviewEmail,
            );
            await tester.enterText(
              find.byKey(const Key('auth-password')),
              'Canvas2026',
            );
          case 'forgot':
            await tester.enterText(
              find.byType(TextFormField).first,
              reviewEmail,
            );
          case 'new-password':
            await tester.enterText(
              find.byType(TextFormField).at(0),
              'Canvas2026',
            );
            await tester.enterText(
              find.byType(TextFormField).at(1),
              'Canvas2026',
            );
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await capture(entry.key);
      }
      h.router.go('/login');
      await tester.pumpAndSettle();
      final emailField = find.byKey(const Key('auth-email'));
      final passwordField = find.byKey(const Key('auth-password'));
      final submit = find.byKey(const Key('auth-submit'));
      await tester.enterText(emailField, reviewEmail);
      await tester.enterText(passwordField, 'Canvas2026');
      await tester.tap(submit);
      await capture('auth-validation');
      await tester.enterText(emailField, 'example.af');
      await tester.tap(submit);
      await capture('auth-invalid-email');
      await tester.enterText(emailField, reviewEmail);
      h.auth.failure = const ApiException(
        'Verification required',
        statusCode: 403,
        code: 'email_not_verified',
      );
      await tester.tap(submit);
      await capture('auth-unverified-login');
      h.auth.failure = null;
      await tester.tap(find.byKey(const Key('google-auth-button')));
      await capture('auth-google-cancelled');
      h.router.go('/account/email/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Canvas2026');
      await tester.enterText(find.byType(TextFormField).at(1), 'Different2026');
      await tester.tap(submit);
      await capture('auth-password-mismatch');
    });
  }
  test('Dari account copy uses the original Darmalton wordmark spelling', () {
    const fa = AuthCopy('fa');
    for (final body in [
      fa.createBody,
      fa.newCustomer,
      fa.recoveryUnavailable,
    ]) {
      expect(body, contains('درملتون'));
    }
  });

  testWidgets(
    'English introduction keeps sentence punctuation in reading order',
    (tester) async {
      final h = UiHarness(initialLocation: '/onboarding');
      await pump(tester, h);
      final sentence = find.textContaining(
        'clear product details and pricing.',
      );
      expect(tester.widget<Text>(sentence).textDirection, TextDirection.ltr);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.textContaining('manage your orders and prescriptions.'),
            )
            .textDirection,
        TextDirection.ltr,
      );
    },
  );

  for (final language in ['en', 'fa']) {
    final copy = AuthCopy(language);
    test(
      '$language Google verification errors do not become password errors',
      () {
        for (final code in [
          'invalid_google_token',
          'google_challenge_invalid',
        ]) {
          final message = copy.apiError(
            ApiException('Raw backend English', statusCode: 401, code: code),
          );
          expect(message, copy.googleFailure);
          expect(message, isNot(copy.invalidCredentials));
          expect(message, isNot(contains('Raw backend English')));
        }
        expect(
          copy.apiError(
            const ApiException(
              'Unrecognized Google failure',
              statusCode: 400,
              code: 'google_new_provider_error',
            ),
          ),
          copy.googleFailure,
        );
      },
    );
    test(
      '$language configuration, account restrictions and linking have distinct localized guidance',
      () {
        const codes = {
          'google_sign_in_unavailable': 503,
          'google_auth_not_configured': 503,
          'google_email_unverified': 401,
          'inactive_account': 401,
          'google_customer_required': 401,
          'google_link_required': 409,
        };
        final expected = {
          'google_sign_in_unavailable': copy.googleUnavailable,
          'google_auth_not_configured': copy.googleConfiguration,
          'google_email_unverified': copy.googleEmailUnverified,
          'inactive_account': copy.inactiveAccount,
          'google_customer_required': copy.customerRequired,
          'google_link_required': copy.existingEmailConflict,
        };
        for (final entry in codes.entries) {
          final message = copy.apiError(
            ApiException(
              'Raw backend English',
              statusCode: entry.value,
              code: entry.key,
            ),
          );
          expect(message, expected[entry.key]);
          expect(message, isNot(copy.invalidCredentials));
          expect(message, isNot(contains('Raw backend English')));
        }
        if (language == 'fa') {
          expect(
            expected.values.every(
              (message) => RegExp(r'[\u0600-\u06FF]').hasMatch(message),
            ),
            isTrue,
          );
        }
      },
    );
  }
  testWidgets(
    'photographic welcome offers guest access without authentication',
    (tester) async {
      final h = UiHarness(welcome: true);
      await pump(tester, h);
      expect(find.byKey(const Key('welcome-photo')), findsOneWidget);
      expect(find.byKey(const Key('google-auth-button')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('welcome-guest')));
      await tester.tap(find.byKey(const Key('welcome-guest')));
      await tester.pumpAndSettle();
      expect(h.guest.seen, isTrue);
      expect(h.auth.submissions, 0);
      expect(h.auth.googleCalls, 0);
      expect(find.text('PUBLIC HOME'), findsOneWidget);
    },
  );
  for (final language in ['en', 'fa']) {
    testWidgets('$language guest exits stacked welcome and Auth modes', (
      tester,
    ) async {
      final h = UiHarness(welcome: true, language: language);
      await pump(tester, h);
      await tester.ensureVisible(find.byKey(const Key('auth-submit')));
      await tester.tap(find.byKey(const Key('auth-submit')));
      await tester.pumpAndSettle();
      final mode = find.descendant(
        of: find.byType(AuthModeSwitch),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('auth-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('auth-back')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('welcome-guest')));
      await tester.tap(find.byKey(const Key('welcome-guest')));
      await tester.pumpAndSettle();
      expect(find.text('PUBLIC HOME'), findsOneWidget);
      expect(h.auth.submissions, 0);
      expect(h.auth.googleCalls, 0);
    });
    testWidgets('$language fixed Back and email-first sign-in', (tester) async {
      final h = UiHarness(language: language);
      await pump(tester, h);
      final back = find.byKey(const Key('auth-back'));
      expect(
        tester.getCenter(back).dx,
        language == 'en' ? lessThan(60) : greaterThan(330),
      );
      final icon = tester.widget<Icon>(
        find.descendant(of: back, matching: find.byType(Icon)).first,
      );
      expect(icon.icon, StitchSymbols.chevronLeft);
      expect(icon.icon!.matchTextDirection, isTrue);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(
        tester.getTopLeft(find.byKey(const Key('google-auth-button'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const Key('auth-email'))).dy),
      );
      expect(
        find.text(language == 'en' ? 'Email address' : 'آدرس ایمیل'),
        findsOneWidget,
      );
      expect(find.textContaining('Email or phone'), findsNothing);
      await tester.tap(find.byKey(const Key('auth-password-visibility')));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('auth-password')),
                matching: find.byType(TextField),
              ),
            )
            .obscureText,
        isFalse,
      );
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('PUBLIC HOME'), findsOneWidget);
    });
  }

  for (final language in ['fa', 'en']) {
    testWidgets(
      '$language rejected email is shown on the field and clears after editing',
      (tester) async {
        final h = UiHarness(register: true, language: language);
        h.auth.failure = const ApiException(
          'Please correct the highlighted fields.',
          statusCode: 400,
          fields: {
            'email': ['A user with this email already exists.'],
          },
        );
        await pump(tester, h);
        final email = find.byKey(const Key('auth-email'));
        await tester.enterText(email, 'duplicate@example.test');
        await tester.enterText(
          find.byKey(const Key('auth-password')),
          'ValidPass123!',
        );
        await tester.ensureVisible(find.byKey(const Key('auth-terms')));
        await tester.tap(find.byKey(const Key('auth-terms')));
        await tester.pump();
        final submit = find.byKey(const Key('auth-submit'));
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        final copy = AuthCopy(language);
        expect(
          find.descendant(
            of: email,
            matching: find.text(copy.existingEmailConflict),
          ),
          findsOneWidget,
        );
        expect(find.byType(AuthFeedback), findsNothing);
        await tester.enterText(email, 'different@example.test');
        await tester.pump();
        expect(find.text(copy.existingEmailConflict), findsNothing);
      },
    );

    test('$language sign-in throttling explains how to retry', () {
      final copy = AuthCopy(language);
      final message = copy.error(
        const ApiException(
          'Request was throttled. Expected available in 5 seconds.',
          statusCode: 429,
        ),
      );
      expect(
        message,
        language == 'en'
            ? 'Please wait a moment and try again.'
            : 'لطفاً کمی صبر کنید و دوباره کوشش کنید.',
      );
    });
  }
  testWidgets(
    'optional registration fields do not prevent real required-field submission',
    (tester) async {
      final h = UiHarness(register: true);
      await pump(tester, h);
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        'customer@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        'ValidPass123!',
      );
      await tester.ensureVisible(find.byKey(const Key('auth-terms')));
      await tester.tap(find.byKey(const Key('auth-terms')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('auth-submit')));
      await tester.tap(find.byKey(const Key('auth-submit')));
      await tester.pumpAndSettle();
      expect(h.auth.registration, {
        'preferred_language': 'en',
        'first_name': '',
        'email': 'customer@example.test',
        'password': 'ValidPass123!',
      });
    },
  );

  testWidgets(
    'pending sign-in prevents duplicate submission and error preserves safe values',
    (tester) async {
      final h = UiHarness();
      h.auth.pending = Completer<void>();
      await pump(tester, h);
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        'customer@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        'ValidPass123!',
      );
      await tester.tap(find.byKey(const Key('auth-submit')));
      await tester.pump();
      expect(h.auth.submissions, 1);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('auth-submit')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('auth-email')))
            .enabled,
        isFalse,
      );
      h.auth.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('The email or password is incorrect.'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('auth-email')))
            .controller!
            .text,
        'customer@example.test',
      );
    },
  );

  testWidgets(
    'Google cancellation uses neutral feedback and leaves normal sign-in available',
    (tester) async {
      final h = UiHarness();
      await pump(tester, h);
      await tester.tap(find.byKey(const Key('google-auth-button')));
      await tester.pumpAndSettle();
      expect(h.auth.googleCalls, 1);
      expect(
        tester.widget<AuthFeedback>(find.byType(AuthFeedback)).isError,
        isFalse,
      );
      expect(find.textContaining('was cancelled'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('auth-submit')))
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'recovery opens the email request form without claiming success',
    (tester) async {
      final h = UiHarness();
      await pump(tester, h);
      await tester.tap(find.byKey(const Key('auth-recovery')));
      await tester.pumpAndSettle();
      expect(find.byType(EmailActionScreen), findsOneWidget);
      expect(find.text('Send link'), findsOneWidget);
      h.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    },
  );

  testWidgets(
    'language choices persist through the existing settings controller',
    (tester) async {
      final h = UiHarness();
      await pump(tester, h);
      h.router.go('/onboarding');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('auth-language-fa')));
      await tester.tap(find.byKey(const Key('auth-language-fa')));
      await tester.pumpAndSettle();
      expect(h.settings.persisted!.languageCode, 'fa');
      expect(find.text('بعدی'), findsOneWidget);
      h.router.go('/login');
      await tester.pumpAndSettle();
      expect(find.text('آدرس ایمیل'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byKey(const Key('auth-email')))),
        TextDirection.rtl,
      );
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('auth-email')),
                matching: find.byType(TextField),
              ),
            )
            .textDirection,
        TextDirection.ltr,
      );
    },
  );

  testWidgets(
    'registration remains scrollable with enlarged text and keyboard insets',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      final h = UiHarness(register: true);
      await pump(tester, h);
      await tester.ensureVisible(find.byKey(const Key('auth-submit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomRight(find.byKey(const Key('auth-submit'))).dy,
        lessThanOrEqualTo(544),
      );
    },
  );
}
