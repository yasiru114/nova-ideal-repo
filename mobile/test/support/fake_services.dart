import 'dart:async';

import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/tracking.dart';
import 'package:novasys_mobile/services/connectivity_service.dart';
import 'package:novasys_mobile/services/file_picker_service.dart';
import 'package:novasys_mobile/services/launcher_service.dart';
import 'package:novasys_mobile/services/location_service.dart';
import 'package:novasys_mobile/services/realtime_service.dart';

/// A realtime service without a socket. Tests push events into it with
/// [emitTrip], [emitNotification] and [emitReconnected].
class FakeRealtime implements RealtimeService {
  final _statusChanges = StreamController<RealtimeStatus>.broadcast();
  final _reconnected = StreamController<void>.broadcast();
  final Map<int, List<void Function(TripEvent)>> _tripListeners = {};
  final List<void Function(AppNotification)> _notificationListeners = [];

  /// The token the app connected with, or null while disconnected.
  String? connectedToken;

  /// Trip ids that currently have a listener.
  Set<int> get subscribedTrips => {
    for (final entry in _tripListeners.entries)
      if (entry.value.isNotEmpty) entry.key,
  };

  bool get hasNotificationListener => _notificationListeners.isNotEmpty;

  @override
  RealtimeStatus status = RealtimeStatus.disconnected;

  @override
  Stream<RealtimeStatus> get statusChanges => _statusChanges.stream;

  @override
  Stream<void> get reconnected => _reconnected.stream;

  @override
  void connect(String token) {
    connectedToken = token;
    status = RealtimeStatus.connected;
  }

  @override
  void disconnect() {
    connectedToken = null;
    status = RealtimeStatus.disconnected;
  }

  @override
  RealtimeSubscription subscribeTripEvents(
    int tripId,
    void Function(TripEvent event) onEvent,
  ) {
    final listeners = _tripListeners.putIfAbsent(tripId, () => []);
    listeners.add(onEvent);
    return RealtimeSubscription(() => listeners.remove(onEvent));
  }

  @override
  RealtimeSubscription subscribeTripDriverEvents(
    int tripId,
    void Function(TripEvent event) onEvent,
  ) => subscribeTripEvents(tripId, onEvent);

  @override
  RealtimeSubscription subscribeNotifications(
    void Function(AppNotification notification) onNotification,
  ) {
    _notificationListeners.add(onNotification);
    return RealtimeSubscription(
      () => _notificationListeners.remove(onNotification),
    );
  }

  @override
  RealtimeSubscription subscribeJson(
    String destination,
    void Function(Object? message) onMessage,
  ) => RealtimeSubscription(() {});

  @override
  bool sendJson(String destination, Object body) => false;

  void emitTrip(TripEvent event) {
    for (final listener in [...?_tripListeners[event.tripId]]) {
      listener(event);
    }
  }

  void emitNotification(AppNotification notification) {
    for (final listener in [..._notificationListeners]) {
      listener(notification);
    }
  }

  /// The socket came back after a drop.
  void emitReconnected() => _reconnected.add(null);
}

class FakeConnectivity implements ConnectivityService {
  FakeConnectivity({this.online = true});

  bool online;
  final _changes = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onlineChanges => _changes.stream;

  void setOnline(bool value) {
    online = value;
    _changes.add(value);
  }
}

class FakeLocation implements LocationService {
  FakeLocation({this.result});

  /// What [currentPosition] answers; a fixed point in Colombo by default.
  LocationResult? result;

  /// How often this app's permission page was opened.
  int appSettingsOpened = 0;

  /// How often the system's location page was opened.
  int locationSettingsOpened = 0;

  /// How often either settings page was opened.
  int get settingsOpened => appSettingsOpened + locationSettingsOpened;

  /// How many times the app asked for the position once.
  int asked = 0;

  final _positions = StreamController<LocationFix>.broadcast();

  /// True while the app listens for positions (location is being shared).
  bool get isListening => _positions.hasListener;

  /// The GPS reports a new position.
  void emit(LocationFix fix) => _positions.add(fix);

  /// The GPS stops working while it is being listened to.
  void emitError() => _positions.addError(StateError('GPS lost (fake)'));

  @override
  Future<LocationResult> currentPosition() async {
    asked++;
    return result ??
        const LocationResult.found(LocationFix(point: GeoPoint(6.9, 79.86)));
  }

  @override
  Stream<LocationFix> positionStream({int distanceFilterMeters = 10}) =>
      _positions.stream;

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened++;
    return true;
  }
}

class FakeLauncher implements LauncherService {
  final List<String> called = [];
  final List<String> opened = [];

  @override
  Future<bool> call(String phone) async {
    called.add(phone);
    return true;
  }

  @override
  Future<bool> openWebPage(String url) async {
    opened.add(url);
    return true;
  }
}

/// A file chooser without a device. A test puts the file the "user"
/// chooses into [next]; null means the chooser was closed.
class FakeFilePicker implements FilePickerService {
  FakeFilePicker({this.next});

  PickedFile? next;

  /// The extensions the app allowed, one entry per time it was opened.
  final List<List<String>> opened = [];

  /// How many files were read into memory.
  int filesRead = 0;

  /// The user chooses a file called [name] of [size] bytes.
  void choose(String name, {int size = 2048}) {
    next = PickedFile(
      name: name,
      size: size,
      read: () async {
        filesRead++;
        return List<int>.filled(size, 7);
      },
    );
  }

  @override
  Future<PickedFile?> pick({required List<String> extensions}) async {
    opened.add(extensions);
    return next;
  }
}

/// A clock a test can move.
class FakeClock {
  FakeClock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration by) => now = now.add(by);
}
