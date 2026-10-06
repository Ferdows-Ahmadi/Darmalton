import 'package:darmalton_pharmacy/src/core/models.dart';

// Synthetic successful API response. Never persisted, submitted or used as a
// production order. Exact public medicine IDs permit read-only media review.
const confirmationFixtureId = '00000000-0000-4000-8000-000000000001';
const amlo5Id = '0a87485f-0ccd-471c-bc4e-1f268ac4f794';
const amlo10Id = '9a8e99ad-4499-4743-a9e5-a0787eaab993';
const azithromycin500Id = '2a5e22c9-def0-40bb-b019-06fa27215a57';

Map<String, dynamic> confirmationFixtureJson({bool rx = false}) => {
  'id': confirmationFixtureId,
  'order_number': 'UI-TEST-RECEIPT-001',
  'status': 'PENDING',
  'payment_method': 'CASH_ON_DELIVERY',
  'payment_status': 'UNPAID',
  'currency_code': 'AFN',
  'subtotal': rx ? '260.00' : '220.00',
  'delivery_fee': '0.00',
  'discount_total': '0.00',
  'grand_total': rx ? '260.00' : '220.00',
  'delivery_address': {
    'label': 'Home',
    'street_address': 'Demo Street, House 12',
    'city': 'Kabul',
    'province': 'Kabul',
    'country_code': 'AF',
  },
  'prescription_id': rx ? '00000000-0000-4000-8000-000000000002' : null,
  'prescription_status_snapshot': rx ? 'APPROVED' : '',
  'placed_at': '2026-10-05T08:00:00Z',
  'status_history': [
    {
      'to_status': 'PENDING',
      'created_at': '2026-10-05T08:00:00Z',
      'note': 'Order placed',
    },
  ],
  'items': [
    {
      'id': 'fixture-line-5',
      'medicine_id': amlo5Id,
      'medicine_name': 'Amlodipin',
      'strength': '5 mg',
      'dosage_form': 'Tablet',
      'quantity': 2,
      'unit_price': '60.00',
      'line_total': '120.00',
    },
    {
      'id': 'fixture-line-other',
      'medicine_id': rx ? azithromycin500Id : amlo10Id,
      'medicine_name': rx ? 'Azithromycin' : 'Amlodipin',
      'strength': rx ? '500 mg' : '10 mg',
      'dosage_form': 'Tablet',
      'quantity': 1,
      'unit_price': rx ? '140.00' : '100.00',
      'line_total': rx ? '140.00' : '100.00',
    },
  ],
};

Order confirmationFixture({bool rx = false}) =>
    Order.fromJson(confirmationFixtureJson(rx: rx));
