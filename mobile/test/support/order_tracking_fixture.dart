import 'package:darmalton_pharmacy/src/core/models.dart';
import 'order_confirmation_fixture.dart';

// Isolated UI/test receipt only. No database or status transition writes.
Map<String, dynamic> trackingFixtureJson({
  String status = 'PREPARING',
  bool completeHistory = true,
}) {
  final json = confirmationFixtureJson(rx: true);
  json['order_number'] = 'UI-TEST-TRACKING-001';
  json['status'] = status;
  const stages = [
    'PENDING',
    'CONFIRMED',
    'PREPARING',
    'READY_FOR_DELIVERY',
    'OUT_FOR_DELIVERY',
    'DELIVERED',
  ];
  final index = stages.indexOf(status);
  final selected = index < 0
      ? ['PENDING', status]
      : stages.take(index + 1).toList();
  json['status_history'] = completeHistory
      ? [
          for (var i = 0; i < selected.length; i++)
            {
              'to_status': selected[i],
              'created_at': DateTime.utc(
                2026,
                10,
                6,
                8,
                i * 10,
              ).toIso8601String(),
              'note': i == 0 ? 'Order placed' : '',
            },
        ]
      : [];
  json['placed_at'] = '2026-10-06T08:00:00Z';
  if (status == 'DELIVERED') {
    json['payment_status'] =
        'PAID'; // Explicit test input, never inferred by UI.
  }
  return json;
}

Order trackingFixture({
  String status = 'PREPARING',
  bool completeHistory = true,
}) => Order.fromJson(
  trackingFixtureJson(status: status, completeHistory: completeHistory),
);
