import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../core/errors/api_exception.dart';
import '../models/directions.dart';
import '../models/geo_point.dart';
import '../models/road_path.dart';
import '../models/tracking.dart';
import '../services/driver_trips_api.dart';
import 'active_trip_controller.dart';
import 'base_controller.dart';
import 'trip_location_controller.dart';

/// Guides the driver to the next stop of the running trip, turn by turn.
///
/// The server works the directions out (`GET .../directions`); this
/// controller asks for them when the trip screen opens, when the next
/// stop changes and about every fifteen seconds while the vehicle's
/// position is known. Between two answers it keeps the distances current
/// by measuring how far along the suggested road the vehicle has come.
///
/// While there is no answer (the first request is on its way, or it
/// failed) it falls back to the leg the trip itself planned, so the
/// screen always has a road to draw and a distance to show. The same
/// happens when the driver heads for a stop out of order: the server
/// only gives directions to the first stop that is not done.
class TripDirectionsController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  TripDirectionsController({
    required this._api,
    required this._trip,
    required this._sharing,
    DateTime Function()? clock,
    this.refreshEvery = AppConfig.directionsRefresh,
  }) : _clock = clock ?? DateTime.now;

  /// A manoeuvre stays "next" until the vehicle is this far past it.
  static const double _passedMeters = 10;

  /// The vehicle has "moved" once it is this far from where it was.
  static const double _movedMeters = 30;

  final DriverTripsApi _api;
  final ActiveTripController _trip;
  final TripLocationController _sharing;
  final DateTime Function() _clock;

  /// How often fresh directions are asked for.
  final Duration refreshEvery;

  /// The server's last answer for the stop the vehicle is heading to. A
  /// failed request leaves it as it was; a new next stop clears it.
  Directions? answer;

  bool _watching = false;
  bool _asking = false;
  Timer? _timer;

  /// The stop [answer] is (or will be) for.
  String? _targetKey;

  /// When, and from which position, the server was last asked.
  DateTime? _askedAt;
  GeoPoint? _askedFrom;

  /// The road being followed: the server's answer or, without one, the
  /// leg the trip planned. [_length] is its length in metres.
  List<GeoPoint> _road = const [];
  double _length = 0;

  /// For each step of [answer], the metres from the start of [_road] to
  /// its manoeuvre.
  List<double> _maneuverAt = const [];

  /// How many metres of the drawn [_road] stand for one metre the server
  /// names; the two differ by a few metres in a kilometre.
  double _stretch = 1;

  /// Where the vehicle is on [_road]; null while its position is unknown.
  PathPosition? _onRoad;

  /// The stop the driver is guided to: the one the trip is heading for.
  Stop? get target => _running ? _trip.targetStop : null;

  /// False when the roads shown are only straight lines, because the
  /// server could not reach its road-routing service.
  bool get roadBased =>
      (answer?.roadBased ?? true) && (_trip.trip?.roadBased ?? true);

  /// "Pick up at 42 Lake Drive", once the server has answered.
  String? get summary => answer?.summary;

  /// The manoeuvre that comes next ("Turn right onto Nawala Road"); null
  /// while there is no answer.
  DirectionStep? get maneuver {
    final index = _maneuverIndex;
    return index == null ? null : answer!.steps[index];
  }

  /// Metres from the vehicle to [maneuver]. Measured on the drawn road
  /// and told in the server's metres, so it agrees with [metersToStop].
  double? get metersToManeuver {
    final index = _maneuverIndex;
    if (index == null) return null;
    return math.max(0, _maneuverAt[index] - _along) / _stretch;
  }

  /// The instructions still ahead: the road being driven first, the
  /// arrival last.
  List<DirectionStep> get stepsAhead {
    final index = _maneuverIndex;
    if (index == null) return const [];
    return answer!.steps.sublist(math.max(0, index - 1));
  }

  /// Metres still to drive to [target].
  double? get metersToStop {
    final km = target?.distanceFromPreviousKm;
    final whole = answer?.distanceMeters ?? (km == null ? null : km * 1000);
    return whole == null ? null : whole * _shareLeft;
  }

  /// Minutes still to drive to [target], rounded up.
  int? get minutesToStop {
    final whole = answer?.minutes ?? target?.minutesFromPrevious;
    return whole == null ? null : (whole * _shareLeft).ceil();
  }

  /// The road from the vehicle to [target], for the map.
  List<GeoPoint> get roadAhead => RoadPath.after(_road, _along);

  /// Starts guiding. The trip screen calls it once it shows a running
  /// trip, and [unwatch] when it closes.
  void watch() {
    if (_watching) return;
    _watching = true;
    _trip.addListener(_onTrip);
    _sharing.addListener(_onPosition);
    _timer = Timer.periodic(refreshEvery, (_) => tick());
    _onTrip();
  }

  /// Stops guiding: no more requests, and nothing is kept. It does not
  /// notify, because a closing screen calls it.
  void unwatch() {
    if (!_watching) return;
    _watching = false;
    _timer?.cancel();
    _timer = null;
    _trip.removeListener(_onTrip);
    _sharing.removeListener(_onPosition);
    answer = null;
    error = null;
    _targetKey = null;
    _askedAt = null;
    _askedFrom = null;
    _road = const [];
    _length = 0;
    _maneuverAt = const [];
    _stretch = 1;
    _onRoad = null;
  }

  /// The regular refresh. Runs every [refreshEvery]; tests call it
  /// directly. Without a position there is nothing new to ask about.
  @visibleForTesting
  Future<void> tick() async {
    if (_sharing.lastFix != null) await _ask();
  }

  bool get _running => _trip.trip?.trip.isRunning ?? false;

  /// The server gives directions to the first stop that is not done. It
  /// cannot be asked about any other stop.
  bool get _serverGuidesThere {
    final key = _targetKey;
    return key != null && key == _trip.trip?.nextStop?.key;
  }

  /// Metres the vehicle has come along [_road]. A vehicle that is not on
  /// that road (or whose position is unknown) counts as at its start.
  double get _along {
    final spot = _onRoad;
    return spot == null || spot.away > AppConfig.offRouteMeters
        ? 0
        : spot.along;
  }

  /// The part of [_road] still ahead, from 1 (all of it) to 0.
  double get _shareLeft =>
      _length <= 0 ? 1 : ((_length - _along) / _length).clamp(0.0, 1.0);

  /// Which step's manoeuvre comes next: the first one the vehicle has
  /// not passed. The first step is the road being driven, never "next".
  int? get _maneuverIndex {
    if (_maneuverAt.isEmpty) return null;
    for (var i = 1; i < _maneuverAt.length; i++) {
      if (_maneuverAt[i] >= _along - _passedMeters) return i;
    }
    return _maneuverAt.length - 1;
  }

  /// The trip changed: a new next stop needs new directions, and a trip
  /// that is no longer running needs none.
  void _onTrip() {
    final key = target?.key;
    if (key == _targetKey) return;
    _targetKey = key;
    answer = null;
    error = null;
    _measure();
    notify();
    if (key != null) unawaited(_ask());
  }

  /// The vehicle moved: measure again, and ask the server early when its
  /// position has just become known or it has left the suggested road.
  void _onPosition() {
    final position = _sharing.lastFix?.point;
    _onRoad = position == null ? null : RoadPath.locate(_road, position);
    notify();
    final asked = _askedAt;
    if (position == null || asked == null) return;
    final from = _askedFrom;
    if (from == null) {
      // The last request could not say where the vehicle was.
      unawaited(_ask());
      return;
    }
    final offRoad =
        answer != null && (_onRoad?.away ?? 0) > AppConfig.offRouteMeters;
    // A vehicle parked beside the road must not ask again and again.
    final moved = position.distanceTo(from) > _movedMeters;
    final waited =
        _clock().difference(asked) >= AppConfig.directionsMinimumGap;
    if (offRoad && moved && waited) unawaited(_ask());
  }

  /// Works out everything that depends on the road being followed.
  void _measure() {
    final live = answer?.road ?? const <GeoPoint>[];
    final stop = target;
    _road = live.length > 1
        ? live
        : (stop == null ? const [] : _trip.trip!.legTo(stop));
    _length = RoadPath.lengthOf(_road);
    _placeManeuvers();
    final position = _sharing.lastFix?.point;
    _onRoad = position == null ? null : RoadPath.locate(_road, position);
  }

  /// Each step says how far it runs, so the manoeuvre of a step lies
  /// where the steps before it end. Those distances are stretched to the
  /// length of the drawn road, which differs from them by a few metres.
  void _placeManeuvers() {
    final steps = answer?.steps ?? const <DirectionStep>[];
    var all = 0.0;
    for (final step in steps) {
      all += step.distanceMeters ?? 0;
    }
    _stretch = all <= 0 || _length <= 0 ? 1 : _length / all;
    final places = <double>[];
    var before = 0.0;
    for (final step in steps) {
      places.add(before * _stretch);
      before += step.distanceMeters ?? 0;
    }
    _maneuverAt = places;
  }

  Future<void> _ask() async {
    final id = _trip.tripId;
    final key = _targetKey;
    if (!_watching || _asking || id == null || !_serverGuidesThere) return;
    _asking = true;
    final from = _sharing.lastFix?.point;
    _askedAt = _clock();
    _askedFrom = from;
    Directions? fresh;
    ApiException? failure;
    try {
      fresh = await _api.directions(id, from: from);
    } on ApiException catch (e) {
      failure = e;
    }
    _asking = false;
    if (!_watching || isDisposed) return;
    // The next stop changed while the server was answering: that answer
    // is for the wrong stop, so ask again.
    if (key != _targetKey) return _ask();
    if (fresh != null && fresh.target?.key == key) {
      answer = fresh;
      error = null;
      _measure();
    } else {
      // The last answer stays; without one the planned leg is shown. An
      // answer for another stop means the trip here is out of date; the
      // trip reloads itself and this is asked again.
      error = failure;
    }
    notify();
  }

  @override
  void dispose() {
    unwatch();
    super.dispose();
  }
}
