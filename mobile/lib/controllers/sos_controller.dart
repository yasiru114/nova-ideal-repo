import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../core/errors/api_exception.dart';
import '../models/enums.dart';
import '../models/geo_point.dart';
import '../models/sos.dart';
import '../models/tracking.dart';
import '../services/driver_sos_api.dart';
import '../services/realtime_service.dart';
import 'base_controller.dart';

/// The driver's emergency alert: sending it, following what the
/// administrators do with it, and cancelling it.
///
/// While an alert is open it is kept current in two ways: `SOS_UPDATED`
/// events on the trip's driver topic, and asking
/// `GET /api/driver/sos/active` every [refreshEvery] in case an event was
/// missed.
class SosController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  SosController({
    required this._api,
    required this._realtime,
    DateTime Function()? clock,
    this.refreshEvery = AppConfig.sosRefresh,
  }) : _clock = clock ?? DateTime.now {
    _reconnects = _realtime.reconnected.listen((_) => check());
  }

  final DriverSosApi _api;
  final RealtimeService _realtime;
  final DateTime Function() _clock;
  final Duration refreshEvery;

  /// The open alert, or the last one after it was closed (so the status
  /// screen can still say how it ended). Null when there has been none.
  Sos? alert;

  /// True when the alert disappeared from the server without this phone
  /// seeing how: an administrator closed it while the app was not
  /// listening. The status screen then only says that it is closed.
  bool closedElsewhere = false;

  /// Why the last check with the server failed, or null.
  ApiException? checkError;

  RealtimeSubscription? _subscription;
  int? _subscribedTripId;
  StreamSubscription<void>? _reconnects;
  Timer? _timer;
  DateTime? _checkedAt;
  bool _checking = false;

  bool get hasOpenAlert => (alert?.isOpen ?? false) && !closedElsewhere;

  /// How long ago the alert was sent, for the counter on the status
  /// screen. Never negative, even when the phone's clock is behind.
  Duration get elapsed {
    final sentAt = alert?.createdAt;
    if (sentAt == null) return Duration.zero;
    final passed = _clock().difference(sentAt);
    return passed.isNegative ? Duration.zero : passed;
  }

  /// Asks the server for the open alert. Called when the driver side
  /// starts, so reopening the app during an alert returns to it.
  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    // Counted from the attempt, so a failing server is asked again after
    // [refreshEvery] and not every second.
    _checkedAt = _clock();
    try {
      final current = await _api.active();
      checkError = null;
      if (current != null) {
        _apply(current);
      } else if (hasOpenAlert) {
        // It was open a moment ago and is gone: closed by someone else.
        closedElsewhere = true;
        _stopWatching();
      }
      loaded = true;
    } on ApiException catch (e) {
      checkError = e;
    } finally {
      _checking = false;
      notify();
    }
  }

  /// Sends the alert for trip [tripId], with the position when known.
  Future<ActionResult<Sos>> raise({
    required int tripId,
    required SosType type,
    GeoPoint? point,
  }) => runAction(() async {
    final sent = await _api.raise(tripId, SosInput(sosType: type, point: point));
    _apply(sent);
    return sent;
  });

  /// "Cancel, it was a mistake."
  Future<ActionResult<Sos>> cancel() => runAction(() async {
    final current = alert;
    if (current == null) {
      throw const ApiException.unexpected('There is no alert to cancel.');
    }
    try {
      final cancelled = await _api.cancel(current.id);
      _apply(cancelled);
      return cancelled;
    } on ApiException catch (e) {
      // 409: already cancelled or resolved. Show what is true now.
      if (e.kind == ApiErrorKind.conflict) await check();
      rethrow;
    }
  });

  /// Forgets a closed alert, when the driver leaves its status screen.
  void dismiss() {
    if (hasOpenAlert) return;
    alert = null;
    closedElsewhere = false;
    notify();
  }

  /// Runs every second while an alert is open: keeps the counter moving
  /// and asks the server again every [refreshEvery].
  @visibleForTesting
  void tick() {
    if (!hasOpenAlert) return;
    final last = _checkedAt;
    if (last == null || _clock().difference(last) >= refreshEvery) {
      check();
    } else {
      notify();
    }
  }

  void _apply(Sos updated) {
    alert = updated;
    closedElsewhere = false;
    if (updated.isOpen) {
      _watch(updated.tripId);
    } else {
      _stopWatching();
    }
  }

  void _watch(int? tripId) {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
    _checkedAt ??= _clock();
    if (tripId == null || tripId == _subscribedTripId) return;
    _subscription?.cancel();
    _subscribedTripId = tripId;
    _subscription = _realtime.subscribeTripDriverEvents(tripId, _onEvent);
  }

  void _stopWatching() {
    _timer?.cancel();
    _timer = null;
    _checkedAt = null;
    _subscription?.cancel();
    _subscription = null;
    _subscribedTripId = null;
  }

  void _onEvent(TripEvent event) {
    final updated = Sos.fromEvent(event);
    final current = alert;
    if (updated == null || (current != null && updated.id != current.id)) {
      return;
    }
    _apply(updated);
    notify();
  }

  @override
  void dispose() {
    _stopWatching();
    _reconnects?.cancel();
    super.dispose();
  }
}
