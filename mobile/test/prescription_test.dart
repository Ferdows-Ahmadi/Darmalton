import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'v2_listing_test.dart' show EmptyCart;
import 'v2_account_test.dart' show Auth;

class _CartApi extends ApiClient {
  final requests = <(String, Object?)>[];

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    requests.add((path, data));
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data:
          {
                'added_count': 1,
                'already_present_count': 0,
                'cart': {'id': 'cart', 'items': [], 'subtotal': '0.00'},
              }
              as T,
    );
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final status in ['EXPIRED', 'USED']) {
    test(
      'historical approval cannot authorize a new purchase when $status',
      () {
        final record = Prescription.fromJson({
          'id': 'rx',
          'status': 'APPROVED',
          'authorization_status': status,
          'created_at': '2026-07-28T10:00:00Z',
          'can_add_to_cart': true,
        });
        expect(record.status, 'APPROVED');
        expect(record.effectiveStatus, status);
        expect(record.hasUsableApproval, isFalse);
      },
    );
  }

  for (final requested in <String?>['sibling-b', null]) {
    testWidgets('approved cart request honors medicine context $requested', (
      tester,
    ) async {
      final api = _CartApi();
      final prescription = Prescription.fromJson({
        'id': 'rx',
        'status': 'APPROVED',
        'created_at': '2026-07-28T10:00:00Z',
        'can_add_to_cart': true,
        'authorized_medicines': [
          for (final id in ['sibling-a', 'sibling-b'])
            {
              'id': 'allowed-$id',
              'medicine_id': id,
              'medicine_name': 'Medicine',
              'max_quantity': 2,
            },
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(api),
            authProvider.overrideWith(
              () => Auth(
                User.fromJson({'id': 'u', 'email': 'test@example.test'}),
              ),
            ),
            cartProvider.overrideWith(EmptyCart.new),
            prescriptionsProvider.overrideWith((_) async => [prescription]),
          ],
          child: MaterialApp(
            home: PrescriptionScreen(requestedMedicineId: requested),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('approved-cart-rx'));
      await tester.dragUntilVisible(
        button,
        find.byType(ListView).first,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        api.requests.single.$1,
        requested == null
            ? '/prescriptions/rx/add-authorized-to-cart/'
            : '/prescriptions/rx/add-selected-to-cart/',
      );
      expect(api.requests.single.$2, {'medicine_id': ?requested});
    });
  }

  test('prescription response keeps customer-safe workflow fields', () {
    final prescription = Prescription.fromJson({
      'id': 'prescription-1',
      'patient_name': 'احمد',
      'status': 'APPROVED',
      'customer_visible_note': 'یک بسته مجاز است.',
      'clarification_request': '',
      'customer_response': '',
      'created_at': '2026-07-28T10:00:00Z',
      'expires_at': '2026-08-28T10:00:00Z',
      'can_cancel': false,
      'can_respond': false,
      'authorized_medicines': [
        {
          'id': 'authorization-1',
          'medicine_id': 'medicine-1',
          'medicine_name': 'دوای آزمایشی',
          'max_quantity': 1,
          'instructions': 'طبق هدایت داکتر',
        },
      ],
      'history': [
        {
          'to_status': 'APPROVED',
          'action': 'approved',
          'customer_visible_note': 'تأیید شد.',
          'created_at': '2026-07-28T10:05:00Z',
        },
      ],
    });

    expect(prescription.status, 'APPROVED');
    expect(prescription.authorizedMedicines.single.maxQuantity, 1);
    expect(prescription.history.single.action, 'approved');
    expect(prescriptionStatusLabel(prescription.status), 'تأییدشده');
  });
}
