import 'enums.dart';
import 'json.dart';
import 'transport_request.dart';

/// How full the vehicle is on each trip (`SeatSummary`).
class SeatSummary {
  const SeatSummary({
    this.capacity = 0,
    this.morningUsed = 0,
    this.afternoonUsed = 0,
  });

  factory SeatSummary.fromJson(JsonMap json) => SeatSummary(
    capacity: asInt(json['capacity']) ?? 0,
    morningUsed: asInt(json['morningUsed']) ?? 0,
    afternoonUsed: asInt(json['afternoonUsed']) ?? 0,
  );

  /// Student seats in the vehicle; 0 until the vehicle has been saved.
  final int capacity;
  final int morningUsed;
  final int afternoonUsed;

  int used(TripType type) =>
      type == TripType.morning ? morningUsed : afternoonUsed;

  int left(TripType type) {
    final free = capacity - used(type);
    return free < 0 ? 0 : free;
  }

  /// False when [plan] needs a trip that has no free seat. The server
  /// checks again when the driver approves; this only warns early.
  bool hasRoomFor(TripPlan? plan) {
    final needsMorning = plan == null || plan.includes(TripType.morning);
    final needsAfternoon = plan == null || plan.includes(TripType.afternoon);
    return (!needsMorning || left(TripType.morning) > 0) &&
        (!needsAfternoon || left(TripType.afternoon) > 0);
  }

  JsonMap toJson() => {
    'capacity': capacity,
    'morningUsed': morningUsed,
    'afternoonUsed': afternoonUsed,
  };
}

/// The driver's Requests tab (`DriverRequestsDto`): seat usage and every
/// request parents have sent, newest first.
class DriverRequests {
  const DriverRequests({
    this.seats = const SeatSummary(),
    this.requests = const [],
  });

  factory DriverRequests.fromJson(JsonMap json) => DriverRequests(
    seats:
        asObject(json['seats'], SeatSummary.fromJson) ?? const SeatSummary(),
    requests: asList(json['requests'], TransportRequest.fromJson),
  );

  final SeatSummary seats;
  final List<TransportRequest> requests;

  JsonMap toJson() => {
    'seats': seats.toJson(),
    'requests': [for (final request in requests) request.toJson()],
  };
}
