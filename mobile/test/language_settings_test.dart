import 'package:darmalton_pharmacy/src/features/home/hero_preload.dart';
import 'package:darmalton_pharmacy/src/app.dart';
import 'package:darmalton_pharmacy/src/review/completion_app.dart';
import 'package:go_router/go_router.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const languageTestUser = User(
  id: 'language-user',
  email: 'language@example.test',
  firstName: 'Language',
  lastName: 'Tester',
  role: 'CUSTOMER',
);

class FixedLanguageAuthController extends AuthController {
  @override
  Future<User?> build() async => languageTestUser;

  @override
  Future<void> updatePreferredLanguage(String languageCode) async {}
}

class MemorySettingsCache extends LocalCacheStore {
  Map<String, dynamic> settings = {};

  @override
  Future<Map<String, dynamic>> readSettings() async => {...settings};

  @override
  Future<void> writeSettings(Map<String, dynamic> settings) async {
    this.settings = {...settings};
  }
}

Widget languageHarness(MemorySettingsCache cache) => ProviderScope(
  overrides: [
    localCacheProvider.overrideWithValue(cache),
    authProvider.overrideWith(FixedLanguageAuthController.new),
  ],
  child: const PharmacyApp(),
);

Future<void> startClient(WidgetTester tester, Widget app) async {
  // Match main.dart. The native image decoder cannot finish on a fake clock.
  await tester.runAsync(warmHomeHero);
  await tester.pumpWidget(app);
  await tester.pump();
}

Future<void> pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets(
    'the review app shares the saved locale, Home landing and customer controls',
    (tester) async {
      final cache = MemorySettingsCache()..settings = {'language_code': 'en'};
      await startClient(
        tester,
        ProviderScope(
          overrides: [
            localCacheProvider.overrideWithValue(cache),
            authProvider.overrideWith(FixedLanguageAuthController.new),
          ],
          child: const CompletionPreviewApp(),
        ),
      );
      await pumpUi(tester);
      final home = tester.element(find.byKey(const Key('home-search')));
      expect(Localizations.localeOf(home).languageCode, 'en');
      final router = GoRouter.of(home);
      expect(router.state.uri.path, '/catalogue');
      router.go('/categories');
      await pumpUi(tester);
      expect(find.byKey(const Key('completion-review-controls')), findsNothing);
      await tester.tap(find.byTooltip('English / دری'));
      await pumpUi(tester);
      expect(cache.settings['language_code'], 'fa');
      router.go('/settings');
      await pumpUi(tester);
      final settings = tester.element(find.byType(Scaffold).last);
      expect(Localizations.localeOf(settings).languageCode, 'fa');
      expect(Directionality.of(settings), TextDirection.rtl);
      expect(
        router.configuration.routes.whereType<GoRoute>().map(
          (route) => route.path,
        ),
        isNot(contains('/dev-diagnostics')),
      );
      expect(find.text('تشخیص اتصال توسعه'), findsNothing);
    },
  );
  testWidgets(
    'platform text sizing passes through; legacy app zoom is ignored',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final cache = MemorySettingsCache()..settings = {'larger_text': true};
      await startClient(tester, languageHarness(cache));
      await pumpUi(tester);
      expect(
        MediaQuery.textScalerOf(
          tester.element(find.byKey(const Key('home-search'))),
        ).scale(20),
        26,
      );
      await tester.tap(find.byKey(const Key('nav-account')));
      await pumpUi(tester);
      await tester.ensureVisible(find.byKey(const Key('account-settings')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const Key('account-settings')));
      await pumpUi(tester);
      expect(find.text('متن بزرگ‌تر'), findsNothing);
    },
  );
  test('Dari is the safe default and language round-trips', () {
    const settings = AppSettings();
    expect(settings.languageCode, 'fa');
    expect(
      AppSettings.fromJson(
        settings.copyWith(languageCode: 'en').toJson(),
      ).languageCode,
      'en',
    );
    expect(
      AppSettings.fromJson(const {'language_code': 'unknown'}).languageCode,
      'fa',
    );
  });

  testWidgets('language switches English and Dari with direction changes', (
    tester,
  ) async {
    final cache = MemorySettingsCache();
    await startClient(tester, languageHarness(cache));
    await pumpUi(tester);
    expect(find.text('خانه'), findsWidgets);

    await tester.tap(find.byKey(const Key('nav-account')));
    await pumpUi(tester);
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const Key('account-language'))),
      alignment: .35,
    );
    await pumpUi(tester);
    await tester.tap(find.byKey(const Key('account-language')));
    await pumpUi(tester);
    await tester.tap(find.text('English').first);
    await pumpUi(tester);

    expect(find.text('Home'), findsWidgets);
    expect(find.text('My account'), findsWidgets);
    expect(find.byKey(const Key('account-language')), findsOneWidget);
    expect(find.byKey(const Key('account-settings')), findsOneWidget);
    expect(cache.settings['language_code'], 'en');
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('account-language'))),
      ),
      TextDirection.rtl,
    );

    await Scrollable.ensureVisible(
      tester.element(find.byKey(const Key('account-language'))),
      alignment: .35,
    );
    await pumpUi(tester);
    await tester.tap(find.byKey(const Key('account-language')));
    await pumpUi(tester);
    await tester.tap(find.text('Dari').first);
    await pumpUi(tester);

    expect(find.text('خانه'), findsWidgets);
    expect(cache.settings['language_code'], 'fa');
    expect(
      tester
          .widget<Directionality>(find.byType(Directionality).last)
          .textDirection,
      TextDirection.rtl,
    );
  });

  testWidgets('persisted English is restored after app restart', (
    tester,
  ) async {
    final cache = MemorySettingsCache()..settings = {'language_code': 'en'};
    await startClient(tester, languageHarness(cache));
    await pumpUi(tester);
    expect(find.text('Home'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await startClient(tester, languageHarness(cache));
    await pumpUi(tester);
    expect(find.text('Home'), findsWidgets);
  });

  test('English catalogue covers primary Home and workflow copy', () {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));

    expect(DariStrings.translate('برندهای برتر'), 'Top brands');
    expect(DariStrings.translate('مقاله‌های سلامت'), 'Health articles');
    expect(DariStrings.translate('دواهای پرطرفدار'), 'Popular medicines');
    expect(DariStrings.translate('محصولات دارویی'), 'Medicines');
    expect(DariStrings.translate('محصولات کاتالوگ'), 'محصولات کاتالوگ');
    expect(DariStrings.translate('ادامه به پرداخت'), 'Continue to checkout');
    expect(DariStrings.translate('ارسال نسخه'), 'Upload prescription');
    expect(DariStrings.translate('آدرس‌های من'), 'My addresses');
  });

  testWidgets(
    'catalogue filters and sheet labels refresh without dismiss assertions',
    (tester) async {
      final cache = MemorySettingsCache();
      await startClient(tester, languageHarness(cache));
      await pumpUi(tester);

      await tester.tap(find.byKey(const Key('home-search')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const Key('listing-filter')));
      await pumpUi(tester);
      expect(find.text('فیلتر محصولات'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await pumpUi(tester);
      expect(tester.takeException(), isNull);
      // System Back dismisses the sheet and returns to Home in one action.
      expect(find.byKey(const Key('home-search')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav-account')));
      await pumpUi(tester);
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('account-language'))),
        alignment: .35,
      );
      await pumpUi(tester);
      await tester.tap(find.byKey(const Key('account-language')));
      await pumpUi(tester);
      await tester.tap(find.text('English').first);
      await pumpUi(tester);

      await tester.tap(find.byKey(const ValueKey('nav-home')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const Key('home-search')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const Key('listing-filter')));
      await pumpUi(tester);
      expect(find.text('Filter products'), findsOneWidget);
      expect(find.text('Apply filters'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await pumpUi(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home account tab opens Account with Orders and Settings reachable',
    (tester) async {
      final cache = MemorySettingsCache();
      await startClient(tester, languageHarness(cache));
      await pumpUi(tester);

      await tester.tap(find.byKey(const Key('nav-account')));
      await pumpUi(tester);

      expect(find.text('حساب کاربری من'), findsOneWidget);
      expect(find.text('سفارش‌های من'), findsWidgets);
      expect(find.byKey(const Key('account-settings')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-favorites')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-account')), findsOneWidget);
      expect(find.byKey(const Key('account-back')), findsOneWidget);

      await tester.binding.handlePopRoute();
      await pumpUi(tester);
      expect(find.byKey(const Key('nav-account')), findsOneWidget);
    },
  );
}
