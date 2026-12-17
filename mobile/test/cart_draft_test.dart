import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/guest_session.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_readiness.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _sku({bool rx = false, String price = '120.00'}) => {
  'id': rx ? 'controlled' : 'otc',
  'brand_name': 'Demo',
  'dispensing_status': rx ? 'prescription' : 'non_prescription',
  'prescription_required': rx,
  'price': price,
  'available_quantity': 8,
};

class _Auth extends AuthController {
  _Auth(this.authenticated);
  final bool authenticated;
  @override
  Future<User?> build() async => authenticated
      ? const User(
          id: 'a',
          email: 'a@example.test',
          firstName: '',
          lastName: '',
          role: 'CUSTOMER',
        )
      : null;
}

class _CartApi implements ApiClient {
  String id = 'active', price = '120.00';
  int count = 1;
  int? refusal;
  bool lost = false;
  final mutations = <Map>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    expect(path, '/cart/');
    final value = <String, dynamic>{
      'id': id,
      'subtotal': count == 0
          ? '0.00'
          : minorUnitsToMoney(count * moneyToMinorUnits(price)),
      'items': [
        if (count > 0)
          {
            'id': 'line',
            'medicine': _sku(price: price),
            'quantity': count,
            'available_quantity': 8,
            'unit_price': price,
            'line_total': minorUnitsToMoney(count * moneyToMinorUnits(price)),
          },
      ],
    };
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: value as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    expect(path, '/cart/draft/');
    final row = data as Map;
    mutations.add(row);
    if (refusal != null) {
      throw ApiException('Update refused', statusCode: refusal);
    }
    expect(row['cart_id'], id);
    expect([row['quantity'], row['previous']], contains(count));
    count = row['quantity'] as int;
    if (lost) throw const ApiException('Lost response');
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 204,
    );
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

ProviderContainer _open(
  _CartApi api, {
  bool authenticated = true,
  bool offline = false,
  bool known = false,
}) {
  final c = ProviderContainer(
    overrides: [
      authProvider.overrideWith(() => _Auth(authenticated)),
      apiClientProvider.overrideWithValue(api),
    ],
  );
  if (offline) c.read(offlineProvider.notifier).markOffline();
  if (known) c.read(offlineOwnerProvider.notifier).set('a');
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'restart restores only local OTC metadata, edits offline without authenticating and checks server prices on reconnect',
    () async {
      final api = _CartApi();
      final original = _open(api);
      expect((await original.read(cartProvider.future)).id, 'active');
      original.dispose();
      final offline = _open(
        api,
        authenticated: false,
        offline: true,
        known: true,
      );
      final local = await offline.read(cartProvider.future);
      expect(draftCart(local), isTrue);
      expect(local.items.single.unitPrice, '120.00');
      expect(local.items.single.medicine.currentPrice, isNull);
      expect(local.items.single.availableQuantity, 0);
      expect(checkoutCartIssue(local), isNotNull);
      expect(offline.read(authProvider).value, isNull);
      await offline
          .read(cartProvider.notifier)
          .updateQuantity(local.items.single, 3);
      expect(api.mutations, isEmpty);
      expect(await offline.read(guestSessionStoreProvider).loadCart(), isEmpty);
      expect(await offline.read(cartDraftStoreProvider).read('b'), isNull);
      offline.dispose();
      final restored = _open(api, offline: true);
      addTearDown(restored.dispose);
      expect(
        (await restored.read(cartProvider.future)).items.single.quantity,
        3,
      );
      api.price = '140.00';
      restored.read(offlineProvider.notifier).markOnline();
      await pumpEventQueue();
      expect(api.mutations.single, {
        'cart_id': 'active',
        'medicine_id': 'otc',
        'item_id': 'line',
        'previous': 1,
        'quantity': 3,
      });
      final live = restored.read(cartProvider).requireValue;
      expect(live.id, 'active');
      expect(live.subtotal, '420.00');
      expect(live.items.single.unitPrice, '140.00');
      expect(
        (await restored.read(cartDraftStoreProvider).read('a'))!.pending,
        isFalse,
      );
    },
  );
  test(
    'interrupted removal retries absolute zero, never re-adds or duplicates',
    () async {
      final api = _CartApi();
      final c = _open(api);
      addTearDown(c.dispose);
      await c.read(cartProvider.future);
      c.read(offlineProvider.notifier).markOffline();
      await c.read(cartProvider.notifier).remove('line');
      api.lost = true;
      c.read(offlineProvider.notifier).markOnline();
      await pumpEventQueue();
      expect(api.count, 0);
      expect(draftCart(c.read(cartProvider).value), isTrue);
      api.lost = false;
      c.read(offlineProvider.notifier).markOnline();
      await pumpEventQueue();
      expect(api.mutations.length, 2);
      expect(api.mutations.first, api.mutations.last);
      expect(c.read(cartProvider).requireValue.id, 'active');
      expect(await c.read(cartDraftStoreProvider).read('a'), isNull);
    },
  );
  for (final reason in ['other_device', 'old_server', 'converted']) {
    test(
      '$reason cannot silently replace online edits or enable checkout',
      () async {
        final api = _CartApi();
        final c = _open(api);
        addTearDown(c.dispose);
        final live = await c.read(cartProvider.future);
        c.read(offlineProvider.notifier).markOffline();
        await c
            .read(cartProvider.notifier)
            .updateQuantity(live.items.single, 2);
        api.count = 4;
        if (reason == 'converted') {
          api.id = 'next';
        } else {
          api.refusal = reason == 'old_server' ? 404 : 400;
        }
        c.read(offlineProvider.notifier).markOnline();
        await pumpEventQueue();
        final conflict = c.read(cartProvider).requireValue;
        expect(conflict.id, 'draft:conflict');
        expect(checkoutCartIssue(conflict), isNotNull);
        expect(api.mutations.length, reason == 'converted' ? 0 : 1);
        await c.read(cartProvider.notifier).useOnlineCart();
        expect(c.read(cartProvider).requireValue.items.single.quantity, 4);
      },
    );
  }
  test(
    'offline guest edits persist only verified OTC and cannot queue prescriptions',
    () async {
      final api = _CartApi();
      final c = _open(api, authenticated: false, offline: true);
      addTearDown(c.dispose);
      await c.read(cartProvider.future);
      final ctrl = c.read(cartProvider.notifier);
      final otc = Medicine.fromJson(_sku());
      await Future.wait([ctrl.add(otc), ctrl.add(otc)]);
      expect(
        (await c.read(guestSessionStoreProvider).loadCart()).single.quantity,
        2,
      );
      await expectLater(
        ctrl.add(Medicine.fromJson(_sku(rx: true)), prescriptionId: 'rx'),
        throwsA(isA<ApiException>()),
      );
      expect(api.mutations, isEmpty);
      final stored = CartDraft.capture(
        Cart(
          id: 'active',
          subtotal: '0.00',
          items: [
            CartItem(
              id: 'rx-line',
              medicine: Medicine.fromJson(_sku(rx: true)),
              quantity: 1,
              availableQuantity: 8,
              unitPrice: '120.00',
              lineTotal: '120.00',
              prescriptionId: 'private-authorization',
            ),
          ],
        ),
      );
      expect(stored.lines, isEmpty);
      expect(stored.encode(), isNot(contains('private-authorization')));
    },
  );
}
