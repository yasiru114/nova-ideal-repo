import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';
import 'road_path.dart';
import 'trip_phase.dart';

/// One stop of a driver's standing route (`RouteStopDto`).
class RouteStop {
  RouteStop({
    this.id,
    this.stopOrder,
    this.stopType,
    this.name,
    this.latitude,
    this.longitude,
    this.studentId,
    this.schoolId,
    this.distanceFromPreviousKm,
    this.minutesFromPrevious,
    this.path,
  });

  factory RouteStop.fromJson(JsonMap json) => RouteStop(
    id: asInt(json['id']),
    stopOrder: asInt(json['stopOrder']),
    stopType: parseWire(StopType.values, json['stopType']),
    name: asString(json['name']),
    latitude: asDouble(json['latitude']),
    longitude: asDouble(json['longitude']),
    studentId: asInt(json['studentId']),
    schoolId: asInt(json['schoolId']),
    distanceFromPreviousKm: asDouble(json['distanceFromPreviousKm']),
    minutesFromPrevious: asInt(json['minutesFromPrevious']),
    path: asString(json['path']),
  );

  final int? id;

  /// 0 is where the driver starts from (home); 1 is the first real stop.
  final int? stopOrder;
  final StopType? stopType;
  final String? name;
  final double? latitude;
  final double? longitude;
  final int? studentId;
  final int? schoolId;

  /// The drive from the stop before this one: how far, how long, and the
  /// roads taken as an encoded line. The start point has none.
  final double? distanceFromPreviousKm;
  final int? minutesFromPrevious;
  final String? path;

  /// [path] as points, unpacked the first time it is asked for.
  late final List<GeoPoint> road = RoadPath.decode(path);

  bool get isStart => stopType == StopType.start;

  bool get isSchool => stopType == StopType.school;

  GeoPoint? get point => GeoPoint.maybe(latitude, longitude);

  JsonMap toJson() => withoutNulls({
    'id': id,
    'stopOrder': stopOrder,
    'stopType': stopType?.wire,
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'studentId': studentId,
    'schoolId': schoolId,
    'distanceFromPreviousKm': distanceFromPreviousKm,
    'minutesFromPrevious': minutesFromPrevious,
    'path': path,
  });
}

/// The planned route of the morning or the afternoon trip (`RouteDto`):
/// every stop in driving order, for every student who has a seat. The
/// first stop is where the driver starts from.
class DriverRoute {
  const DriverRoute({
    this.id,
    this.driverId,
    this.driverName,
    this.vehicleRegistrationNo,
    this.tripType,
    this.name,
    this.totalDistanceKm,
    this.estimatedMinutes,
    this.manualOrder = false,
    this.roadBased = true,
    this.updatedAt,
    this.stops = const [],
  });

  factory DriverRoute.fromJson(JsonMap json) => DriverRoute(
    id: asInt(json['id']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    vehicleRegistrationNo: asString(json['vehicleRegistrationNo']),
    tripType: parseWire(TripType.values, json['tripType']),
    name: asString(json['name']),
    totalDistanceKm: asDouble(json['totalDistanceKm']),
    estimatedMinutes: asInt(json['estimatedMinutes']),
    manualOrder: asBool(json['manualOrder']),
    roadBased: json['roadBased'] == null || asBool(json['roadBased']),
    updatedAt: asInstant(json['updatedAt']),
    stops: asList(json['stops'], RouteStop.fromJson),
  );

  final int? id;
  final int? driverId;
  final String? driverName;
  final String? vehicleRegistrationNo;
  final TripType? tripType;
  final String? name;
  final double? totalDistanceKm;
  final int? estimatedMinutes;

  /// True when an administrator arranged the stops by hand.
  final bool manualOrder;

  /// False when the server could not reach its road-routing service: the
  /// paths of the stops are then straight lines.
  final bool roadBased;
  final DateTime? updatedAt;
  final List<RouteStop> stops;

  /// The part of the trip [stop] belongs to; null for the start point.
  TripPhase? phaseOf(RouteStop stop) => TripPhase.of(tripType, stop.stopType);

  /// The roads to [stop] from the stop before it. A straight line when
  /// the server sent no road; empty for the start point.
  List<GeoPoint> legTo(RouteStop stop) {
    if (stop.road.length > 1) return stop.road;
    final index = stops.indexOf(stop);
    if (index <= 0) return const [];
    return [?stops[index - 1].point, ?stop.point];
  }

  JsonMap toJson() => withoutNulls({
    'id': id,
    'driverId': driverId,
    'driverName': driverName,
    'vehicleRegistrationNo': vehicleRegistrationNo,
    'tripType': tripType?.wire,
    'name': name,
    'totalDistanceKm': totalDistanceKm,
    'estimatedMinutes': estimatedMinutes,
    'manualOrder': manualOrder,
    'roadBased': roadBased,
    'updatedAt': updatedAt?.toIso8601String(),
    'stops': [for (final stop in stops) stop.toJson()],
  });
}
