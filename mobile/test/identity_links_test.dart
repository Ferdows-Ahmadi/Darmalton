import 'package:darmalton_pharmacy/src/app.dart' show routerProvider;
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/auth/email_action_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api implements ApiClient {
  final calls = <({String path, Object? body})>[];
  ApiException? fail;
  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    calls.add((path: path, body: data));
    if (fail != null) throw fail!;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 204,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _harness(_Api api, Widget child, {String lang = 'en'}) => ProviderScope(
  overrides: [apiClientProvider.overrideWithValue(api)],
  child: MaterialApp(
    locale: Locale(lang),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: child,
  ),
);
void main() {
  testWidgets(
    'navigating between recovery and verification creates a fresh form',
    (t) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final router = container.read(routerProvider);
      addTearDown(router.dispose);
      router.go('/account/email/forgot');
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), 'old@example.test');
      router.go('/account/email/pending', extra: 'new@example.test');
      await t.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('n••••@example.test'), findsOneWidget);
      router.go('/account/email/forgot');
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller?.text,
        isEmpty,
      );
    },
  );
  testWidgets(
    'opening a verification link alone never confirms ownership; a rejection shows expiry',
    (t) async {
      final api = _Api()
        ..fail = const ApiException('Invalid', code: 'invalid_email_link');
      final token = 'x' * 43;
      await t.pumpWidget(
        _harness(
          api,
          EmailActionScreen.fromLink(
            Uri.parse(
              'https://account.example.test/account/action#mode=verify&token=$token',
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(api.calls, isEmpty);
      await t.tap(find.byKey(const Key('auth-submit')));
      await t.pumpAndSettle();
      expect(api.calls.single.body, {'mode': 'verify', 'token': token});
      expect(find.text('This link is invalid or expired'), findsOneWidget);
      await t.tap(find.text('Request a new link'));
      await t.pumpAndSettle();
      expect(find.byType(TextFormField), findsOneWidget);
    },
  );
  testWidgets(
    'reset validates both values and POSTs exactly once before success',
    (t) async {
      final api = _Api();
      final token = 'x' * 43;
      await t.pumpWidget(
        _harness(
          api,
          EmailActionScreen.fromLink(
            Uri.parse('/account/action#mode=reset&token=$token'),
          ),
        ),
      );
      final fields = find.byType(TextFormField),
          submit = find.byKey(const Key('auth-submit'));
      await t.enterText(fields.first, 'Long-Safe-Old1!');
      await t.enterText(fields.last, 'Long-Safe-Other1!');
      await t.tap(submit);
      await t.pump();
      expect(api.calls, isEmpty);
      expect(find.text('Passwords do not match.'), findsOneWidget);
      await t.enterText(fields.last, 'Long-Safe-Old1!');
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(api.calls.single.path, '/auth/email/confirm/');
      expect(find.text('Password changed'), findsOneWidget);
    },
  );
  testWidgets(
    'unavailable mail remains actionable without reporting delivery',
    (t) async {
      final api = _Api()
        ..fail = const ApiException(
          'Unavailable',
          code: 'account_email_unavailable',
        );
      await t.pumpWidget(
        _harness(
          api,
          const EmailActionScreen(stage: 'forgot', email: 'qa@example.test'),
        ),
      );
      await t.tap(find.byKey(const Key('auth-submit')));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Account email is temporarily unavailable'),
        findsOneWidget,
      );
      expect(find.text('Open email app'), findsNothing);
      api.fail = null;
      await t.tap(find.byKey(const Key('auth-submit')));
      await t.pumpAndSettle();
      expect(find.text('Open email app'), findsOneWidget);
      expect(find.text('q••••@example.test'), findsOneWidget);
    },
  );
  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets(
      'Dari recovery remains RTL and usable at ${width.toInt()}px under enlarged system text',
      (t) async {
        await t.binding.setSurfaceSize(Size(width, 700));
        addTearDown(() => t.binding.setSurfaceSize(null));
        t.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpWidget(
          _harness(
            _Api(),
            const EmailActionScreen(stage: 'forgot'),
            lang: 'fa',
          ),
        );
        final field = find.byType(TextFormField);
        expect(Directionality.of(t.element(field)), TextDirection.rtl);
        expect(
          t
              .widget<TextField>(
                find.descendant(of: field, matching: find.byType(TextField)),
              )
              .textDirection,
          TextDirection.ltr,
        );
        await t.ensureVisible(find.byKey(const Key('auth-submit')));
        expect(t.takeException(), isNull);
      },
    );
  }
}
