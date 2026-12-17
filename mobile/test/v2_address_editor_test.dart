import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_copy.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_editor_screen.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_location.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:go_router/go_router.dart';
import 'package:darmalton_pharmacy/src/features/addresses/addresses_screen.dart';
import 'v2_addresses_test.dart' as support;

class EditorApi extends support.AddressApi {
  ApiException? failure;
  final deletes = <String>[];
  Response<T> response<T>(String path, Object? payload, String id) {
    if (failure != null) throw failure!;
    return Response<T>(
      data: {'id': id, ...payload as Map<String, dynamic>} as T,
      requestOptions: RequestOptions(path: path),
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    posts.add((path, data));
    return response<T>(path, data, 'new-id');
  }

  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) async {
    patches.add((path, data));
    return response<T>(path, data, 'existing');
  }

  @override
  Future<void> delete(String path) async {
    deletes.add(path);
  }
}

class TestLocation extends AddressLocationService {
  int calls = 0;
  final result = Completer<LatLng>();
  @override
  Future<LatLng> current() {
    calls++;
    return result.future;
  }
}

Future<void> fill(WidgetTester tester, String key, String value) async {
  final field = find.byKey(Key('address-field-$key'));
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

void main() {
  testWidgets('Save remains above the keyboard inset', (tester) async {
    final router = support.routes();
    addTearDown(router.dispose);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      support.harness(router, [], EditorApi(), support.MemoryCache()),
    );
    router.push('/addresses/new');
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(AddressEditorScreen));
    final media = MediaQuery.of(context);
    expect(
      tester.getBottomRight(find.byKey(const Key('address-save'))).dy,
      lessThanOrEqualTo(media.size.height - media.viewInsets.bottom),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('late GPS result cannot interrupt a successful manual save', (
    tester,
  ) async {
    final router = support.routes();
    addTearDown(router.dispose);
    final location = TestLocation();
    final api = EditorApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [addressLocationProvider.overrideWithValue(location)],
        child: support.harness(router, [], api, support.MemoryCache()),
      ),
    );
    router.push('/addresses/new');
    await tester.pumpAndSettle();
    for (final entry in {
      'recipient_name': 'Customer',
      'recipient_phone': '0700123456',
      'province': 'Kabul',
      'city': 'Kabul',
      'street_address': 'Street',
    }.entries) {
      await fill(tester, entry.key, entry.value);
    }
    final locate = find.byKey(const Key('address-current-location'));
    await tester.ensureVisible(locate);
    await tester.tap(locate);
    await tester.pump();
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pump();
    location.result.complete(const LatLng(34.1, 69.1));
    await tester.pumpAndSettle();
    expect(find.text('Previous context'), findsOneWidget);
    expect(api.posts, hasLength(1));
    expect((api.posts.single.$2 as Map)['latitude'], isNull);
    expect(tester.takeException(), isNull);
  });
  for (final language in ['en', 'fa']) {
    testWidgets(
      'Add editor is localized, compact and has no root nav $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(320, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = support.routes();
        addTearDown(router.dispose);
        await tester.pumpWidget(
          support.harness(
            router,
            [],
            EditorApi(),
            support.MemoryCache(),
            language: language,
          ),
        );
        router.push('/addresses/new?intent=select');
        await tester.pumpAndSettle();
        final copy = AddressCopy(language);
        expect(find.text(copy.newTitle), findsOneWidget);
        expect(find.text(copy.save), findsOneWidget);
        expect(find.byType(V2Navigation), findsNothing);
        expect(
          tester.getCenter(find.byKey(const Key('address-back'))).dx,
          language == 'en' ? lessThan(160) : greaterThan(160),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'manual Add does not require GPS or change existing default and returns to parent',
    (tester) async {
      final router = support.routes();
      addTearDown(router.dispose);
      final api = EditorApi();
      final original = support.address('old', isDefault: true);
      final cache = support.MemoryCache()..saved = [original];
      await tester.pumpWidget(support.harness(router, [original], api, cache));
      router.push('/addresses?intent=select');
      await tester.pumpAndSettle();
      router.push('/addresses/new?intent=select');
      await tester.pumpAndSettle();
      for (final entry in {
        'recipient_name': 'Customer',
        'recipient_phone': '0700123456',
        'province': 'Kabul',
        'city': 'Kabul',
        'street_address': 'Manual Street',
      }.entries) {
        await fill(tester, entry.key, entry.value);
      }
      await tester.tap(find.byKey(const Key('address-save')));
      await tester.pumpAndSettle();
      final payload = api.posts.single.$2 as Map<String, dynamic>;
      expect(payload['latitude'], isNull);
      expect(payload['longitude'], isNull);
      expect(payload['is_default'], false);
      expect(payload['recipient_phone'], '+93700123456');
      expect(api.patches, isEmpty);
      expect(cache.saved.first.id, 'new-id');
      expect(cache.saved.last.isDefault, true);
      expect(
        GoRouterState.of(
          tester.element(find.byType(AddressesScreen)),
        ).uri.toString(),
        '/addresses?intent=select',
      );
    },
  );
  testWidgets(
    'Edit preserves exact ID, actual values, six decimal coordinates, explicit default',
    (tester) async {
      final router = support.routes();
      addTearDown(router.dispose);
      final original = Address.fromJson({
        ...support.address('existing').toJson(),
        'latitude': '34.123456',
        'longitude': '69.654321',
      });
      final api = EditorApi();
      final cache = support.MemoryCache()..saved = [original];
      await tester.pumpWidget(support.harness(router, [original], api, cache));
      router.push('/addresses/existing/edit');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('address-field-street_address')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('address-field-recipient_name')),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('address-set-default')));
      await tester.tap(find.byKey(const Key('address-set-default')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('address-save')));
      await tester.pumpAndSettle();
      expect(api.posts, isEmpty);
      expect(api.patches.single.$1, '/addresses/existing/');
      final data = api.patches.single.$2 as Map<String, dynamic>;
      expect(data['is_default'], true);
      expect(data, isNot(contains('street_address')));
      expect(data, isNot(contains('recipient_phone')));
      expect(data['latitude'], '34.123456');
      expect(data['longitude'], '69.654321');
      expect(cache.saved.single.id, 'existing');
    },
  );
  testWidgets(
    'GPS requested only on tap; real loading and denial preserve manual Save',
    (tester) async {
      final router = support.routes();
      addTearDown(router.dispose);
      final location = TestLocation();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [addressLocationProvider.overrideWithValue(location)],
          child: support.harness(
            router,
            [],
            EditorApi(),
            support.MemoryCache(),
          ),
        ),
      );
      router.push('/addresses/new');
      await tester.pumpAndSettle();
      expect(location.calls, 0);
      final button = find.byKey(const Key('address-current-location'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(location.calls, 1);
      expect(find.text(const AddressCopy('en').locating), findsOneWidget);
      location.result.completeError(AddressLocationFailure.denied);
      await tester.pumpAndSettle();
      expect(find.text(const AddressCopy('en').locationDenied), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('address-field-recipient_name')),
            )
            .enabled,
        true,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('address-save')))
            .onPressed,
        isNotNull,
      );
    },
  );
  testWidgets('required and backend validation are inline and field scoped', (
    tester,
  ) async {
    final router = support.routes();
    addTearDown(router.dispose);
    final api = EditorApi()
      ..failure = const ApiException(
        'Validation failed',
        fields: {
          'recipient_phone': ['Phone rejected'],
        },
      );
    await tester.pumpWidget(
      support.harness(router, [], api, support.MemoryCache()),
    );
    router.push('/addresses/new');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();
    expect(find.text(const AddressCopy('en').required), findsWidgets);
    expect(api.posts, isEmpty);
    for (final entry in {
      'recipient_name': 'Customer',
      'recipient_phone': '+93700123456',
      'province': 'Kabul',
      'city': 'Kabul',
      'street_address': 'Street',
    }.entries) {
      await fill(tester, entry.key, entry.value);
    }
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('address-field-recipient_phone')),
    );
    expect(find.text('Phone rejected'), findsOneWidget);
    expect(find.byType(AddressEditorScreen), findsOneWidget);
  });
}
