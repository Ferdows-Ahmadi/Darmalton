import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/pashto_controls.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/orders/courier_position.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'v2_addresses_test.dart' as support;

class _Session extends support.DemoAuth {
  void end() => state = const AsyncData(null);
}

class _Tracking extends ApiClient {
  int reads = 0;
  ApiException? error;
  Future<void>? delay;
  Map<String, dynamic> fix = {
    'active': true,
    'stale': false,
    'recorded_at': '2026-12-17T06:00:00Z',
    'latitude': '34.530000',
    'longitude': '69.170000',
    'accuracy': 9.0,
  };

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    reads++;
    await delay;
    if (error != null) throw error!;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: Map<String, dynamic>.of(fix) as T,
    );
  }
}

Future<void> _render(
  WidgetTester t,
  _Tracking api,
  _Session user,
  GlobalKey key, [
  String lang = 'en',
]) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(() => user),
        apiClientProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: buildV2Theme(
          brightness: lang == 'ps' ? Brightness.dark : Brightness.light,
        ),
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('fa'), Locale('ps')],
        localizationsDelegates: const [
          PashtoControlsDelegate(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: Center(
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 320,
                  child: Material(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: const CourierPosition(orderId: 'order-1'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _capture(WidgetTester t, GlobalKey key, String lang) async {
  final dir = Platform.environment['TRACKING_CAPTURE_DIR'];
  if (dir == null) return;
  final view = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await view.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(
      '$dir/$lang-tracking-retry.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    final font = FontLoader('Vazirmatn');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final entry in {
    'en': 'Try again',
    'fa': 'تلاش دوباره',
    'ps': 'بیا هڅه',
  }.entries) {
    testWidgets(
      '${entry.key} tracking clears failed readings and retries without overlapping requests',
      (t) async {
        final api = _Tracking(), key = GlobalKey();
        await _render(t, api, _Session(), key, entry.key);
        expect(find.textContaining('34.530000'), findsOneWidget);
        api.error = const ApiException('offline');
        await t.pump(const Duration(seconds: 12));
        await t.pumpAndSettle();
        expect(find.textContaining('34.530000'), findsNothing);
        expect(find.text(entry.value), findsOneWidget);
        await _capture(t, key, entry.key);
        final gate = Completer<void>();
        api.error = null;
        api.delay = gate.future;
        await t.tap(find.text(entry.value));
        await t.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await t.pump(const Duration(seconds: 13));
        expect(api.reads, 3);
        gate.complete();
        await t.pumpAndSettle();
        expect(find.textContaining('34.530000'), findsOneWidget);
        expect(find.text(entry.value), findsNothing);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets('Partial and invalid readings cannot be opened as directions', (
    t,
  ) async {
    final api = _Tracking();
    api.fix['longitude'] = 'NaN';
    await _render(t, api, _Session(), GlobalKey());
    expect(find.text('Open in Google Maps'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    api.fix['recorded_at'] = null;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('Waiting for a location update'), findsOneWidget);
    expect(find.text('Open in Google Maps'), findsNothing);
    api.fix = {'active': false};
    await t.pump(const Duration(seconds: 12));
    await t.pumpAndSettle();
    expect(find.text('Waiting for a location update'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Access loss removes the map and stops further polling', (
    t,
  ) async {
    final api = _Tracking();
    await _render(t, api, _Session(), GlobalKey());
    expect(find.text('Open in Google Maps'), findsOneWidget);
    api.error = const ApiException('permission', statusCode: 403);
    await t.pump(const Duration(seconds: 12));
    await t.pumpAndSettle();
    expect(find.text('Open in Google Maps'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    await t.pump(const Duration(seconds: 36));
    expect(api.reads, 2);
  });
  testWidgets(
    'Signing out hides an existing location before a pending read finishes',
    (t) async {
      final api = _Tracking(), user = _Session();
      await _render(t, api, user, GlobalKey());
      expect(find.textContaining('34.530000'), findsOneWidget);
      final gate = Completer<void>();
      api.delay = gate.future;
      await t.pump(const Duration(seconds: 12));
      user.end();
      await t.pumpAndSettle();
      expect(find.textContaining('34.530000'), findsNothing);
      gate.complete();
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 24));
      expect(api.reads, 2);
      expect(find.textContaining('34.530000'), findsNothing);
    },
  );
}
