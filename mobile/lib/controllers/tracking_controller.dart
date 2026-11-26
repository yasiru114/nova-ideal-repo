import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../models/enums.dart';
import '../models/tracking.dart';
import '../services/realtime_service.dart';
import '../services/tracking_api.dart';
import 'base_controller.dart';
import 'rules_controller.dart';

/// How trustworthy the bus position is while a trip is running.
enum BusSignal {
  /// Fresh positions keep arriving.
  live,

  /// The last position is old; it is shown as "last known", never as live.
  stale,

  /// The trip has started but no position has arrived yet.
  unavailable,
}

/// Live tracking for the selected child.
///
/// It loads over REST, applies `LOCATION` events from the socket on top,
/// and reloads over REST every [refreshEvery] and after a reconnect, so
/// the screen keeps working when the socket is down.
class TrackingController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  TrackingController({
    required this._api,
    required this._realtime,
    required this._rules,
    DateTime Function()? clock,
    this.refreshEvery = AppConfig.trackingRefresh,
  }) : _clock = clock ?? DateTime.now {
    _reconnects = _realtime.reconnected.listen((_) => refresh());
  }

  final TrackingApi _api;
  final RealtimeService _realtime;
  final RulesController _rules;
  final DateTime Function() _clock;
  final Duration refreshEvery;

  int? studentId;
  Tracking? tracking;

  /// When [tracking] was received; the ETA counts from here.
  DateTime? fetchedAt;

  // The age of the bus position is measured with the device clock only
  // (age reported by the server + time passed since), so a phone whose
  // clock is wrong does not make a live bus look stale.
  DateTime? _fixSeenAt;
  int _fixAgeWhenSeen = 0;

  RealtimeSubscription? _tripSubscription;
  int? _subscribedTripId;
  StreamSubscription<void>? _reconnects;
  Timer? _refreshTimer;
  Timer? _tickTimer;
  bool _paused = false;

  /// Starts tracking [forStudentId], replacing any child tracked before.
  Future<void> watch(int forStudentId) async {
    if (studentId != forStudentId) {
      studentId = forStudentId;
      tracking = null;
      fetchedAt = null;
      loaded = false;
      _unsubscribe();
    }
    _startTimers();
    await _load(showLoading: true);
  }

  /// Reloads quietly, keeping the current data on screen meanwhile.
  Future<void> refresh() => _load(showLoading: false);

  /// Stops the timers while the app is in the background.
  void pause() {
    _paused = true;
    _stopTimers();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    if (studentId == null) return;
    _startTimers();
    refresh();
  }

  /// Stops tracking, for example when the last child is removed.
  void clear() {
    studentId = null;
    tracking = null;
    fetchedAt = null;
    loaded = false;
    _stopTimers();
    _unsubscribe();
    notify();
  }

  /// Seconds since the bus position was recorded, or null without one.
  int? get secondsSinceFix {
    final seenAt = _fixSeenAt;
    if (seenAt == null || tracking?.lastLocation == null) return null;
    return _fixAgeWhenSeen + _clock().difference(seenAt).inSeconds;
  }

  /// Null when no trip is running (nothing to show on the map as a bus).
  BusSignal? get signal {
    final current = tracking;
    if (current == null || !current.tripRunning) return null;
    final age = secondsSinceFix;
    if (age == null) return BusSignal.unavailable;
    return age > _rules.rules.staleLocationSeconds
        ? BusSignal.stale
        : BusSignal.live;
  }

  /// When the bus should reach the child's next stop.
  DateTime? get eta {
    final minutes = tracking?.etaMinutes;
    final from = fetchedAt;
    if (minutes == null || from == null) return null;
    return from.add(Duration(minutes: minutes));
  }

  /// Rebuilds the views so "Live · 8s ago" keeps counting and a silent bus
  /// turns stale on time.
  @visibleForTesting
  void tick() {
    if (tracking?.tripRunning ?? false) notify();
  }

  Future<void> _load({required bool showLoading}) async {
    final id = studentId;
    if (id == null) return;
    Future<void> body() async {
      final result = await _api.tracking(id);
      // The child may have been switched while the request was running.
      if (id != studentId || isDisposed) return;
      _apply(result);
    }

    if (showLoading || !loaded) {
      await runLoad(body);
    } else {
      try {
        await body();
        error = null;
      } catch (_) {
        // A failed background refresh keeps the last data; the position
        // simply ages into the stale state.
      }
      notify();
    }
  }

  void _apply(Tracking result) {
    tracking = result;
    fetchedAt = _clock();
    if (result.lastLocation != null) {
      _fixSeenAt = fetchedAt;
      _fixAgeWhenSeen = result.secondsSinceUpdate ?? 0;
    } else {
      _fixSeenAt = null;
    }
    _subscribe(result.trip?.id);
  }

  void _subscribe(int? tripId) {
    if (tripId == _subscribedTripId) return;
    _unsubscribe();
    if (tripId == null) return;
    _subscribedTripId = tripId;
    _tripSubscription = _realtime.subscribeTripEvents(tripId, _onTripEvent);
  }

  void _unsubscribe() {
    _tripSubscription?.cancel();
    _tripSubscription = null;
    _subscribedTripId = null;
  }

  void _onTripEvent(TripEvent event) {
    final current = tracking;
    if (current == null || event.tripId != current.trip?.id) return;
    final location = event.location;
    if (location != null && current.tripRunning) {
      tracking = current.withLocation(location);
      _fixSeenAt = _clock();
      _fixAgeWhenSeen = 0;
      notify();
    } else if (event.type == TripEventType.tripStatus ||
        event.type == TripEventType.location ||
        event.type == TripEventType.attendance ||
        event.type == TripEventType.rosterChanged) {
      // The trip started or ended, or a child boarded or got off: the
      // status sentence, the stops and the ETA come from the server, so
      // reload them.
      refresh();
    }
  }

  void _startTimers() {
    if (_paused) return;
    _refreshTimer ??= Timer.periodic(refreshEvery, (_) => refresh());
    _tickTimer ??= Timer.periodic(const Duration(seconds: 5), (_) => tick());
  }

  void _stopTimers() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  @override
  void dispose() {
    _stopTimers();
    _unsubscribe();
    _reconnects?.cancel();
    super.dispose();
  }
}
