import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/api_client.dart';
import '../services/connectivity_service.dart';

/// Whether the app can currently reach the backend. Drives the offline
/// banner shown above every screen.
class ConnectivityController extends ChangeNotifier {
  // `required this._service` is passed by callers as `service:`.
  ConnectivityController({required this._service, required ApiClient client}) {
    client.onReachabilityChanged = _onServerReachability;
  }

  final ConnectivityService _service;
  StreamSubscription<bool>? _subscription;

  /// The device has Wi-Fi or mobile data.
  bool deviceOnline = true;

  /// The last request got an answer from the server.
  bool serverReachable = true;

  bool get offline => !deviceOnline || !serverReachable;

  Future<void> start() async {
    _subscription ??= _service.onlineChanges.listen(_onDeviceOnline);
    _onDeviceOnline(await _service.isOnline());
  }

  void _onDeviceOnline(bool online) {
    if (online == deviceOnline) return;
    deviceOnline = online;
    // Back on a network: assume the server answers until a request says
    // otherwise, so the banner does not linger.
    if (online) serverReachable = true;
    notifyListeners();
  }

  void _onServerReachability(bool reachable) {
    if (reachable == serverReachable) return;
    serverReachable = reachable;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
