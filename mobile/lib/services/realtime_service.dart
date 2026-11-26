import 'dart:async';
import 'dart:convert';

import 'package:stomp_dart_client/stomp_dart_client.dart';

import '../core/config/app_config.dart';
import '../models/app_notification.dart';
import '../models/json.dart';
import '../models/tracking.dart';

enum RealtimeStatus { disconnected, connecting, connected }

/// Returned by every subscribe call; cancel it when the screen closes.
class RealtimeSubscription {
  RealtimeSubscription(this._cancel);

  final void Function() _cancel;

  void cancel() => _cancel();
}

/// Live updates over STOMP. Screens treat this as an extra: they load over
/// REST first, apply live events on top, and reload when [reconnected]
/// fires, so everything still works while the socket is down.
abstract class RealtimeService {
  RealtimeStatus get status;

  Stream<RealtimeStatus> get statusChanges;

  /// Fires each time the connection comes back after having been lost.
  /// Events sent in between were missed, so listeners reload over REST.
  Stream<void> get reconnected;

  /// Opens the socket for the signed-in user and keeps it open.
  void connect(String token);

  void disconnect();

  /// `LOCATION` and `TRIP_STATUS` events of one trip.
  RealtimeSubscription subscribeTripEvents(
    int tripId,
    void Function(TripEvent event) onEvent,
  );

  /// Driver-only events of a trip (`ROSTER_CHANGED`, `ARRIVAL_PROMPT`,
  /// `SOS_RAISED`, `SOS_UPDATED`).
  RealtimeSubscription subscribeTripDriverEvents(
    int tripId,
    void Function(TripEvent event) onEvent,
  );

  /// Each new notification for the signed-in user.
  RealtimeSubscription subscribeNotifications(
    void Function(AppNotification notification) onNotification,
  );

  /// Any other destination, decoded from JSON.
  RealtimeSubscription subscribeJson(
    String destination,
    void Function(Object? message) onMessage,
  );

  /// Publishes a JSON message, for example a driver's location fix to
  /// `/app/trips/{tripId}/location`. Returns false when the socket is down
  /// (the caller then uses the REST endpoint instead).
  bool sendJson(String destination, Object body);
}

class _Listener {
  _Listener(this.destination, this.onMessage);

  final String destination;
  final void Function(Object? message) onMessage;
  StompUnsubscribe? unsubscribe;
}

/// [RealtimeService] on stomp_dart_client. Pure Dart.
class StompRealtimeService implements RealtimeService {
  StompRealtimeService({required this._baseUrl});

  /// Read on every connect; the caller passes it as `baseUrl:`.
  final String Function() _baseUrl;
  final _statusController = StreamController<RealtimeStatus>.broadcast();
  final _reconnectedController = StreamController<void>.broadcast();
  final List<_Listener> _listeners = [];

  StompClient? _client;
  RealtimeStatus _status = RealtimeStatus.disconnected;
  bool _hasConnectedBefore = false;

  @override
  RealtimeStatus get status => _status;

  @override
  Stream<RealtimeStatus> get statusChanges => _statusController.stream;

  @override
  Stream<void> get reconnected => _reconnectedController.stream;

  @override
  void connect(String token) {
    disconnect();
    _hasConnectedBefore = false;
    _setStatus(RealtimeStatus.connecting);
    final client = StompClient(
      config: StompConfig(
        url: AppConfig.webSocketUrl(_baseUrl()),
        // The backend authenticates the CONNECT frame, not the handshake.
        stompConnectHeaders: {'Authorization': 'Bearer $token'},
        reconnectDelay: const Duration(seconds: 5),
        heartbeatIncoming: const Duration(seconds: 10),
        heartbeatOutgoing: const Duration(seconds: 10),
        connectionTimeout: const Duration(seconds: 10),
        onConnect: (_) => _onConnected(),
        onWebSocketDone: _onClosed,
        onWebSocketError: (_) => _onClosed(),
        onStompError: (_) => _onClosed(),
      ),
    );
    _client = client;
    client.activate();
  }

  @override
  void disconnect() {
    _client?.deactivate();
    _client = null;
    for (final listener in _listeners) {
      listener.unsubscribe = null;
    }
    _setStatus(RealtimeStatus.disconnected);
  }

  @override
  RealtimeSubscription subscribeTripEvents(
    int tripId,
    void Function(TripEvent event) onEvent,
  ) => subscribeJson(
    '/topic/trips/$tripId',
    (message) => onEvent(TripEvent.fromJson(asMap(message))),
  );

  @override
  RealtimeSubscription subscribeTripDriverEvents(
    int tripId,
    void Function(TripEvent event) onEvent,
  ) => subscribeJson(
    '/topic/trips/$tripId/driver',
    (message) => onEvent(TripEvent.fromJson(asMap(message))),
  );

  @override
  RealtimeSubscription subscribeNotifications(
    void Function(AppNotification notification) onNotification,
  ) => subscribeJson(
    '/user/queue/notifications',
    (message) => onNotification(AppNotification.fromJson(asMap(message))),
  );

  @override
  RealtimeSubscription subscribeJson(
    String destination,
    void Function(Object? message) onMessage,
  ) {
    final listener = _Listener(destination, onMessage);
    _listeners.add(listener);
    if (_status == RealtimeStatus.connected) _attach(listener);
    return RealtimeSubscription(() {
      _listeners.remove(listener);
      _detach(listener);
    });
  }

  @override
  bool sendJson(String destination, Object body) {
    final client = _client;
    if (client == null || !client.connected) return false;
    try {
      client.send(
        destination: destination,
        body: jsonEncode(body),
        headers: {'content-type': 'application/json'},
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void _onConnected() {
    _setStatus(RealtimeStatus.connected);
    // The server forgets subscriptions when a connection drops, so every
    // listener is subscribed again on each (re)connect.
    for (final listener in _listeners) {
      _attach(listener);
    }
    if (_hasConnectedBefore) _reconnectedController.add(null);
    _hasConnectedBefore = true;
  }

  void _onClosed() {
    if (_client == null) return;
    for (final listener in _listeners) {
      listener.unsubscribe = null;
    }
    // stomp_dart_client retries by itself every `reconnectDelay`.
    _setStatus(RealtimeStatus.connecting);
  }

  void _attach(_Listener listener) {
    final client = _client;
    if (client == null || !client.connected) return;
    try {
      listener.unsubscribe = client.subscribe(
        destination: listener.destination,
        callback: (frame) {
          final body = frame.body;
          if (body == null || body.isEmpty) return;
          try {
            listener.onMessage(jsonDecode(body));
          } on FormatException {
            // A frame that is not JSON is ignored.
          }
        },
      );
    } catch (_) {
      // The socket closed between the check and the call; the listener is
      // attached on the next reconnect.
    }
  }

  void _detach(_Listener listener) {
    try {
      listener.unsubscribe?.call();
    } catch (_) {
      // Already disconnected.
    }
    listener.unsubscribe = null;
  }

  void _setStatus(RealtimeStatus value) {
    if (_status == value) return;
    _status = value;
    if (!_statusController.isClosed) _statusController.add(value);
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _reconnectedController.close();
  }
}
