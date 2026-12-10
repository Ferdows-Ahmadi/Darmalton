import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/app.dart' show routerProvider;
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/push_session.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/features/notifications/notification_data.dart';
import 'package:darmalton_pharmacy/src/features/notifications/notification_copy.dart';
import 'package:darmalton_pharmacy/src/features/notifications/notification_open_screen.dart';
import 'package:darmalton_pharmacy/src/features/notifications/notifications_screen.dart';
import 'package:darmalton_pharmacy/src/features/notifications/push_runtime.dart';
import 'package:darmalton_pharmacy/src/features/profile/account_data.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'v2_account_test.dart' show Auth, profile;

const notificationId = '10000000-0000-4000-8000-000000000001';
const orderId = '20000000-0000-4000-8000-000000000001';
Map<String, dynamic> row(String id, {bool read = false}) => {
  'id': id,
  'kind': 'ORDER_STATUS_CHANGED',
  'event_status': 'OUT_FOR_DELIVERY',
  'title': 'سفارش ارسال شد',
  'title_en': 'Your order is out for delivery',
  'message': 'برای مشاهده جزئیات، درملتون را باز کنید.',
  'message_en': 'Open Darmalton for details.',
  'order_id': orderId,
  'created_at': DateTime.now().toUtc().toIso8601String(),
  'read_at': read ? DateTime.now().toUtc().toIso8601String() : null,
};

class NotificationApi extends ApiClient {
  int count = 27, reads = 0;
  bool fail = false, empty = false, deny = false, more = true;
  final calls = <String>[];
  Completer<void>? gate;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    calls.add(path);
    if (gate != null) await gate!.future;
    if (fail || deny && path != '/notifications/') {
      throw const ApiException('Unavailable', statusCode: 404);
    }
    final data = path == '/notifications/'
        ? {
            'count': empty ? 0 : count,
            'next': more && (query?['page'] ?? 1) == 1 ? '/page2' : null,
            'results': empty
                ? []
                : [
                    row(
                      (query?['page'] ?? 1) == 1
                          ? notificationId
                          : '10000000-0000-4000-8000-000000000002',
                    ),
                  ],
          }
        : path.startsWith('/notifications/')
        ? row(notificationId)
        : {'id': orderId};
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: data as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    calls.add(path);
    if (path.startsWith('/notifications/')) {
      reads++;
      count--;
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {} as T,
    );
  }
}

ProviderContainer setup(
  NotificationApi api, {
  bool guest = false,
  Map<String, dynamic>? permission,
}) => ProviderContainer(
  overrides: [
    apiClientProvider.overrideWithValue(api),
    authProvider.overrideWith(
      () => Auth(guest ? null : User.fromJson(profile())),
    ),
    pushStatusProvider.overrideWith(
      (ref) async => permission ?? {'configured': false},
    ),
  ],
);
Future<void> pump(
  WidgetTester t,
  ProviderContainer c, {
  String language = 'en',
  bool resolver = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  DariStrings.configure(language);
  addTearDown(() => DariStrings.configure('fa'));
  final router = GoRouter(
    initialLocation: resolver
        ? '/notifications/$notificationId'
        : '/notifications',
    routes: [
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/notifications/:id',
        builder: (_, s) => NotificationOpenScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) =>
            Scaffold(body: Text('Exact order ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/login',
        builder: (_, s) => Scaffold(
          body: Text('Login return ${s.uri.queryParameters['returnTo']}'),
        ),
      ),
      GoRoute(path: '/profile', builder: (_, _) => const Scaffold()),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(c.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildV2Theme(),
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    ),
  );
  await t.pumpAndSettle();
}

class RuntimeSettings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

Future<void> emitNative(WidgetTester t, Map<String, dynamic> value) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    'darmalton/push_events',
    const StandardMethodCodec().encodeSuccessEnvelope(value),
    (_) {},
  );
}

Future<ProviderContainer> pumpRuntime(
  WidgetTester t,
  NotificationApi api, {
  Map<String, dynamic>? initialTap,
  bool allowed = true,
}) async {
  final messenger = t.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    pushChannel,
    (call) async => switch (call.method) {
      'status' => {
        'configured': true,
        'allowed': allowed,
        'channels': true,
        'asked': true,
      },
      'identity' => {
        'installation_id': notificationId,
        'secret': 'isolated-test-secret',
        'owner': 'customer',
        'binding': 'session-current',
      },
      'token' => 'isolated-native-sdk-test-token',
      'initialTap' => initialTap,
      _ => null,
    },
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('darmalton/push_events'),
    (_) async => null,
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(pushChannel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('darmalton/push_events'),
      null,
    );
  });
  final router = GoRouter(
    initialLocation: '/notifications',
    routes: [
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/notifications/:id',
        builder: (_, s) => NotificationOpenScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) =>
            Scaffold(body: Text('Exact order ${s.pathParameters['id']}')),
      ),
    ],
  );
  final c = ProviderContainer(
    overrides: [
      routerProvider.overrideWithValue(router),
      apiClientProvider.overrideWithValue(api),
      authProvider.overrideWith(() => Auth(User.fromJson(profile()))),
      appSettingsProvider.overrideWith(RuntimeSettings.new),
    ],
  );
  addTearDown(c.dispose);
  addTearDown(router.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        scaffoldMessengerKey: notificationMessengerKey,
        routerConfig: router,
        theme: buildV2Theme(),
        locale: const Locale('en'),
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (_, child) => NotificationRuntime(child: child!),
      ),
    ),
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('inbox entry reconciles a cached count while alerts are denied', (
    t,
  ) async {
    final api = NotificationApi();
    final container = setup(
      api,
      permission: {
        'configured': true,
        'allowed': false,
        'asked': true,
        'permissionDenied': true,
      },
    );
    final subscription = container.listen(unreadCountProvider, (_, _) {});
    addTearDown(subscription.close);
    await container.read(authProvider.future);
    expect(await container.read(unreadCountProvider.future), 27);
    api.count = 28;
    await pump(t, container);
    expect(find.text('Unread (28)'), findsOneWidget);
    expect(container.read(unreadCountProvider).value, 28);
  });
  testWidgets(
    'foreground SDK receipt refreshes authoritative count and deduplicates alert',
    (t) async {
      final api = NotificationApi();
      final c = await pumpRuntime(t, api);
      api.count = 28;
      await emitNative(t, {
        'type': 'received',
        'notification_id': notificationId,
        'binding': 'session-current',
      });
      await t.pumpAndSettle();
      expect(c.read(unreadCountProvider).value, 28);
      expect(find.text('There is a new Darmalton update'), findsOneWidget);
      final requests = api.calls.length;
      await emitNative(t, {
        'type': 'received',
        'notification_id': notificationId,
        'binding': 'session-current',
      });
      await t.pumpAndSettle();
      expect(api.calls.length, requests);
      expect(api.reads, 0);
    },
  );
  testWidgets(
    'late previous-account SDK receipt cannot show an alert or navigate',
    (t) async {
      final api = NotificationApi();
      final c = await pumpRuntime(t, api);
      (c.read(authProvider.notifier) as Auth).replace(null);
      await t.pumpAndSettle();
      final requests = api.calls.length;
      await emitNative(t, {
        'type': 'tap',
        'notification_id': notificationId,
        'binding': 'session-current',
      });
      await t.pumpAndSettle();
      expect(api.calls.length, requests);
      expect(find.text('Exact order $orderId'), findsNothing);
    },
  );
  testWidgets(
    'cold-start canonical tap resolves even when alert permission is now denied',
    (t) async {
      final api = NotificationApi();
      await pumpRuntime(
        t,
        api,
        initialTap: {
          'type': 'tap',
          'notification_id': notificationId,
          'binding': 'session-current',
        },
        allowed: false,
      );
      expect(find.text('Exact order $orderId'), findsOneWidget);
      expect(api.calls, contains('/orders/$orderId/'));
      expect(api.reads, 1);
    },
  );
  test(
    'local-day grouping handles midnight and yesterday across month boundary',
    () {
      final now = DateTime(2026, 10, 1, 0, 15);
      expect(notificationDateGroup(DateTime(2026, 10, 1, 0, 1), now), 0);
      expect(notificationDateGroup(DateTime(2026, 9, 30, 23, 59), now), 1);
      expect(notificationDateGroup(DateTime(2026, 9, 29), now), 2);
    },
  );
  test('one shared unread provider and untrusted push IDs rejected', () {
    expect(identical(accountUnreadCountProvider, unreadCountProvider), true);
    expect(validNotificationId(notificationId), true);
    expect(validNotificationId('https://evil.test'), false);
    expect(validNotificationId('/orders/private'), false);
    expect(validNotificationId(newPushBinding()), true);
  });
  test(
    'semantic colors use canonical event status and review stays neutral',
    () {
      final approved = AppNotification.fromJson({
        ...row(notificationId),
        'kind': 'PRESCRIPTION_APPROVED',
        'event_status': '',
        'order_id': null,
      });
      final review = AppNotification.fromJson({
        ...row(notificationId),
        'kind': 'REVIEW_STARTED',
        'event_status': '',
        'order_id': null,
      });
      final attention = AppNotification.fromJson({
        ...row(notificationId),
        'kind': 'CLARIFICATION_REQUESTED',
        'event_status': '',
        'order_id': null,
      });
      expect(
        notificationSemantic(approved).$3,
        isNot(notificationSemantic(review).$3),
      );
      expect(
        notificationSemantic(attention).$3,
        isNot(notificationSemantic(review).$3),
      );
    },
  );
  for (final language in ['en', 'fa']) {
    testWidgets(
      '$language has server-wide unread count, left arrow, no root nav',
      (t) async {
        final api = NotificationApi();
        final c = setup(api);
        await pump(t, c, language: language);
        expect(
          find.text(language == 'en' ? 'Unread (27)' : 'خوانده‌نشده (۲۷)'),
          findsOneWidget,
        );
        final icon = t.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('notifications-back')),
            matching: find.byType(Icon),
          ),
        );
        expect(icon.icon!.matchTextDirection, isTrue);
        expect(
          t.getCenter(find.byKey(const Key('notifications-back'))).dx,
          language == 'en' ? lessThan(60) : greaterThan(330),
        );
        expect(find.byKey(const Key('nav-cart')), findsNothing);
        expect(api.reads, 0);
      },
    );
  }
  testWidgets(
    'pagination appends and keeps count independent from visible rows',
    (t) async {
      final api = NotificationApi();
      final c = setup(api);
      await pump(t, c);
      await t.tap(find.byKey(const Key('notifications-more')));
      await t.pumpAndSettle();
      expect(c.read(inboxProvider(false)).value!.items.length, 2);
      expect(find.text('Unread (27)'), findsOneWidget);
    },
  );
  testWidgets('failure is not a fabricated empty inbox', (t) async {
    final api = NotificationApi()..fail = true;
    await pump(t, setup(api));
    expect(
      find.text('Notifications could not load. Please retry.'),
      findsOneWidget,
    );
    expect(find.text('No notifications yet'), findsNothing);
  });
  testWidgets('all and unread empty states differ', (t) async {
    final api = NotificationApi()..empty = true;
    await pump(t, setup(api));
    expect(find.text('No notifications yet'), findsOneWidget);
    await t.tap(find.byKey(const Key('notifications-unread')));
    await t.pumpAndSettle();
    expect(find.text('No unread notifications'), findsOneWidget);
  });
  testWidgets('denied permission explains settings without blocking inbox', (
    t,
  ) async {
    final api = NotificationApi();
    await pump(
      t,
      setup(
        api,
        permission: {
          'configured': false,
          'allowed': false,
          'asked': true,
          'permissionDenied': true,
          'channels': true,
        },
      ),
    );
    expect(find.text('Notification settings'), findsOneWidget);
    expect(
      find.textContaining(
        'Device alerts are off. Your inbox remains available.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('notification-$notificationId')),
      findsOneWidget,
    );
  });
  testWidgets(
    'authorized tap verifies resource then reads exact event and navigates',
    (t) async {
      final api = NotificationApi();
      await pump(t, setup(api));
      await t.tap(find.byKey(const Key('notification-$notificationId')));
      await t.pumpAndSettle();
      expect(api.calls, contains('/orders/$orderId/'));
      expect(api.calls, contains('/notifications/$notificationId/read/'));
      expect(find.text('Exact order $orderId'), findsOneWidget);
    },
  );
  testWidgets('inaccessible resource does not mark event read or force Home', (
    t,
  ) async {
    final api = NotificationApi()..deny = true;
    await pump(t, setup(api), resolver: true);
    expect(
      find.text('This update is unavailable for this account.'),
      findsOneWidget,
    );
    expect(api.reads, 0);
  });
  testWidgets('signed-out tap preserves canonical ID through login', (t) async {
    final api = NotificationApi();
    await pump(t, setup(api, guest: true), resolver: true);
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    expect(
      find.text('Login return /notifications/$notificationId'),
      findsOneWidget,
    );
    expect(api.calls, isEmpty);
  });
  test('late response cannot reveal prior owner inbox', () async {
    final api = NotificationApi();
    final c = setup(api);
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    api.gate = Completer<void>();
    final sub = c.listen(inboxProvider(false), (_, _) {});
    addTearDown(sub.close);
    final old = c.read(inboxProvider(false).future);
    (c.read(authProvider.notifier) as Auth).replace(null);
    api.gate!.complete();
    try {
      await old;
    } catch (_) {}
    await Future<void>.delayed(Duration.zero);
    expect(c.read(inboxProvider(false)).value?.items, isEmpty);
  });
}
