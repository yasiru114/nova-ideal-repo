import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';
import 'sos.dart';
import 'student.dart';
import 'tracking.dart';
import 'trip_phase.dart';

/// One student on a trip, with what the driver needs at the stop
/// (`RosterEntry`).
class RosterEntry {
  const RosterEntry({
    required this.studentId,
    this.attendanceId,
    this.studentName,
    this.grade,
    this.schoolId,
    this.schoolName,
    this.status,
    this.absenceReason,
    this.boardedAt,
    this.droppedAt,
    this.receivedBy,
    this.handoverIssue = false,
    this.pickupAddress,
    this.pickupLatitude,
    this.pickupLongitude,
    this.allergies,
    this.medicalNotes,
    this.parentName,
    this.parentPhone,
    this.pickupPeople = const [],
  });

  factory RosterEntry.fromJson(JsonMap json) => RosterEntry(
    studentId: asInt(json['studentId']) ?? 0,
    attendanceId: asInt(json['attendanceId']),
    studentName: asString(json['studentName']),
    grade: asString(json['grade']),
    schoolId: asInt(json['schoolId']),
    schoolName: asString(json['schoolName']),
    status: parseWire(AttendanceStatus.values, json['status']),
    absenceReason: asString(json['absenceReason']),
    boardedAt: asInstant(json['boardedAt']),
    droppedAt: asInstant(json['droppedAt']),
    receivedBy: asString(json['receivedBy']),
    handoverIssue: asBool(json['handoverIssue']),
    pickupAddress: asString(json['pickupAddress']),
    pickupLatitude: asDouble(json['pickupLatitude']),
    pickupLongitude: asDouble(json['pickupLongitude']),
    allergies: asString(json['allergies']),
    medicalNotes: asString(json['medicalNotes']),
    parentName: asString(json['parentName']),
    parentPhone: asString(json['parentPhone']),
    pickupPeople: asList(json['pickupPeople'], PickupPerson.fromJson),
  );

  final int studentId;
  final int? attendanceId;
  final String? studentName;
  final String? grade;
  final int? schoolId;
  final String? schoolName;
  final AttendanceStatus? status;

  /// Why the parent reported the child absent.
  final String? absenceReason;
  final DateTime? boardedAt;
  final DateTime? droppedAt;

  /// The adult who took the child at the afternoon handover.
  final String? receivedBy;

  /// True after "No one at home": the child is still on board and the
  /// handover has to be tried again.
  final bool handoverIssue;
  final String? pickupAddress;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? allergies;
  final String? medicalNotes;
  final String? parentName;
  final String? parentPhone;

  /// The adults the parent allows to receive the child.
  final List<PickupPerson> pickupPeople;

  bool get isExpected => status == AttendanceStatus.expected;

  bool get isBoarded => status == AttendanceStatus.boarded;

  bool get isDroppedOff => status == AttendanceStatus.droppedOff;

  bool get isAbsent => status == AttendanceStatus.absent;

  bool get isNoShow => status == AttendanceStatus.noShow;

  /// True when the driver must be warned before the child gets on.
  bool get hasHealthNote =>
      (allergies ?? '').isNotEmpty || (medicalNotes ?? '').isNotEmpty;

  /// Allergies and medical notes as one line.
  String get healthNote => [
    if ((allergies ?? '').isNotEmpty) allergies!,
    if ((medicalNotes ?? '').isNotEmpty) medicalNotes!,
  ].join(' · ');

  String get firstName => (studentName ?? '').trim().split(RegExp(r'\s+')).first;

  GeoPoint? get pickupPoint => GeoPoint.maybe(pickupLatitude, pickupLongitude);

  JsonMap toJson() => withoutNulls({
    'attendanceId': attendanceId,
    'studentId': studentId,
    'studentName': studentName,
    'grade': grade,
    'schoolId': schoolId,
    'schoolName': schoolName,
    'status': status?.wire,
    'absenceReason': absenceReason,
    'boardedAt': boardedAt?.toIso8601String(),
    'droppedAt': droppedAt?.toIso8601String(),
    'receivedBy': receivedBy,
    'handoverIssue': handoverIssue,
    'pickupAddress': pickupAddress,
    'pickupLatitude': pickupLatitude,
    'pickupLongitude': pickupLongitude,
    'allergies': allergies,
    'medicalNotes': medicalNotes,
    'parentName': parentName,
    'parentPhone': parentPhone,
    'pickupPeople': [for (final person in pickupPeople) person.toJson()],
  });
}

/// A driver's trip with its students and ordered stops (`TripDetailDto`).
/// Every action on a trip (start, board, drop off ...) answers with the
/// updated one, so the screen always shows what the server holds.
class TripDetail {
  const TripDetail({
    required this.trip,
    this.roster = const [],
    this.stops = const [],
    this.totalDistanceKm,
    this.estimatedMinutes,
    this.roadBased = true,
    this.startLatitude,
    this.startLongitude,
    this.activeSos,
  });

  factory TripDetail.fromJson(JsonMap json) => TripDetail(
    trip: TripSummary.fromJson(asMap(json['trip'])),
    roster: asList(json['roster'], RosterEntry.fromJson),
    stops: asList(json['stops'], Stop.fromJson),
    totalDistanceKm: asDouble(json['totalDistanceKm']),
    estimatedMinutes: asInt(json['estimatedMinutes']),
    roadBased: json['roadBased'] == null || asBool(json['roadBased']),
    startLatitude: asDouble(json['startLatitude']),
    startLongitude: asDouble(json['startLongitude']),
    activeSos: asObject(json['activeSos'], Sos.fromJson),
  );

  final TripSummary trip;
  final List<RosterEntry> roster;

  /// In driving order, the one with the fewest kilometres: first every
  /// stop where children get on, then every stop where they get off. A
  /// stop whose students are all absent or were not found is left out by
  /// the server, so the list can change during a trip.
  final List<Stop> stops;
  final double? totalDistanceKm;
  final int? estimatedMinutes;

  /// False when the server could not reach its road-routing service: the
  /// paths of the stops are then straight lines.
  final bool roadBased;

  /// Where the driver sets off from (the first leg starts here).
  final double? startLatitude;
  final double? startLongitude;

  /// An SOS alert of this trip that is still open.
  final Sos? activeSos;

  int get id => trip.id;

  bool get isMorning => trip.tripType == TripType.morning;

  GeoPoint? get startPoint => GeoPoint.maybe(startLatitude, startLongitude);

  /// The part of the trip [stop] belongs to.
  TripPhase? phaseOf(Stop stop) => TripPhase.of(trip.tripType, stop.stopType);

  /// The part the trip is in: the one of the next stop. Null when every
  /// stop is done.
  TripPhase? get phase {
    final next = nextStop;
    return next == null ? null : phaseOf(next);
  }

  /// The roads to [stop] from the stop before it (for the first stop,
  /// from [startPoint]). A straight line when the server sent no road.
  List<GeoPoint> legTo(Stop stop) {
    if (stop.road.length > 1) return stop.road;
    final index = stops.indexWhere((other) => other.key == stop.key);
    final from = index > 0 ? stops[index - 1].point : startPoint;
    return [?from, ?stop.point];
  }

  RosterEntry? entry(int studentId) {
    for (final entry in roster) {
      if (entry.studentId == studentId) return entry;
    }
    return null;
  }

  /// The students of [stop], in the order the server lists them.
  List<RosterEntry> studentsAt(Stop stop) => [
    for (final id in stop.studentIds)
      if (entry(id) != null) entry(id)!,
  ];

  /// Students get ON at a home in the morning and at a school in the
  /// afternoon; everywhere else they get off.
  bool isBoardingStop(Stop stop) => phaseOf(stop) == TripPhase.collecting;

  /// The first stop that still has something to do, or null when every
  /// stop is done.
  Stop? get nextStop {
    for (final stop in stops) {
      if (!stop.done) return stop;
    }
    return null;
  }

  int get doneStops => stops.where((stop) => stop.done).length;

  List<RosterEntry> get onBoard => [
    for (final entry in roster)
      if (entry.isBoarded) entry,
  ];

  /// Reported absent by a parent, or not found at the stop.
  List<RosterEntry> get notTravelling => [
    for (final entry in roster)
      if (entry.isAbsent || entry.isNoShow) entry,
  ];

  /// Absent or not-found students of the school at [stop]. They are not
  /// in the stop's own list, so they are found through their school.
  List<RosterEntry> notTravellingTo(Stop stop) {
    final schoolId = stop.schoolId;
    return [
      for (final entry in notTravelling)
        if (schoolId != null
            ? entry.schoolId == schoolId
            : entry.schoolName == stop.name)
          entry,
    ];
  }

  /// A copy with a newer trip summary, used when a `TRIP_STATUS` event
  /// arrives; the roster and stops are reloaded separately.
  TripDetail withTrip(TripSummary updated) => TripDetail(
    trip: updated,
    roster: roster,
    stops: stops,
    totalDistanceKm: totalDistanceKm,
    estimatedMinutes: estimatedMinutes,
    roadBased: roadBased,
    startLatitude: startLatitude,
    startLongitude: startLongitude,
    activeSos: activeSos,
  );

  JsonMap toJson() => withoutNulls({
    'trip': trip.toJson(),
    'roster': [for (final entry in roster) entry.toJson()],
    'stops': [for (final stop in stops) stop.toJson()],
    'totalDistanceKm': totalDistanceKm,
    'estimatedMinutes': estimatedMinutes,
    'roadBased': roadBased,
    'startLatitude': startLatitude,
    'startLongitude': startLongitude,
    'activeSos': activeSos?.toJson(),
  });
}

/// Body of `POST .../students/{id}/drop-off` (`DropOffRequest`). At a
/// school in the morning it is empty; at home in the afternoon it carries
/// the name of the adult who received the child.
class DropOffInput {
  const DropOffInput({this.receivedBy});

  final String? receivedBy;

  JsonMap toJson() => withoutNulls({
    'receivedBy': (receivedBy ?? '').trim().isEmpty ? null : receivedBy!.trim(),
  });
}

/// The vehicle has just reached a stop (`ArrivalPrompt`). It arrives in
/// the answer to a posted position and as an `ARRIVAL_PROMPT` event.
class ArrivalPrompt {
  const ArrivalPrompt({this.stopName, this.stopType, this.studentIds = const []});

  factory ArrivalPrompt.fromJson(JsonMap json) => ArrivalPrompt(
    stopName: asString(json['stopName']),
    stopType: parseWire(StopType.values, json['stopType']),
    studentIds: asIntList(json['studentIds']),
  );

  /// The prompts carried by an `ARRIVAL_PROMPT` event; empty otherwise.
  static List<ArrivalPrompt> fromEvent(TripEvent event) =>
      event.type == TripEventType.arrivalPrompt
      ? asList(event.payload, ArrivalPrompt.fromJson)
      : const [];

  final String? stopName;
  final StopType? stopType;
  final List<int> studentIds;

  /// The stop of [trip] this prompt is about. The prompt has no stop key,
  /// so it is matched by type and by the students waiting there.
  Stop? stopIn(TripDetail trip) {
    for (final stop in trip.stops) {
      if (stop.stopType != stopType) continue;
      if (stop.name == stopName ||
          stop.studentIds.any(studentIds.contains)) {
        return stop;
      }
    }
    return null;
  }

  JsonMap toJson() => withoutNulls({
    'stopName': stopName,
    'stopType': stopType?.wire,
    'studentIds': studentIds,
  });
}

/// The answer to a posted position (`LocationAck`).
class LocationAck {
  const LocationAck({this.recordedAt, this.prompts = const []});

  factory LocationAck.fromJson(JsonMap json) => LocationAck(
    recordedAt: asInstant(json['recordedAt']),
    prompts: asList(json['prompts'], ArrivalPrompt.fromJson),
  );

  final DateTime? recordedAt;

  /// Stops the vehicle has just reached; each is reported once.
  final List<ArrivalPrompt> prompts;

  JsonMap toJson() => withoutNulls({
    'recordedAt': recordedAt?.toIso8601String(),
    'prompts': [for (final prompt in prompts) prompt.toJson()],
  });
}

/// Body of `POST /api/driver/trips/{id}/location` (`LocationUpdate`).
class LocationUpdate {
  const LocationUpdate({
    required this.point,
    this.speed,
    this.heading,
    this.accuracy,
  });

  final GeoPoint point;

  /// Metres per second.
  final double? speed;

  /// Degrees from north.
  final double? heading;

  /// Metres.
  final double? accuracy;

  JsonMap toJson() => withoutNulls({
    'latitude': point.latitude,
    'longitude': point.longitude,
    'speed': speed,
    'heading': heading,
    'accuracy': accuracy,
  });
}
