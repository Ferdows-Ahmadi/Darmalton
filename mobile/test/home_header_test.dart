import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/top_bar.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
    'nested Back stays icon-only and at the leading edge in both locales',
    (tester) async {
      final locale = ValueNotifier(const Locale('fa'));
      addTearDown(locale.dispose);
      addTearDown(() => DariStrings.configure('fa'));
      DariStrings.configure('fa');
      await tester.pumpWidget(
        ProviderScope(
          child: ValueListenableBuilder(
            valueListenable: locale,
            builder: (_, value, _) => MaterialApp(
              locale: value,
              supportedLocales: const [Locale('fa'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const Scaffold(appBar: V2CustomerTopBar(back: true)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final back = find.byKey(const Key('listing-back'));
      final dariRect = tester.getRect(back);
      expect(dariRect.right, tester.getSize(find.byType(Scaffold)).width);
      expect(find.text('بازگشت'), findsNothing);
      expect(find.byTooltip('بازگشت'), findsOneWidget);
      final dariIcon = tester.widget<Icon>(
        find.descendant(of: back, matching: find.byType(Icon)),
      );
      expect(dariIcon.icon, Icons.arrow_back_rounded);
      expect(dariIcon.icon!.matchTextDirection, isTrue);
      expect(
        dariIcon.textDirection ?? Directionality.of(tester.element(back)),
        TextDirection.rtl,
      );
      DariStrings.configure('en');
      locale.value = const Locale('en');
      await tester.pumpAndSettle();
      expect(find.text('Back'), findsNothing);
      expect(find.text('بازگشت'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(tester.getRect(back).left, 0);
      final englishIcon = tester.widget<Icon>(
        find.descendant(of: back, matching: find.byType(Icon)),
      );
      expect(englishIcon.icon, Icons.arrow_back_rounded);
      expect(
        englishIcon.textDirection ?? Directionality.of(tester.element(back)),
        TextDirection.ltr,
      );
    },
  );
  testWidgets('nested Back pops to its previous route without forcing Home', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/favorites',
      routes: [
        GoRoute(
          path: '/categories',
          builder: (_, _) => const Text('Category directory'),
        ),
        GoRoute(
          path: '/favorites',
          builder: (_, _) => const Scaffold(body: Text('Previous favorites')),
        ),
        GoRoute(
          path: '/search',
          builder: (_, _) => const Scaffold(
            appBar: V2CustomerTopBar(back: true),
            body: Text('Nested listing'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();
    router.push('/search');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('listing-back')));
    await tester.pumpAndSettle();
    expect(find.text('Previous favorites'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/favorites');
    router.go('/search');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('listing-back')));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/categories');
    expect(tester.takeException(), isNull);
  });
  for (final direction in TextDirection.values) {
    testWidgets(
      'V2 320 header follows $direction and keeps enlarged real wordmark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        DariStrings.configure(direction == TextDirection.rtl ? 'fa' : 'en');
        addTearDown(() => DariStrings.configure('fa'));
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildV2Theme(),
              home: Directionality(
                textDirection: direction,
                child: Scaffold(appBar: const V2CustomerTopBar()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final logo = tester.getRect(find.byKey(const Key('home-wordmark')));
        final menu = tester.getRect(
          find.byKey(const Key('account-menu-button')),
        );
        final notifications = tester.getRect(
          find.byKey(const Key('notification-button')),
        );
        expect(logo.width, 112);
        expect(menu.height, greaterThanOrEqualTo(48));
        final cart = tester.getRect(find.byKey(const Key('header-cart')));
        final ltr = direction == TextDirection.ltr;
        expect(ltr ? logo.right <= cart.left : logo.left >= cart.right, isTrue);
        expect(
          ltr
              ? cart.right <= notifications.left
              : cart.left >= notifications.right,
          isTrue,
        );
        expect(
          ltr
              ? notifications.right <= menu.left
              : notifications.left >= menu.right,
          isTrue,
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildV2Theme(),
              home: Directionality(
                textDirection: direction,
                child: Scaffold(
                  appBar: const V2CustomerTopBar(showSearch: true),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final collapsed = tester.getRect(
          find.byKey(const Key('collapsed-home-search')),
        );
        final movedLogo = tester.getRect(
          find.byKey(const Key('home-wordmark')),
        );
        expect(
          ltr
              ? movedLogo.right <= collapsed.left
              : movedLogo.left >= collapsed.right,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
