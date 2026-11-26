import '../core/config/app_config.dart';
import '../models/geo_point.dart';
import '../models/road_path.dart';
import '../services/location_service.dart';

/// Where the demo vehicle is to drive: to [stop], along [road].
class SimulatedLeg {
  const SimulatedLeg({required this.stop, this.road = const []});

  /// The stop itself, where the vehicle ends up.
  final GeoPoint stop;

  /// The roads to the stop as the server planned them (`stops[].path`).
  /// Empty when there are none: the vehicle then drives straight there.
  final List<GeoPoint> road;
}

/// The vehicle of "Demo: simulate driving".
///
/// It follows the roads of the leg it is given at an ordinary town speed
/// and stands still once it has reached the stop. Each step returns a
/// [LocationFix] shaped exactly like a reading from the phone's GPS, so
/// the rest of the app cannot tell the two apart. Pure Dart: time is
/// passed in, so tests move it with a fake clock.
class RouteSimulator {
  RouteSimulator({
    required this.position,
    this.speed = AppConfig.simulatedSpeedMetersPerSecond,
  });

  /// How exact a simulated position claims to be, in metres.
  static const double accuracy = 5;

  /// Where the vehicle is now.
  GeoPoint position;

  /// Metres per second while driving.
  final double speed;

  /// Degrees from north, kept while standing still.
  double heading = 0;

  /// The points still to drive through, the stop last.
  List<GeoPoint> _course = const [];

  /// The stop [_course] leads to, to notice when another one is given.
  GeoPoint? _destination;

  /// Drives towards the stop of [leg] for [elapsed] and returns the new
  /// position. With no leg (every stop is done) the vehicle stays where
  /// it is.
  LocationFix advance(SimulatedLeg? leg, Duration elapsed) {
    if (leg == null) {
      _destination = null;
      _course = const [];
      return _fix(moving: false);
    }
    if (leg.stop != _destination) _plan(leg);
    var step = speed * elapsed.inMilliseconds / 1000;
    var moved = false;
    while (step > 0 && _course.isNotEmpty) {
      final next = _course.first;
      final remaining = position.distanceTo(next);
      if (remaining > 1) heading = position.bearingTo(next);
      if (remaining > step) {
        position = RoadPath.between(position, next, step / remaining);
        return _fix(moving: true);
      }
      // The next point is within reach: go there and carry on from it.
      moved = moved || remaining > 0;
      position = next;
      step -= remaining;
      _course = _course.sublist(1);
    }
    // Still driving unless the stop itself was reached.
    return _fix(moving: moved && _course.isNotEmpty);
  }

  /// Works out the way to a new stop: onto its road at the nearest point,
  /// along the road, and from the road's end to the stop itself.
  void _plan(SimulatedLeg leg) {
    _destination = leg.stop;
    final joined = RoadPath.locate(leg.road, position);
    _course = [
      if (joined != null) ...RoadPath.after(leg.road, joined.along),
      leg.stop,
    ];
  }

  /// A starting point a few hundred metres south of [firstStop], used when
  /// neither the driver's home nor an earlier position is known, so the
  /// vehicle can be seen approaching the stop.
  static GeoPoint before(GeoPoint firstStop) =>
      GeoPoint(firstStop.latitude - 0.004, firstStop.longitude);

  LocationFix _fix({required bool moving}) => LocationFix(
    point: position,
    speed: moving ? speed : 0,
    heading: heading,
    accuracy: accuracy,
  );
}
