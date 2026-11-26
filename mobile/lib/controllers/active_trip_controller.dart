import 'dart:async';

import '../core/errors/api_exception.dart';
import '../models/enums.dart';
import '../models/tracking.dart';
import '../models/trip_detail.dart';
import '../services/driver_trips_api.dart';
import '../services/realtime_service.dart';
import 'base_controller.dart';
import 'driver_today_controller.dart';
import 'route_simulator.dart';
import 'trip_location_controller.dart';

/// The trip the driver is running: its students, its stops and every
/// action on them.
///
/// Each action (start, board, drop off ...) answers with the whole updated
/// trip, which simply replaces [trip]; the controller never guesses the
/// new state. It also reloads when the server says the list of students
/// changed, and turns location sharing on while the trip is in progress.
class ActiveTripController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  ActiveTripController({
    required this._api,
    required this._realtime,
    required this._sharing,
    required this._today,
  }) {
    _reconnects = _realtime.reconnected.listen((_) => refresh());
    _sharing.onPrompts = _onArrival;
    _sharing.onTripNotRunning = refresh;
    _sharing.simulationLeg = _legToTarget;
  }

  final DriverTripsApi _api;
  final RealtimeService _realtime;
  final TripLocationController _sharing;
  final DriverTodayController _today;

  int? tripId;
  TripDetail? trip;

  /// The stop the driver is looking at when it is not simply the next
  /// one: the stop the vehicle just reached, or one the driver chose.
  String? focusedStopKey;

  /// The stop the server says the vehicle has reached (by GPS).
  String? arrivedStopKey;

  /// The student whose button was tapped, to show its progress.
  int? busyStudentId;

  /// True after a request failed because the server could not be reached.
  /// Attendance cannot be recorded until a retry succeeds.
  bool connectionLost = false;

  RealtimeSubscription? _subscription;
  int? _subscribedTripId;
  StreamSubscription<void>? _reconnects;

  /// The stop shown on the trip screen: the focused one, otherwise the
  /// first that still has something to do. Null when every stop is done.
  Stop? get currentStop {
    final detail = trip;
    if (detail == null) return null;
    final key = focusedStopKey;
    if (key != null) {
      for (final stop in detail.stops) {
        if (stop.key == key) return stop;
      }
    }
    return detail.nextStop;
  }

  /// Where the vehicle should head now; the demo vehicle drives here.
  Stop? get targetStop {
    final current = currentStop;
    return current != null && !current.done ? current : trip?.nextStop;
  }

  /// The stop to head for and the roads the server planned to it, for
  /// the demo vehicle. Null when every stop is done.
  SimulatedLeg? _legToTarget() {
    final stop = targetStop;
    final point = stop?.point;
    if (stop == null || point == null) return null;
    return SimulatedLeg(stop: point, road: trip!.legTo(stop));
  }

  /// The position of [stop] in the route, counted from 1.
  int numberOf(Stop stop) {
    final stops = trip?.stops ?? const <Stop>[];
    for (var i = 0; i < stops.length; i++) {
      if (stops[i].key == stop.key) return i + 1;
    }
    return 0;
  }

  /// The stop after the current one that still has something to do. It
  /// looks ahead first and then wraps to earlier stops, so a home where
  /// nobody was in is visited again at the end.
  Stop? get stopAfterCurrent {
    final detail = trip;
    final current = currentStop;
    if (detail == null) return null;
    if (current == null) return detail.nextStop;
    final index = detail.stops.indexWhere((stop) => stop.key == current.key);
    final ordered = [
      ...detail.stops.skip(index + 1),
      ...detail.stops.take(index < 0 ? 0 : index),
    ];
    for (final stop in ordered) {
      if (!stop.done) return stop;
    }
    return null;
  }

  /// Opens trip [id]: loads it and listens for changes to it.
  Future<void> open(int id) async {
    if (tripId == id && trip != null) return refresh();
    if (tripId != id) {
      tripId = id;
      trip = null;
      loaded = false;
      focusedStopKey = null;
      arrivedStopKey = null;
    }
    _subscribe(id);
    await runLoad(() async {
      final detail = await _api.trip(id);
      if (id != tripId) return;
      _apply(detail);
    });
    connectionLost = error?.isConnectivity ?? false;
    notify();
  }

  /// Reloads quietly, keeping the trip on screen. Used when the app
  /// returns to the foreground, after a reconnect and for "Retry".
  Future<void> refresh() async {
    final id = tripId;
    if (id == null) return;
    if (trip == null) return open(id);
    try {
      final detail = await _api.trip(id);
      if (id != tripId) return;
      _apply(detail);
      connectionLost = false;
      error = null;
    } on ApiException catch (e) {
      if (e.isConnectivity) connectionLost = true;
    }
    notify();
  }

  /// Starts trip [id]. The server refuses when another trip is still
  /// running or the account is suspended; its message is returned.
  Future<ActionResult<TripDetail>> start(int id) {
    if (tripId != id) {
      tripId = id;
      trip = null;
      loaded = false;
      focusedStopKey = null;
      arrivedStopKey = null;
    }
    _subscribe(id);
    return _act(null, () => _api.start(id));
  }

  /// Ends the trip. The server refuses while a student is still waiting
  /// or on board, and says how many.
  Future<ActionResult<TripDetail>> complete() =>
      _act(null, () => _api.complete(tripId!));

  Future<ActionResult<TripDetail>> board(int studentId) =>
      _atStop(studentId, () => _api.board(tripId!, studentId));

  /// "Not at stop".
  Future<ActionResult<TripDetail>> noShow(int studentId) =>
      _atStop(studentId, () => _api.noShow(tripId!, studentId));

  /// Takes back a Board or a "Not at stop".
  Future<ActionResult<TripDetail>> undo(int studentId) =>
      _atStop(studentId, () => _api.undo(tripId!, studentId));

  /// Records a drop-off. At a home in the afternoon [input] carries the
  /// name of the adult who received the child.
  Future<ActionResult<TripDetail>> dropOff(
    int studentId, [
    DropOffInput input = const DropOffInput(),
  ]) => _atStop(studentId, () => _api.dropOff(tripId!, studentId, input));

  /// Drops off several students at a school, one request each. It stops
  /// at the first refusal; the students before it stay dropped off.
  Future<ActionResult<TripDetail>> dropOffAll(List<int> studentIds) {
    // The school stays in front afterwards, like after a single action,
    // so that "Next stop" leads on from it and skips nothing.
    final stopKey = studentIds.isEmpty ? null : _stopKeyOf(studentIds.first);
    return _act(null, () async {
      var detail = trip!;
      for (final studentId in studentIds) {
        detail = await _api.dropOff(tripId!, studentId);
        if (stopKey != null) focusedStopKey = stopKey;
        _apply(detail);
        notify();
      }
      return detail;
    });
  }

  /// "No one at home": the child stays on board and the parent is told.
  Future<ActionResult<TripDetail>> handoverIssue(int studentId) =>
      _atStop(studentId, () => _api.handoverIssue(tripId!, studentId));

  /// Brings [stop] forward on the trip screen.
  void focusStop(Stop stop) {
    focusedStopKey = stop.key;
    notify();
  }

  /// "Continue": leaves the current stop for the next one.
  void continueToNext() {
    focusedStopKey = stopAfterCurrent?.key;
    arrivedStopKey = null;
    notify();
  }

  /// An action on one student. The student's stop stays in front
  /// afterwards, so the driver can still undo before driving on.
  Future<ActionResult<TripDetail>> _atStop(
    int studentId,
    Future<TripDetail> Function() send,
  ) {
    final stopKey = _stopKeyOf(studentId);
    return _act(studentId, () async {
      final detail = await send();
      if (stopKey != null) focusedStopKey = stopKey;
      return detail;
    });
  }

  Future<ActionResult<TripDetail>> _act(
    int? studentId,
    Future<TripDetail> Function() send,
  ) async {
    final id = tripId;
    if (busy || id == null) return const ActionResult.ignored();
    busyStudentId = studentId;
    final result = await runAction(() async {
      try {
        final detail = await send();
        if (id == tripId) {
          _apply(detail);
          loaded = true;
          error = null;
          connectionLost = false;
        }
        return detail;
      } on ApiException catch (e) {
        if (e.isConnectivity) connectionLost = true;
        // A conflict means the screen is out of date (a parent reported
        // an absence, an admin changed the trip): show what is true now.
        if (e.kind == ApiErrorKind.conflict) await _reloadQuietly(id);
        rethrow;
      }
    });
    busyStudentId = null;
    notify();
    return result;
  }

  Future<void> _reloadQuietly(int id) async {
    try {
      final detail = await _api.trip(id);
      if (id == tripId) _apply(detail);
    } on ApiException {
      // The trip on screen stays; Retry reloads it.
    }
  }

  void _apply(TripDetail detail) {
    trip = detail;
    // A stop disappears when its only student is absent or was not found.
    bool exists(String? key) => detail.stops.any((stop) => stop.key == key);
    if (!exists(focusedStopKey)) focusedStopKey = null;
    if (!exists(arrivedStopKey)) arrivedStopKey = null;
    _today.applyDetail(detail);
    if (detail.trip.isRunning) {
      unawaited(_sharing.start(detail.id));
    } else if (_sharing.tripId == detail.id) {
      _sharing.stop();
    }
  }

  String? _stopKeyOf(int studentId) {
    final detail = trip;
    if (detail == null) return null;
    final current = currentStop;
    if (current != null && current.studentIds.contains(studentId)) {
      return current.key;
    }
    for (final stop in detail.stops) {
      if (!stop.done && stop.studentIds.contains(studentId)) return stop.key;
    }
    return null;
  }

  void _onArrival(List<ArrivalPrompt> prompts) {
    final detail = trip;
    if (detail == null || prompts.isEmpty) return;
    final stop = prompts.last.stopIn(detail);
    if (stop == null) return;
    arrivedStopKey = stop.key;
    if (!stop.done) focusedStopKey = stop.key;
    notify();
  }

  void _subscribe(int id) {
    if (_subscribedTripId == id) return;
    _subscription?.cancel();
    _subscribedTripId = id;
    _subscription = _realtime.subscribeTripDriverEvents(id, _onEvent);
  }

  void _onEvent(TripEvent event) {
    if (event.tripId != tripId) return;
    switch (event.type) {
      case TripEventType.arrivalPrompt:
        _onArrival(ArrivalPrompt.fromEvent(event));
      case TripEventType.rosterChanged ||
          TripEventType.sosRaised ||
          TripEventType.sosUpdated:
        refresh();
      case TripEventType.tripStatus:
        // Started or ended somewhere else (another phone, an admin).
        if (event.trip?.status != trip?.trip.status) refresh();
      default:
        break;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _reconnects?.cancel();
    _sharing.onPrompts = null;
    _sharing.onTripNotRunning = null;
    _sharing.simulationLeg = null;
    super.dispose();
  }
}
