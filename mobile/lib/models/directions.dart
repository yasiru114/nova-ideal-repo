import 'geo_point.dart';
import 'json.dart';
import 'road_path.dart';
import 'tracking.dart';

/// One instruction on the way to a stop (`StepDto`): "Turn left onto
/// Cotta Road", and how far the driver then stays on that road.
class DirectionStep {
  const DirectionStep({
    this.instruction,
    this.distanceMeters,
    this.road,
    this.maneuver,
    this.modifier,
    this.latitude,
    this.longitude,
  });

  factory DirectionStep.fromJson(JsonMap json) => DirectionStep(
    instruction: asString(json['instruction']),
    distanceMeters: asDouble(json['distanceMeters']),
    road: asString(json['road']),
    maneuver: asString(json['maneuver']),
    modifier: asString(json['modifier']),
    latitude: asDouble(json['latitude']),
    longitude: asDouble(json['longitude']),
  );

  /// A ready-made sentence, written by the server.
  final String? instruction;

  /// Metres from this manoeuvre to the next one.
  final double? distanceMeters;

  /// The road the driver is on after the manoeuvre.
  final String? road;

  /// What kind of manoeuvre it is: `depart`, `turn`, `roundabout`,
  /// `arrive` ... (the names OSRM uses).
  final String? maneuver;

  /// Its direction: `left`, `slight right`, `uturn`, `straight` ...
  final String? modifier;

  /// Where the manoeuvre happens.
  final double? latitude;
  final double? longitude;

  bool get isArrival => maneuver == 'arrive';

  bool get isDeparture => maneuver == 'depart';

  GeoPoint? get point => GeoPoint.maybe(latitude, longitude);

  JsonMap toJson() => withoutNulls({
    'instruction': instruction,
    'distanceMeters': distanceMeters,
    'road': road,
    'maneuver': maneuver,
    'modifier': modifier,
    'latitude': latitude,
    'longitude': longitude,
  });
}

/// How to drive from where the vehicle is to the next stop
/// (`DirectionsDto`). The server works it out; the app shows it.
class Directions {
  Directions({
    this.roadBased = true,
    this.target,
    this.summary,
    this.distanceMeters,
    this.minutes,
    this.path,
    this.steps = const [],
  });

  factory Directions.fromJson(JsonMap json) => Directions(
    roadBased: json['roadBased'] == null || asBool(json['roadBased']),
    target: asObject(json['target'], Stop.fromJson),
    summary: asString(json['summary']),
    distanceMeters: asDouble(json['distanceMeters']),
    minutes: asInt(json['minutes']),
    path: asString(json['path']),
    steps: asList(json['steps'], DirectionStep.fromJson),
  );

  /// False when the server could not reach its road-routing service: the
  /// path is then a straight line and the steps only say "head there".
  final bool roadBased;

  /// The next stop that is not done; null when every stop is done.
  final Stop? target;

  /// "Pick up at 42 Lake Drive".
  final String? summary;

  /// The whole way to [target], from the position that was asked about.
  final double? distanceMeters;
  final int? minutes;

  /// The roads to take, as an encoded line.
  final String? path;

  /// The first step is "Head north on Cotta Road" with the distance to
  /// the first manoeuvre; the last one is the arrival.
  final List<DirectionStep> steps;

  /// [path] as points, unpacked the first time it is asked for.
  late final List<GeoPoint> road = RoadPath.decode(path);

  JsonMap toJson() => withoutNulls({
    'roadBased': roadBased,
    'target': target?.toJson(),
    'summary': summary,
    'distanceMeters': distanceMeters,
    'minutes': minutes,
    'path': path,
    'steps': [for (final step in steps) step.toJson()],
  });
}
