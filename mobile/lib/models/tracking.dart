import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';
import 'road_path.dart';
import 'student.dart';

/// One GPS fix of the bus (`LocationPoint`, and the `LOCATION` event).
class LocationPoint {
  const LocationPoint({
    required this.latitude,
    required this.longitude,
    this.speed,
    this.heading,
    this.recordedAt,
  });

  factory LocationPoint.fromJson(JsonMap json) => LocationPoint(
    latitude: asDouble(json['latitude']) ?? 0,
    longitude: asDouble(json['longitude']) ?? 0,
    speed: asDouble(json['speed']),
    heading: asDouble(json['heading']),
    recordedAt: asInstant(json['recordedAt']),
  );

  final double latitude;
  final double longitude;
  final double? speed;
  final double? heading;
  final DateTime? recordedAt;

  GeoPoint get point => GeoPoint(latitude, longitude);

  JsonMap toJson() => withoutNulls({
    'latitude': latitude,
    'longitude': longitude,
    'speed': speed,
    'heading': heading,
    'recordedAt': recordedAt?.toIso8601String(),
  });
}

/// One trip of a driver on one day (`TripSummaryDto`).
class TripSummary {
  const TripSummary({
    required this.id,
    this.tripDate,
    this.tripType,
    this.status,
    this.scheduledStart,
    this.startedAt,
    this.completedAt,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicleRegistrationNo,
    this.totalStudents = 0,
    this.expected = 0,
    this.absent = 0,
    this.boarded = 0,
    this.droppedOff = 0,
    this.noShow = 0,
    this.schools = 0,
    this.lastLatitude,
    this.lastLongitude,
    this.lastSpeed,
    this.lastHeading,
    this.lastLocationAt,
    this.locationStale = false,
  });

  factory TripSummary.fromJson(JsonMap json) => TripSummary(
    id: asInt(json['id']) ?? 0,
    tripDate: asDay(json['tripDate']),
    tripType: parseWire(TripType.values, json['tripType']),
    status: parseWire(TripStatus.values, json['status']),
    scheduledStart: asClock(json['scheduledStart']),
    startedAt: asInstant(json['startedAt']),
    completedAt: asInstant(json['completedAt']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    driverPhone: asString(json['driverPhone']),
    vehicleRegistrationNo: asString(json['vehicleRegistrationNo']),
    totalStudents: asInt(json['totalStudents']) ?? 0,
    expected: asInt(json['expected']) ?? 0,
    absent: asInt(json['absent']) ?? 0,
    boarded: asInt(json['boarded']) ?? 0,
    droppedOff: asInt(json['droppedOff']) ?? 0,
    noShow: asInt(json['noShow']) ?? 0,
    schools: asInt(json['schools']) ?? 0,
    lastLatitude: asDouble(json['lastLatitude']),
    lastLongitude: asDouble(json['lastLongitude']),
    lastSpeed: asDouble(json['lastSpeed']),
    lastHeading: asDouble(json['lastHeading']),
    lastLocationAt: asInstant(json['lastLocationAt']),
    locationStale: asBool(json['locationStale']),
  );

  final int id;
  final Day? tripDate;
  final TripType? tripType;
  final TripStatus? status;
  final ClockTime? scheduledStart;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? vehicleRegistrationNo;
  final int totalStudents;
  final int expected;
  final int absent;
  final int boarded;
  final int droppedOff;
  final int noShow;
  final int schools;
  final double? lastLatitude;
  final double? lastLongitude;

  /// Metres per second and degrees from north, as the driver's phone
  /// reported them with the last position.
  final double? lastSpeed;
  final double? lastHeading;
  final DateTime? lastLocationAt;
  final bool locationStale;

  bool get isRunning => status == TripStatus.inProgress;

  bool get isScheduled => status == TripStatus.scheduled;

  bool get isCompleted => status == TripStatus.completed;

  /// Where the vehicle was last seen, if it has reported a position.
  GeoPoint? get lastPoint => GeoPoint.maybe(lastLatitude, lastLongitude);

  JsonMap toJson() => withoutNulls({
    'id': id,
    'tripDate': tripDate?.toIso(),
    'tripType': tripType?.wire,
    'status': status?.wire,
    'scheduledStart': scheduledStart?.toIso(),
    'startedAt': startedAt?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'driverId': driverId,
    'driverName': driverName,
    'driverPhone': driverPhone,
    'vehicleRegistrationNo': vehicleRegistrationNo,
    'totalStudents': totalStudents,
    'expected': expected,
    'absent': absent,
    'boarded': boarded,
    'droppedOff': droppedOff,
    'noShow': noShow,
    'schools': schools,
    'lastLatitude': lastLatitude,
    'lastLongitude': lastLongitude,
    'lastSpeed': lastSpeed,
    'lastHeading': lastHeading,
    'lastLocationAt': lastLocationAt?.toIso8601String(),
    'locationStale': locationStale,
  });
}

/// A stop on a trip (`StopDto`). A parent only ever receives their own
/// child's home stop and school.
class Stop {
  Stop({
    this.key,
    this.order,
    this.stopType,
    this.name,
    this.latitude,
    this.longitude,
    this.studentIds = const [],
    this.distanceFromPreviousKm,
    this.minutesFromPrevious,
    this.path,
    this.done = false,
  });

  factory Stop.fromJson(JsonMap json) => Stop(
    key: asString(json['key']),
    order: asInt(json['order']),
    stopType: parseWire(StopType.values, json['stopType']),
    name: asString(json['name']),
    latitude: asDouble(json['latitude']),
    longitude: asDouble(json['longitude']),
    studentIds: asIntList(json['studentIds']),
    distanceFromPreviousKm: asDouble(json['distanceFromPreviousKm']),
    minutesFromPrevious: asInt(json['minutesFromPrevious']),
    path: asString(json['path']),
    done: asBool(json['done']),
  );

  final String? key;
  final int? order;
  final StopType? stopType;
  final String? name;
  final double? latitude;
  final double? longitude;
  final List<int> studentIds;

  /// The drive from the stop before this one (for the first stop, from
  /// where the driver starts): how far, how long, and the roads taken as
  /// an encoded line. The driver's screens use them; a parent's do not.
  final double? distanceFromPreviousKm;
  final int? minutesFromPrevious;
  final String? path;
  final bool done;

  /// [path] as points, unpacked the first time it is asked for.
  late final List<GeoPoint> road = RoadPath.decode(path);

  bool get isSchool => stopType == StopType.school;

  /// The school of a school stop. The server names such a stop `S:<id>`.
  int? get schoolId {
    final text = key ?? '';
    return isSchool && text.startsWith('S:')
        ? int.tryParse(text.substring(2))
        : null;
  }

  GeoPoint? get point => GeoPoint.maybe(latitude, longitude);

  JsonMap toJson() => withoutNulls({
    'key': key,
    'order': order,
    'stopType': stopType?.wire,
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'studentIds': studentIds,
    'distanceFromPreviousKm': distanceFromPreviousKm,
    'minutesFromPrevious': minutesFromPrevious,
    'path': path,
    'done': done,
  });
}

/// Everything the parent's tracking screen shows for one child
/// (`TrackingDto`).
class Tracking {
  const Tracking({
    required this.studentId,
    this.studentName,
    this.assignment,
    this.trip,
    this.attendanceStatus,
    this.boardedAt,
    this.droppedAt,
    this.lastLocation,
    this.live = false,
    this.stale = false,
    this.secondsSinceUpdate,
    this.etaMinutes,
    this.stops = const [],
    this.childStop,
    this.statusText,
  });

  factory Tracking.fromJson(JsonMap json) => Tracking(
    studentId: asInt(json['studentId']) ?? 0,
    studentName: asString(json['studentName']),
    assignment: asObject(json['assignment'], AssignmentSummary.fromJson),
    trip: asObject(json['trip'], TripSummary.fromJson),
    attendanceStatus: parseWire(
      AttendanceStatus.values,
      json['attendanceStatus'],
    ),
    boardedAt: asInstant(json['boardedAt']),
    droppedAt: asInstant(json['droppedAt']),
    lastLocation: asObject(json['lastLocation'], LocationPoint.fromJson),
    live: asBool(json['live']),
    stale: asBool(json['stale']),
    secondsSinceUpdate: asInt(json['secondsSinceUpdate']),
    etaMinutes: asInt(json['etaMinutes']),
    stops: asList(json['stops'], Stop.fromJson),
    childStop: asObject(json['childStop'], Stop.fromJson),
    statusText: asString(json['statusText']),
  );

  final int studentId;
  final String? studentName;

  /// Null when the child has no driver yet.
  final AssignmentSummary? assignment;

  /// Null when there is no trip for the child today.
  final TripSummary? trip;
  final AttendanceStatus? attendanceStatus;
  final DateTime? boardedAt;
  final DateTime? droppedAt;

  /// The newest bus position, sent only while the trip is in progress.
  final LocationPoint? lastLocation;

  /// True while fresh positions keep arriving.
  final bool live;

  /// True when the trip is running but the position is old or missing.
  final bool stale;
  final int? secondsSinceUpdate;

  /// Minutes until the bus reaches [childStop], counted from the moment
  /// the server answered.
  final int? etaMinutes;

  /// The child's own home stop and school.
  final List<Stop> stops;

  /// The stop the child is travelling to next.
  final Stop? childStop;

  /// A ready-made sentence for the status card.
  final String? statusText;

  bool get hasDriver => assignment != null;

  bool get tripRunning => trip?.isRunning ?? false;

  Stop? get schoolStop {
    for (final stop in stops) {
      if (stop.isSchool) return stop;
    }
    return null;
  }

  Stop? get homeStop {
    for (final stop in stops) {
      if (!stop.isSchool) return stop;
    }
    return null;
  }

  /// A copy with a newer bus position, used when a live event arrives.
  Tracking withLocation(LocationPoint location) => Tracking(
    studentId: studentId,
    studentName: studentName,
    assignment: assignment,
    trip: trip,
    attendanceStatus: attendanceStatus,
    boardedAt: boardedAt,
    droppedAt: droppedAt,
    lastLocation: location,
    live: true,
    stale: false,
    secondsSinceUpdate: 0,
    etaMinutes: etaMinutes,
    stops: stops,
    childStop: childStop,
    statusText: statusText,
  );

  JsonMap toJson() => withoutNulls({
    'studentId': studentId,
    'studentName': studentName,
    'assignment': assignment?.toJson(),
    'trip': trip?.toJson(),
    'attendanceStatus': attendanceStatus?.wire,
    'boardedAt': boardedAt?.toIso8601String(),
    'droppedAt': droppedAt?.toIso8601String(),
    'lastLocation': lastLocation?.toJson(),
    'live': live,
    'stale': stale,
    'secondsSinceUpdate': secondsSinceUpdate,
    'etaMinutes': etaMinutes,
    'stops': [for (final stop in stops) stop.toJson()],
    'childStop': childStop?.toJson(),
    'statusText': statusText,
  });
}

/// A message on `/topic/trips/{tripId}`: `{ type, tripId, payload, at }`.
class TripEvent {
  const TripEvent({this.type, this.tripId, this.payload, this.at});

  factory TripEvent.fromJson(JsonMap json) => TripEvent(
    type: parseWire(TripEventType.values, json['type']),
    tripId: asInt(json['tripId']),
    payload: json['payload'],
    at: asInstant(json['at']),
  );

  final TripEventType? type;
  final int? tripId;
  final Object? payload;
  final DateTime? at;

  /// The bus position carried by a `LOCATION` event.
  LocationPoint? get location =>
      type == TripEventType.location && payload is Map
      ? LocationPoint.fromJson(asMap(payload))
      : null;

  /// The trip carried by a `TRIP_STATUS` event.
  TripSummary? get trip => type == TripEventType.tripStatus && payload is Map
      ? TripSummary.fromJson(asMap(payload))
      : null;
}
