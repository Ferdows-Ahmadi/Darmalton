import 'package:darmalton_pharmacy/src/app.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/customer_navigation.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/pashto.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/auth/auth_copy.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_category_presentation.dart';
import 'package:darmalton_pharmacy/src/features/settings/settings_screen.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/money.dart';
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'auth_v2_test.dart' show UiAuth;

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => DariStrings.configure('fa'));
  test(
    'round-trips preferences in secure storage across controller lifetimes',
    () async {
      final store = LocalCacheStore();
      await store.writeSettings({
        'language_code': 'ps-AF',
        'notifications': false,
      });
      final first = ProviderContainer();
      final saved = await first.read(appSettingsProvider.future);
      expect(saved.languageCode, 'ps');
      expect(saved.notifications, isFalse);
      expect(saved.themeMode, ThemeMode.system);
      final controller = first.read(appSettingsProvider.notifier);
      await Future.wait([
        controller.save(saved.copyWith(themeMode: ThemeMode.light)),
        controller.save(saved.copyWith(themeMode: ThemeMode.dark)),
      ]);
      first.dispose();
      final next = ProviderContainer();
      addTearDown(next.dispose);
      final recovered = await next.read(appSettingsProvider.future);
      expect(recovered.themeMode, ThemeMode.dark);
      expect(recovered.languageCode, 'ps');
      expect(recovered.notifications, isFalse);
    },
  );
  test(
    'Pashto preserves the pharmacist supplied name, form and original pack',
    () {
      DariStrings.configure('ps-AF');
      final retail = MedicineRetail.fromJson({
        'name': {'fa': 'دری', 'ps': 'د ازموینې توکی', 'en': 'Sample'},
        'form': {'ps': 'ګولۍ'},
        'strength': {'ps': '۲۰ ملي ګرامه'},
        'pack': {'ps': '۱۴ کپسولونه'},
      });
      final cached = MedicineRetail.fromJson(retail.toJson());
      expect(cached.display(cached.name), 'د ازموینې توکی');
      expect(cached.display(cached.pack), '۱۴ کپسولونه');
      expect(cached.display(cached.strength), '۲۰ ملي ګرامه');
      expect(cached.display(cached.form), 'ګولۍ');
      expect(cached.display({'en': 'Exact pack', 'fa': 'دری'}), 'Exact pack');
      final category = Category.fromJson({
        'id': 'sample',
        'slug': 'sample',
        'name': 'Sample',
        'name_dari': 'دری',
        'name_pashto': 'پښتو',
      });
      expect(Category.fromJson(category.toJson()).displayName, 'پښتو');
      expect(homeCategoryLabel(category), 'پښتو');
      expect(homeCategoryHasLocalizedLabel(category), isTrue);
      expect(formatV2Afn('1750.50', 'ps'), '۱٬۷۵۰٫۵۰\u00a0افغانۍ');
      expect(CustomerDestination.primary.map((d) => d.label('ps')), [
        'کور',
        'ډلې',
        'خوښې',
        'سپارښتنې',
        'زما حساب',
      ]);
      expect(DariStrings.statusLabel('DELIVERED'), 'وسپارل شوه');
      expect(const AuthCopy('ps').signIn, 'ننوتل');
      for (final message in pashtoCopy.values) {
        expect(message.trim(), isNotEmpty);
      }
    },
  );
  test('body, action and warning ink remain readable in both palettes', () {
    for (final p in const [CustomerPalette.light(), CustomerPalette.dark()]) {
      for (final foreground in [
        p.ink,
        p.body,
        p.muted,
        p.action,
        p.danger,
        p.success,
      ]) {
        for (final background in [p.panel, p.surface]) {
          final a = foreground.computeLuminance() + .05,
              b = background.computeLuminance() + .05;
          expect(
            a > b ? a / b : b / a,
            greaterThanOrEqualTo(4.5),
            reason: '$foreground on $background',
          );
        }
      }
    }
  });
  testWidgets(
    'unknown deep links have a localized recovery without displaying private parameters',
    (tester) async {
      final scope = ProviderContainer();
      addTearDown(scope.dispose);
      final router = scope.read(routerProvider);
      addTearDown(router.dispose);
      DariStrings.configure('ps');
      router.go('/removed-route?secret=never-display#fragment');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('ps', 'AF'),
            supportedLocales: const [Locale('ps', 'AF')],
            localizationsDelegates: const [
              PashtoControlsDelegate(),
              ...GlobalMaterialLocalizations.delegates,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('پاڼه ونه موندل شوه.'), findsOneWidget);
      expect(find.textContaining('never-display'), findsNothing);
      expect(find.textContaining('GoException'), findsNothing);
      expect(find.text('کور ته ستنېدل'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
  testWidgets(
    'real app changes language and appearance, including OS changes and explicit light',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('darmalton/push_events');
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await LocalCacheStore().writeSettings({
        'language_code': 'ps',
        'theme_mode': 'system',
      });
      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(UiAuth.new),
            routerProvider.overrideWithValue(router),
          ],
          child: const PharmacyApp(),
        ),
      );
      await tester.pumpAndSettle();
      final appearance = find.byKey(const Key('settings-appearance'));
      BuildContext ctx() => tester.element(appearance);
      expect(Directionality.of(ctx()), TextDirection.rtl);
      expect(Localizations.localeOf(ctx()), const Locale('ps', 'AF'));
      expect(CupertinoLocalizations.of(ctx()).backButtonLabel, 'شاته');
      expect(Theme.of(ctx()).brightness, Brightness.dark);
      expect(find.text('د وسیلې امستنې'), findsOneWidget);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(Theme.of(ctx()).brightness, Brightness.light);
      Future<void> choose(String key) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
      }

      await choose('settings-appearance');
      await choose('settings-theme-dark');
      expect(Theme.of(ctx()).brightness, Brightness.dark);
      expect((await LocalCacheStore().readSettings())['theme_mode'], 'dark');
      await choose('settings-language');
      await choose('settings-language-en');
      expect(Directionality.of(ctx()), TextDirection.rtl);
      expect(find.text('Device preferences'), findsOneWidget);
      expect(Theme.of(ctx()).brightness, Brightness.dark);
      await choose('settings-appearance');
      await choose('settings-theme-light');
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(Theme.of(ctx()).brightness, Brightness.light);
      final data = await LocalCacheStore().readSettings();
      expect(data['language_code'], 'en');
      expect(data['theme_mode'], 'light');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
