import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/google_identity_service.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/auth/login_screen.dart';
import 'package:darmalton_pharmacy/src/features/profile/account_data.dart';
import 'package:darmalton_pharmacy/src/features/profile/profile_screen.dart';
import 'package:darmalton_pharmacy/src/features/profile/profile_edit_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:dio/dio.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/stitch_symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

Map<String, dynamic> profile({
  String id = 'customer',
  String first = 'Ahmad',
  String last = 'Ahmadi',
  String? phone = '+93700123456',
}) => {
  'id': id,
  'email': 'customer@example.test',
  'first_name': first,
  'last_name': last,
  'phone': phone,
  'role': 'CUSTOMER',
  'preferred_language': 'en',
};

class Auth extends AuthController {
  Auth(this.user);
  final User? user;
  @override
  Future<User?> build() async => user;
  void replace(User? user) => state = AsyncData(user);
}

class Api extends ApiClient {
  @override
  Future<Set<String>> syncFavoriteIds(
    String owner, {
    Set<String> add = const {},
    Set<String> remove = const {},
  }) async => const {};

  @override
  Future<void> revokeRefreshToken() async {}
  final gets = <String>[];
  final patches = <Map<String, dynamic>>[];
  int count = 27, cleared = 0;
  ApiException? failure;
  Completer<void>? gate;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    gets.add(path);
    if (path == '/orders/' || path == '/prescriptions/') {
      expect(query, {'page_size': 1});
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        data: {'count': path == '/orders/' ? 12 : 5, 'results': []} as T,
      );
    }
    expect(path, '/notifications/');
    expect(query, {'unread': 'true'});
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {'count': count, 'results': List.generate(12, (_) => {})} as T,
    );
  }

  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) async {
    expect(path, '/auth/me/');
    final values = Map<String, dynamic>.from(data as Map);
    patches.add(values);
    if (gate != null) await gate!.future;
    if (failure != null) throw failure!;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {...profile(), ...values} as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    expect(path, '/auth/login/');
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {'user': profile(), 'access': 'test', 'refresh': 'test'} as T,
    );
  }

  @override
  Future<void> saveTokens(Map<String, dynamic> tokens) async {}
  @override
  Future<void> clearTokens() async {
    cleared++;
  }
}

class Cache extends LocalCacheStore {
  Map<String, dynamic> settings = {'language_code': 'en'};
  final cleared = <String>[];
  @override
  Future<Map<String, dynamic>> readSettings() async => settings;
  @override
  Future<void> writeSettings(Map<String, dynamic> value) async {
    settings = value;
  }

  @override
  Future<void> clearPrivateCache(String id) async {
    cleared.add(id);
  }
}

class Google implements GoogleIdentityService {
  int cleared = 0;
  @override
  bool get isConfigured => false;
  @override
  Future<String> authenticate() async => throw UnimplementedError();
  @override
  Future<void> signOut() async {
    cleared++;
  }
}

class Setup {
  Setup({
    String language = 'en',
    bool guest = false,
    String initial = '/profile',
    bool realLogin = false,
  }) {
    cache.settings = {'language_code': language};
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        authProvider.overrideWith(
          () => Auth(guest ? null : User.fromJson(profile())),
        ),
        localCacheProvider.overrideWithValue(cache),
        googleIdentityProvider.overrideWithValue(google),
      ],
    );
    router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
        GoRoute(
          path: '/settings/profile',
          builder: (_, _) => const ProfileEditScreen(),
        ),
        for (final p in [
          '/orders',
          '/addresses',
          '/prescription',
          '/favorites',
          '/notifications',
          '/settings',
          '/settings/contact',
          '/catalogue',
          '/origin',
        ])
          GoRoute(
            path: p,
            builder: (c, _) => Scaffold(
              body: TextButton(
                onPressed: () => c.pop(),
                child: Text('Destination $p'),
              ),
            ),
          ),
        GoRoute(
          path: '/login',
          builder: (_, s) => realLogin
              ? LoginScreen(returnTo: s.uri.queryParameters['returnTo'])
              : Scaffold(
                  body: Text(
                    'Sign in returns ${s.uri.queryParameters['returnTo']}',
                  ),
                ),
        ),
      ],
    );
  }
  final api = Api(), cache = Cache(), google = Google();
  late final ProviderContainer container;
  late final GoRouter router;
  Widget get widget =>
      UncontrolledProviderScope(container: container, child: _App(router));
  void dispose() {
    router.dispose();
    container.dispose();
  }
}

class _App extends ConsumerWidget {
  const _App(this.router);
  final GoRouter router;
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final language = ref.watch(appSettingsProvider).value?.languageCode ?? 'en';
    return MaterialApp.router(
      routerConfig: router,
      theme: buildV2Theme(),
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('fa'), Locale('ps', 'AF')],
      localizationsDelegates: const [
        PashtoControlsDelegate(),
        ...GlobalMaterialLocalizations.delegates,
      ],
    );
  }
}

Future<void> pump(WidgetTester t, Setup s) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(s.dispose);
  PackageInfo.setMockInitialValues(
    appName: 'Darmalton',
    packageName: 'test',
    version: '1.7.3',
    buildNumber: '42',
    buildSignature: 'test',
  );
  await t.pumpWidget(s.widget);
  await t.pumpAndSettle();
}

Future<void> tapKey(WidgetTester t, String key) async {
  if (find.byKey(Key(key)).evaluate().isEmpty &&
      find.byType(ListView).evaluate().isNotEmpty) {
    await t.drag(find.byType(ListView).first, const Offset(0, -620));
    await t.pumpAndSettle();
  }
  await Scrollable.ensureVisible(
    t.element(find.byKey(Key(key))),
    alignment: .4,
  );
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('initials use real Unicode names and never invent email initials', () {
    expect(accountInitials(User.fromJson(profile())), 'AA');
    expect(
      accountInitials(User.fromJson(profile(first: 'احمد', last: 'احمدی'))),
      'اا',
    );
    expect(accountInitials(User.fromJson(profile(first: '', last: ''))), '');
  });
  for (final language in ['en', 'fa']) {
    testWidgets(
      '$language account shows owner totals, one unread query and localized navigation',
      (t) async {
        final s = Setup(language: language);
        await pump(t, s);
        expect(find.text(language == 'en' ? '27' : '۲۷'), findsNWidgets(2));
        expect(
          s.api.gets,
          unorderedEquals(['/notifications/', '/orders/', '/prescriptions/']),
        );
        expect(find.text(language == 'en' ? '12' : '۱۲'), findsOneWidget);
        expect(find.text(language == 'en' ? '5' : '۵'), findsOneWidget);
        expect(find.byKey(const Key('nav-account')), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(
          t.getCenter(find.byKey(const Key('account-back'))).dx,
          language == 'en' ? lessThan(60) : greaterThan(330),
        );
        expect(
          t.getCenter(find.byKey(const Key('account-bell'))).dx,
          language == 'en' ? greaterThan(330) : lessThan(60),
        );
        final icon = t.widget<Icon>(
          find
              .descendant(
                of: find.byKey(const Key('account-back')),
                matching: find.byType(Icon),
              )
              .first,
        );
        expect(icon.icon, StitchSymbols.chevronLeft);
        expect(icon.icon!.matchTextDirection, isTrue);
        final chevron = t.widget<Icon>(
          find
              .descendant(
                of: find.byKey(const Key('account-addresses')),
                matching: find.byType(Icon),
              )
              .last,
        );
        expect(
          chevron.icon,
          language == 'en'
              ? Icons.chevron_right_rounded
              : Icons.chevron_left_rounded,
        );
        expect(chevron.textDirection, TextDirection.ltr);
        await t.drag(find.byType(ListView).first, const Offset(0, -750));
        await t.pumpAndSettle();
        expect(
          find.text('App version 1.7.3'),
          language == 'en' ? findsOneWidget : findsNothing,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('real installed package metadata is used', (t) async {
    final s = Setup();
    await pump(t, s);
    expect(await s.container.read(accountVersionProvider.future), '1.7.3');
  });
  testWidgets(
    'guest has no customer data or notification request and retains auth returnTo',
    (t) async {
      final s = Setup(guest: true);
      await pump(t, s);
      expect(s.api.gets, isEmpty);
      expect(find.text('customer@example.test'), findsNothing);
      expect(find.byKey(const Key('account-orders')), findsNothing);
      expect(find.byKey(const Key('account-signout')), findsNothing);
      expect(find.byKey(const Key('account-settings')), findsOneWidget);
      await t.tap(find.text('Sign in'));
      await t.pumpAndSettle();
      expect(find.text('Sign in returns /catalogue'), findsOneWidget);
    },
  );
  for (final (key, path) in [
    ('account-orders', '/orders'),
    ('account-addresses', '/addresses'),
    ('account-prescriptions', '/prescription'),
    ('account-favorites', '/favorites'),
    ('account-settings', '/settings'),
    ('account-support', '/settings/contact'),
  ]) {
    testWidgets('opens existing $path and pops back to Account', (t) async {
      final s = Setup();
      await pump(t, s);
      await tapKey(t, key);
      expect(s.router.state.uri.path, path);
      expect(
        s.router.state.uri.query,
        key == 'account-support' ? 'compose=1' : '',
      );
      await t.tap(find.text('Destination $path'));
      await t.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    });
  }
  testWidgets('notification return refreshes same row and bell count', (
    t,
  ) async {
    final s = Setup();
    await pump(t, s);
    await tapKey(t, 'account-notifications');
    s.api.count = 2;
    await t.tap(find.text('Destination /notifications'));
    await t.pumpAndSettle();
    expect(find.text('2'), findsNWidgets(2));
  });
  testWidgets('Account Back restores actual previous route', (t) async {
    final s = Setup(initial: '/origin');
    await pump(t, s);
    s.router.push('/profile');
    await t.pumpAndSettle();
    await tapKey(t, 'account-back');
    expect(s.router.state.uri.path, '/origin');
  });
  testWidgets('language reuses persistent AppSettings and backend preference', (
    t,
  ) async {
    final s = Setup();
    await pump(t, s);
    await tapKey(t, 'account-language');
    await t.tap(find.text('دری').first);
    await t.pumpAndSettle();
    expect(s.cache.settings['language_code'], 'fa');
    expect(s.api.patches, [
      {'preferred_language': 'fa'},
    ]);
    await t.drag(find.byType(ListView).first, const Offset(0, 700));
    await t.pumpAndSettle();
    expect(find.text('حساب کاربری من'), findsOneWidget);
  });
  testWidgets('Pashto choice persists and updates the account in RTL', (
    t,
  ) async {
    final s = Setup();
    await pump(t, s);
    await tapKey(t, 'account-language');
    await t.tap(find.byKey(const Key('settings-language-ps')));
    await t.pumpAndSettle();
    expect(s.cache.settings['language_code'], 'ps');
    expect(s.api.patches, [
      {'preferred_language': 'ps'},
    ]);
    await t.drag(find.byType(ListView).first, const Offset(0, 700));
    await t.pumpAndSettle();
    expect(find.text('زما حساب'), findsNWidgets(2));
    expect(
      Directionality.of(t.element(find.text('زما حساب').first)),
      TextDirection.rtl,
    );
  });
  testWidgets('guest language is stored without authenticated writes', (
    t,
  ) async {
    final s = Setup(guest: true);
    await pump(t, s);
    await tapKey(t, 'account-language');
    await t.tap(find.text('دری').first);
    await t.pumpAndSettle();
    expect(s.cache.settings['language_code'], 'fa');
    expect(s.api.patches, isEmpty);
  });
  testWidgets(
    'Edit has supported fields, read-only email, no camera/language or unchanged save',
    (t) async {
      final s = Setup();
      await pump(t, s);
      await tapKey(t, 'account-edit');
      expect(find.byType(TextFormField), findsNWidgets(4));
      expect(find.byIcon(Icons.camera_alt), findsNothing);
      expect(find.text('Default language'), findsNothing);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('account-save'))).onPressed,
        isNull,
      );
      expect(
        t
            .widget<TextField>(
              find.byWidgetPredicate((w) => w is TextField && w.readOnly),
            )
            .readOnly,
        isTrue,
      );
      await t.enterText(find.byKey(const Key('account-phone')), '0700 123 456');
      await t.pumpAndSettle();
      expect(
        t.widget<FilledButton>(find.byKey(const Key('account-save'))).onPressed,
        isNull,
      );
    },
  );
  testWidgets(
    'blank names allowed, optional phone, exact supported PATCH and confirmed summary refresh',
    (t) async {
      final s = Setup();
      await pump(t, s);
      await tapKey(t, 'account-edit');
      await t.enterText(find.byKey(const Key('account-first_name')), '');
      await t.enterText(find.byKey(const Key('account-last_name')), '');
      await t.enterText(find.byKey(const Key('account-phone')), '');
      await t.pumpAndSettle();
      await tapKey(t, 'account-save');
      expect(s.api.patches, [
        {'first_name': '', 'last_name': '', 'phone': ''},
      ]);
      expect(find.text('Profile updated.'), findsOneWidget);
      expect(s.container.read(authProvider).value?.firstName, '');
    },
  );
  for (final language in ['en', 'fa']) {
    testWidgets('$language invalid phone is inline and blocks submission', (
      t,
    ) async {
      final s = Setup(language: language);
      await pump(t, s);
      await tapKey(t, 'account-edit');
      await t.enterText(find.byKey(const Key('account-phone')), '123');
      await t.pumpAndSettle();
      expect(
        find.text(
          language == 'en'
              ? 'Enter a valid Afghan mobile number.'
              : 'شماره معتبر افغانستان را وارد کنید.',
        ),
        findsOneWidget,
      );
      expect(
        t.widget<FilledButton>(find.byKey(const Key('account-save'))).onPressed,
        isNull,
      );
      expect(s.api.patches, isEmpty);
    });
  }
  testWidgets(
    'server uniqueness failure is localized at phone and no false success',
    (t) async {
      final s = Setup();
      s.api.failure = const ApiException(
        'validation',
        statusCode: 400,
        fields: {
          'phone': ['user with this phone already exists.'],
        },
      );
      await pump(t, s);
      await tapKey(t, 'account-edit');
      await t.enterText(find.byKey(const Key('account-phone')), '+93700123457');
      await t.pumpAndSettle();
      await tapKey(t, 'account-save');
      expect(find.text('This phone number is already in use.'), findsOneWidget);
      expect(find.text('Profile updated.'), findsNothing);
      expect(s.container.read(authProvider).value?.phone, '+93700123456');
    },
  );
  testWidgets('pending save prevents duplicate submission and Back', (t) async {
    final s = Setup();
    s.api.gate = Completer<void>();
    await pump(t, s);
    await tapKey(t, 'account-edit');
    await t.enterText(find.byKey(const Key('account-first_name')), 'Updated');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('account-save')));
    await t.pump();
    expect(
      t.widget<FilledButton>(find.byKey(const Key('account-save'))).onPressed,
      isNull,
    );
    expect(
      t.widget<IconButton>(find.byKey(const Key('account-back'))).onPressed,
      isNull,
    );
    expect(s.api.patches.length, 1);
    s.api.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text('Updated Ahmadi'), findsOneWidget);
  });
  testWidgets(
    'cancel leaves session; confirm uses existing cleanup and guest-safe Account',
    (t) async {
      final s = Setup();
      await pump(t, s);
      await tapKey(t, 'account-signout');
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(s.api.cleared, 0);
      await tapKey(t, 'account-signout');
      await tapKey(t, 'account-confirm-signout');
      expect(s.api.cleared, 1);
      expect(s.google.cleared, 1);
      expect(s.cache.cleared, ['customer']);
      expect(s.api.patches, isEmpty);
      expect(find.text('Your account'), findsOneWidget);
      expect(s.router.state.uri.path, '/profile');
    },
  );
  test('late profile response cannot restore logged-out account', () async {
    final s = Setup();
    addTearDown(s.dispose);
    await s.container.read(authProvider.future);
    s.api.gate = Completer<void>();
    final pending = s.container
        .read(authProvider.notifier)
        .updateProfile(firstName: 'Late', lastName: 'Name', phone: '');
    final assertion = expectLater(pending, throwsA(isA<ApiException>()));
    await s.container.read(authProvider.notifier).logout();
    s.api.gate!.complete();
    await assertion;
    expect(s.container.read(authProvider).value, isNull);
  });
  testWidgets('signing in from the guest Account panel opens Home', (t) async {
    final s = Setup(guest: true, realLogin: true);
    await pump(t, s);
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byType(TextFormField).at(0),
      'customer@example.test',
    );
    await t.enterText(find.byType(TextFormField).at(1), 'Password123');
    await t.ensureVisible(find.byKey(const Key('auth-submit')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('auth-submit')));
    await t.pumpAndSettle();
    expect(s.router.state.uri.path, '/catalogue');
    expect(find.text('Destination /catalogue'), findsOneWidget);
  });
  testWidgets(
    'API name length rule is inline and prevents invalid submission',
    (t) async {
      final s = Setup();
      await pump(t, s);
      await tapKey(t, 'account-edit');
      await t.enterText(find.byKey(const Key('account-first_name')), 'x' * 151);
      await t.pumpAndSettle();
      expect(find.text('Use no more than 150 characters.'), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('account-save'))).onPressed,
        isNull,
      );
    },
  );
  testWidgets('small screen with enlarged text scrolls without overflow', (
    t,
  ) async {
    final s = Setup(language: 'fa');
    await pump(t, s);
    t.view.physicalSize = const Size(320, 700);
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('account-signout')), 200);
    await tapKey(t, 'account-signout');
    expect(t.takeException(), isNull);
    await t.tap(find.text('انصراف'));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, 1200));
    await t.pumpAndSettle();
    await tapKey(t, 'account-edit');
    expect(t.takeException(), isNull);
  });
}
