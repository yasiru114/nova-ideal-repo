import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../core/errors/api_exception.dart';
import '../models/geo_point.dart';
import '../models/road_path.dart';
import '../models/trip_detail.dart';
import '../services/driver_trips_api.dart';
import '../services/location_service.dart';
import 'base_controller.dart';
import 'route_simulator.dart';

export '../services/location_service.dart' show LocationProblem;

/// What the "sharing location" indicator on the trip screen says.
enum SharingStatus {
  /// No trip is in progress, so nothing is shared.
  off,

  /// Asking for permission and waiting for the first position.
  starting,

  /// Positions are going out.
  sharing,

  /// Positions are going out, but they are not exact.
  weakSignal,

  /// Permission is fine, but the phone has no recent position.
  waitingForFix,

  /// Location is switched off or permission was refused (see
  /// [TripLocationController.problem]).
  blocked,

  /// There is a position, but it cannot be sent (no connection).
  notSending,

  /// "Demo: simulate driving" is on; the positions are not real.
  simulated,
}

/// Shares the vehicle's position while a trip is in progress.
///
/// About every five seconds it posts the newest position to
/// `POST /api/driver/trips/{id}/location`. The position comes from the
/// phone's GPS or, in demo mode, from a [RouteSimulator]; both are sent in
/// exactly the same way. It only runs while the app is open: there is no
/// background service.
class TripLocationController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  TripLocationController({
    required this._api,
    required this._location,
    DateTime Function()? clock,
    this.interval = AppConfig.locationPublishInterval,
  }) : _clock = clock ?? DateTime.now;

  final DriverTripsApi _api;
  final LocationService _location;
  final DateTime Function() _clock;

  /// How often a position is sent.
  final Duration interval;

  /// The trip being shared, or null when sharing is off.
  int? tripId;

  /// Why the phone's position cannot be read, or null.
  LocationProblem? problem;

  /// The newest position, real or simulated.
  LocationFix? lastFix;

  /// When the server last accepted a position.
  DateTime? lastSentAt;

  /// Why the last position could not be sent, or null.
  ApiException? sendError;

  /// True while "Demo: simulate driving" is on. Real GPS is off then.
  bool simulating = false;

  /// Called when the server says the vehicle has just reached a stop.
  void Function(List<ArrivalPrompt> prompts)? onPrompts;

  /// Called when the server refuses a position because the trip is no
  /// longer in progress, so the trip screen can reload.
  void Function()? onTripNotRunning;

  /// Where the simulated vehicle should drive next: the next stop that is
  /// not finished and the roads to it, or null when there is none.
  SimulatedLeg? Function()? simulationLeg;

  StreamSubscription<LocationFix>? _fixes;
  Timer? _timer;
  RouteSimulator? _simulator;
  DateTime? _lastFixAt;
  DateTime? _lastStepAt;
  bool _starting = false;
  bool _sending = false;
  bool _locating = false;

  bool get isActive => tripId != null;

  SharingStatus get status {
    if (tripId == null) return SharingStatus.off;
    if (sendError != null) return SharingStatus.notSending;
    if (simulating) return SharingStatus.simulated;
    if (problem != null) return SharingStatus.blocked;
    if (!_hasFreshFix) {
      return _starting ? SharingStatus.starting : SharingStatus.waitingForFix;
    }
    final accuracy = lastFix?.accuracy;
    return accuracy != null && accuracy > AppConfig.weakSignalMeters
        ? SharingStatus.weakSignal
        : SharingStatus.sharing;
  }

  bool get _hasFreshFix {
    final at = _lastFixAt;
    return lastFix != null &&
        at != null &&
        _clock().difference(at) <= AppConfig.locationSilence;
  }

  /// Starts sharing for trip [id]. Calling it again for the same trip does
  /// nothing, so screens may call it whenever they see a running trip.
  Future<void> start(int id) async {
    if (tripId == id) return;
    stop();
    tripId = id;
    _timer = Timer.periodic(interval, (_) => tick());
    await _startGps();
  }

  /// Stops sharing: the trip has ended, or the driver signed out.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _fixes?.cancel();
    _fixes = null;
    _simulator = null;
    tripId = null;
    simulating = false;
    problem = null;
    sendError = null;
    lastFix = null;
    _lastFixAt = null;
    lastSentAt = null;
    _starting = false;
    notify();
  }

  /// Asks for the position again after the driver fixed a problem
  /// (granted permission, switched location on).
  Future<void> retry() async {
    if (tripId == null || simulating) return;
    sendError = null;
    await _startGps();
  }

  /// Switches to demo positions. The vehicle sets off from where it is
  /// when that is on the way to the next stop, and otherwise from the
  /// beginning of that leg. [from] (the driver's home) is only used when
  /// the leg has no road at all.
  Future<void> startSimulation({GeoPoint? from}) async {
    if (tripId == null || simulating) return;
    // The GPS is told to stop, without waiting for the phone to do so: a
    // reading that still arrives is ignored while the demo runs.
    unawaited(_fixes?.cancel());
    _fixes = null;
    _simulator = RouteSimulator(position: _demoStart(from));
    _lastStepAt = _clock();
    simulating = true;
    problem = null;
    _starting = false;
    notify();
    await tick();
  }

  GeoPoint _demoStart(GeoPoint? from) {
    final leg = simulationLeg?.call();
    final known = lastFix?.point;
    if (leg == null) return known ?? from ?? GeoPoint.colombo;
    // A real position far from the route (a laptop in another town) is
    // no place to start a demo drive from.
    final onTheWay = known == null ? null : RoadPath.locate(leg.road, known);
    if (known != null &&
        onTheWay != null &&
        onTheWay.away <= AppConfig.demoJoinMeters) {
      return known;
    }
    if (leg.road.isNotEmpty) return leg.road.first;
    return from ?? RouteSimulator.before(leg.stop);
  }

  /// Back to the phone's real GPS.
  Future<void> stopSimulation() async {
    if (!simulating) return;
    simulating = false;
    _simulator = null;
    // A simulated position must never be sent as a real one.
    lastFix = null;
    _lastFixAt = null;
    notify();
    await _startGps();
  }

  /// One round: take the newest position and send it. Runs every
  /// [interval]; tests call it directly.
  @visibleForTesting
  Future<void> tick() async {
    final id = tripId;
    if (id == null || _sending) return;
    if (simulating) {
      final now = _clock();
      var elapsed = now.difference(_lastStepAt ?? now);
      // After the app was asleep, do not jump more than half a minute.
      if (elapsed > AppConfig.locationSilence) {
        elapsed = AppConfig.locationSilence;
      }
      _lastStepAt = now;
      _accept(_simulator!.advance(simulationLeg?.call(), elapsed));
    } else if (problem != null || _starting) {
      return;
    } else if (!_hasFreshFix) {
      // A phone that is standing still may stop reporting; ask once more.
      notify();
      await _locate();
      if (!_hasFreshFix) return;
    }
    final fix = lastFix;
    if (tripId != id || fix == null) return;
    await _send(id, fix);
  }

  Future<void> _startGps() async {
    final id = tripId;
    if (id == null || _starting) return;
    _starting = true;
    notify();
    await _locate();
    _starting = false;
    if (tripId != id || simulating) return;
    notify();
    if (problem == null) {
      _listen();
      await tick();
    }
  }

  /// Reads the position once. Sets [problem] when it cannot.
  Future<void> _locate() async {
    final id = tripId;
    if (_locating || id == null) return;
    _locating = true;
    final result = await _location.currentPosition();
    _locating = false;
    if (tripId != id || simulating || isDisposed) return;
    final fix = result.fix;
    if (fix != null) {
      problem = null;
      _accept(fix);
    } else {
      problem = result.problem;
    }
    notify();
  }

  void _listen() {
    _fixes?.cancel();
    _fixes = _location
        .positionStream(distanceFilterMeters: 0)
        .listen(
          (fix) {
            if (simulating) return;
            problem = null;
            _accept(fix);
            notify();
          },
          // The stream fails when location is switched off or permission
          // is taken away mid-trip; reading once more tells which.
          onError: (Object _) {
            _fixes?.cancel();
            _fixes = null;
            _locate();
          },
        );
  }

  void _accept(LocationFix fix) {
    lastFix = fix;
    _lastFixAt = _clock();
  }

  Future<void> _send(int id, LocationFix fix) async {
    _sending = true;
    try {
      final ack = await _api.postLocation(
        id,
        LocationUpdate(
          point: fix.point,
          speed: fix.speed,
          heading: fix.heading,
          accuracy: fix.accuracy,
        ),
      );
      if (tripId != id) return;
      lastSentAt = _clock();
      sendError = null;
      if (ack.prompts.isNotEmpty) onPrompts?.call(ack.prompts);
    } on ApiException catch (e) {
      if (tripId != id) return;
      sendError = e;
      // 409: "Location is only shared while a trip is in progress."
      // 403 and 404: the trip is not this driver's to share any more.
      if (e.kind == ApiErrorKind.conflict ||
          e.kind == ApiErrorKind.forbidden ||
          e.kind == ApiErrorKind.notFound) {
        stop();
        onTripNotRunning?.call();
      }
    } finally {
      _sending = false;
      notify();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fixes?.cancel();
    super.dispose();
  }
}
