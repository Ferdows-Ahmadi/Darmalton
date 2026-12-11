import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/auth_gate.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/addresses/addresses_screen.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_selector.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_edit_route.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_copy.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:dio/dio.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/stitch_symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Address address(String id, {String label = 'Home', bool isDefault = false}) =>
    Address(
      id: id,
      label: label,
      recipientName: 'Demo',
      recipientPhone: '+93700123456',
      province: 'Kabul',
      city: 'Kabul',
      district: '',
      streetAddress: 'Street $id',
      landmark: '',
      deliveryInstructions: '',
      isDefault: isDefault,
      countryCode: 'AF',
    );

class DemoAuth extends AuthController {
  @override
  Future<User?> build() async => const User(
    id: 'demo',
    email: 'demo@example.test',
    firstName: 'Demo',
    lastName: '',
    role: 'CUSTOMER',
  );
}

class EmptyCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'demo', items: [], subtotal: '0');
}

class Settings extends AppSettingsController {
  Settings(this.language);
  final String language;
  @override
  Future<AppSettings> build() async => AppSettings(languageCode: language);
}

class MemoryCache extends LocalCacheStore {
  String? selected;
  List<Address> saved = [];
  @override
  Future<List<Address>> readAddresses(String userId) async => saved;
  @override
  Future<void> writeAddresses(String userId, List<Address> records) async {
    saved = records;
  }

  @override
  Future<String?> readSelectedAddressId(String userId) async => selected;
  @override
  Future<void> writeSelectedAddressId(String userId, String addressId) async {
    expect(userId, 'demo');
    selected = addressId;
  }
}

class AddressApi extends ApiClient {
  final patches = <(String, Object?)>[];
  final posts = <(String, Object?)>[];
  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) async {
    patches.add((path, data));
    return Response<T>(requestOptions: RequestOptions(path: path));
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    posts.add((path, data));
    return Response<T>(requestOptions: RequestOptions(path: path));
  }
}

class PagedAddressesApi extends AddressApi {
  final pages = <int>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    expect(path, '/addresses/');
    final page = query?['page'] as int? ?? 1;
    pages.add(page);
    final data = {
      'results': [address('$page', isDefault: page == 1).toJson()],
      'next': page == 1 ? 'http://local.test/api/v1/addresses/?page=2' : null,
    };
    return Response<T>(
      data: data as T,
      requestOptions: RequestOptions(path: path),
    );
  }
}

GoRouter routes({bool select = false}) => GoRouter(
  initialLocation: '/previous',
  routes: [
    GoRoute(
      path: '/previous',
      builder: (_, _) => const Scaffold(body: Text('Previous context')),
    ),
    GoRoute(
      path: '/addresses',
      builder: (_, state) => AddressesScreen(
        selectForCheckout: state.uri.queryParameters['intent'] == 'select',
      ),
      routes: [
        GoRoute(path: 'new', builder: (_, _) => const AddressEditorScreen()),
        GoRoute(
          path: ':id/edit',
          builder: (_, state) =>
              AddressEditRoute(addressId: state.pathParameters['id']!),
        ),
      ],
    ),
  ],
);

Widget harness(
  GoRouter router,
  List<Address> records,
  AddressApi api,
  MemoryCache cache, {
  String language = 'en',
  double scale = 1,
}) => ProviderScope(
  overrides: [
    authProvider.overrideWith(DemoAuth.new),
    cartProvider.overrideWith(EmptyCart.new),
    appSettingsProvider.overrideWith(() => Settings(language)),
    addressesProvider.overrideWith((_) => Stream.value(records)),
    notificationsProvider.overrideWith((_) async => []),
    apiClientProvider.overrideWithValue(api),
    localCacheProvider.overrideWithValue(cache),
  ],
  child: MaterialApp.router(
    theme: buildV2Theme(),
    routerConfig: router,
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
  ),
);

void main() {
  test(
    'address provider fetches all owner-scoped pages and caches the full list',
    () async {
      final api = PagedAddressesApi();
      final cache = MemoryCache();
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(DemoAuth.new),
          apiClientProvider.overrideWithValue(api),
          localCacheProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);
      container.listen(addressesProvider, (_, _) {});
      final records = await container.read(addressesProvider.future);
      expect(api.pages, [1, 2]);
      expect(records.map((a) => a.id), ['1', '2']);
      expect(cache.saved.map((a) => a.id), ['1', '2']);
      expect(cache.selected, '1');
    },
  );
  test(
    'address country survives API/cache round trip without a guessed country',
    () {
      final json = address('home').toJson();
      expect(Address.fromJson(json).countryCode, 'AF');
      json.remove('country_code');
      expect(Address.fromJson(json).countryCode, '');
      expect(
        const AddressCopy('fa').label('My custom clinic'),
        'My custom clinic',
      );
    },
  );
  test('authentication preserves exact address and add intent', () {
    const destination = '/addresses/new?intent=select';
    final login = Uri.parse(authenticationLocation('login', destination));
    expect(login.queryParameters['returnTo'], destination);
    expect(safeReturnLocation(login.queryParameters['returnTo']), destination);
  });
  for (final language in ['en', 'fa']) {
    for (final width in [320.0, 390.0]) {
      testWidgets(
        'saved addresses $language $width preserve labels, default and Back',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(width, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final router = routes();
          addTearDown(router.dispose);
          await tester.pumpWidget(
            harness(
              router,
              [
                address('a', isDefault: true),
                address('b', label: 'Work'),
                address('c', label: 'My custom clinic'),
              ],
              AddressApi(),
              MemoryCache(),
              language: language,
            ),
          );
          router.push('/addresses');
          await tester.pumpAndSettle();
          final copy = AddressCopy(language);
          expect(find.text(copy.title), findsOneWidget);
          expect(find.text(copy.defaultLabel), findsOneWidget);
          expect(find.text('My custom clinic'), findsOneWidget);
          expect(find.byKey(const Key('address-delete')), findsNothing);
          expect(find.byType(V2Navigation), findsNothing);
          final defaultText = tester.widget<Text>(find.text(copy.defaultLabel));
          expect(defaultText.style!.color, V2.success);
          final back = find.byKey(const Key('address-back'));
          final icon = tester.widget<Icon>(
            find.descendant(of: back, matching: find.byType(Icon)),
          );
          expect(icon.icon, StitchSymbols.chevronLeft);
          expect(icon.icon!.matchTextDirection, isTrue);
          expect(
            tester.getCenter(back).dx,
            language == 'en' ? lessThan(width / 2) : greaterThan(width / 2),
          );
          expect(find.text(copy.back), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.tap(back);
          await tester.pumpAndSettle();
          expect(find.text('Previous context'), findsOneWidget);
        },
      );
    }
  }
  testWidgets(
    'empty screen has one Add action and no fabricated address/default',
    (tester) async {
      final router = routes();
      addTearDown(router.dispose);
      await tester.pumpWidget(harness(router, [], AddressApi(), MemoryCache()));
      router.push('/addresses');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('address-add')), findsOneWidget);
      expect(find.text('Default'), findsNothing);
      await tester.tap(find.byKey(const Key('address-add')));
      await tester.pumpAndSettle();
      expect(find.byType(AddressEditorScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('address-back')));
      await tester.pumpAndSettle();
      expect(find.byType(AddressesScreen), findsOneWidget);
    },
  );
  testWidgets(
    'management opens exact record edit without selecting or changing default',
    (tester) async {
      DariStrings.configure('en');
      addTearDown(() => DariStrings.configure('fa'));
      final router = routes();
      addTearDown(router.dispose);
      final api = AddressApi();
      final cache = MemoryCache();
      await tester.pumpWidget(
        harness(router, [address('a', label: 'My custom clinic')], api, cache),
      );
      router.push('/addresses');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('address-a')));
      await tester.pumpAndSettle();
      expect(
        GoRouterState.of(
          tester.element(find.byType(AddressEditorScreen)),
        ).uri.path,
        '/addresses/a/edit',
      );
      expect(
        tester
            .widget<AddressEditorScreen>(find.byType(AddressEditorScreen))
            .address!
            .id,
        'a',
      );
      expect(api.patches, isEmpty);
      expect(cache.selected, isNull);
      expect(find.byKey(const Key('address-delete')), findsOneWidget);
    },
  );
  testWidgets(
    'checkout selection returns exact ID without updating saved defaults',
    (tester) async {
      final router = routes();
      addTearDown(router.dispose);
      final api = AddressApi();
      final cache = MemoryCache();
      final records = [
        address('a', isDefault: true),
        address('b', label: 'Work'),
      ];
      final savedBefore = records.map((item) => item.toJson()).toList();
      await tester.pumpWidget(harness(router, records, api, cache));
      final result = router.push<String>('/addresses?intent=select');
      await tester.pumpAndSettle();
      expect(find.byType(V2Navigation), findsNothing);
      await tester.tap(find.byKey(const ValueKey('address-b')));
      await tester.pumpAndSettle();
      expect(await result, 'b');
      expect(cache.selected, 'b');
      expect(api.patches, isEmpty);
      expect(api.posts, isEmpty);
      expect(records.map((item) => item.toJson()).toList(), savedBefore);
      expect(find.text('Previous context'), findsOneWidget);
    },
  );
  for (final language in ['en', 'fa']) {
    testWidgets('checkout Back preserves context without root nav $language', (
      tester,
    ) async {
      DariStrings.configure(language);
      addTearDown(() => DariStrings.configure('fa'));
      final router = routes();
      addTearDown(router.dispose);
      final api = AddressApi();
      final cache = MemoryCache()..selected = 'a';
      await tester.pumpWidget(
        harness(
          router,
          [address('a', isDefault: true)],
          api,
          cache,
          language: language,
        ),
      );
      final result = router.push<String>('/addresses?intent=select');
      await tester.pumpAndSettle();
      expect(find.byType(V2Navigation), findsNothing);
      final back = find.byKey(const Key('address-back'));
      final icon = tester.widget<Icon>(
        find.descendant(of: back, matching: find.byType(Icon)),
      );
      expect(icon.icon, StitchSymbols.chevronLeft);
      expect(icon.icon!.matchTextDirection, isTrue);
      expect(
        tester.getCenter(back).dx,
        language == 'en' ? lessThan(200) : greaterThan(200),
      );
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(find.text('Previous context'), findsOneWidget);
      expect(cache.selected, 'a');
      expect(api.patches, isEmpty);
      expect(api.posts, isEmpty);
    });
  }
  testWidgets(
    'offline selection caches exact ID without making a backend write',
    (tester) async {
      final router = routes();
      addTearDown(router.dispose);
      final api = AddressApi();
      final cache = MemoryCache();
      await tester.pumpWidget(harness(router, [address('b')], api, cache));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      container.read(offlineProvider.notifier).markOffline();
      final result = router.push<String>('/addresses?intent=select');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('address-add')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('address-b')));
      await tester.pumpAndSettle();
      expect(await result, 'b');
      expect(cache.selected, 'b');
      expect(api.patches, isEmpty);
    },
  );
  testWidgets('long address and larger text fit without changing customer data', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = routes();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      harness(
        router,
        [
          address(
            'a',
            isDefault: true,
            label:
                'Customer entered custom address label with several long words',
          ),
        ],
        AddressApi(),
        MemoryCache(),
        scale: 1.4,
      ),
    );
    router.push('/addresses');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
