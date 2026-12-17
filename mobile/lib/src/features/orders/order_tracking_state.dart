import '../../core/models.dart';

// The server transition graph requires these six stages in order. Prior stages
// are derived from its authoritative current state, never from elapsed time.
const trackingStages = [
  'PENDING',
  'CONFIRMED',
  'PREPARING',
  'READY_FOR_DELIVERY',
  'OUT_FOR_DELIVERY',
  'DELIVERED',
];
bool trackingActive(String state) =>
    trackingStages.contains(state) && state != 'DELIVERED';

class TrackingStep {
  const TrackingStep({
    required this.state,
    required this.current,
    required this.completed,
    this.timestamp,
  });
  final String state;
  final bool current;
  final bool completed;
  final DateTime? timestamp;
}

List<TrackingStep> trackingSteps(Order order) {
  final current = trackingStages.indexOf(order.status);
  final events = [...order.statusHistory]
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  DateTime? time(String state) =>
      events.where((e) => e.toStatus == state).lastOrNull?.createdAt ??
      (state == 'PENDING' ? order.placedAt : null);
  if (current >= 0) {
    return [
      for (var i = 0; i < trackingStages.length; i++)
        TrackingStep(
          state: trackingStages[i],
          current: i == current,
          completed: i < current || order.status == 'DELIVERED',
          // Ignore inconsistent future events; no timestamp for a future stage.
          timestamp: i <= current ? time(trackingStages[i]) : null,
        ),
    ];
  }
  // Terminal/unknown states show only real recorded events, not an imagined
  // completed delivery path. placed_at is the genuine placement timestamp.
  final states = <String>{
    'PENDING',
    ...events.map((e) => e.toStatus),
    order.status,
  };
  return [
    for (final state in states)
      TrackingStep(
        state: state,
        current: state == order.status,
        completed: state != order.status,
        timestamp: time(state),
      ),
  ];
}
