import 'package:flutter/foundation.dart';

import '../models/geo_point.dart';
import '../services/location_service.dart';

// Views explain a LocationProblem to the user. They get the type from
// this file, so that no view has to import a service.
export '../services/location_service.dart' show LocationProblem;

/// Reads the device's position for a screen and keeps the reason when it
/// could not (permission denied, location switched off), so the view can
/// explain it and offer the right settings page.
class LocationController extends ChangeNotifier {
  LocationController(this._service);

  final LocationService _service;

  bool locating = false;

  /// Why the last attempt failed, or null.
  LocationProblem? problem;

  /// Returns the current position, or null when it is not available; in
  /// that case [problem] says why.
  Future<GeoPoint?> locate() async {
    if (locating) return null;
    locating = true;
    problem = null;
    notifyListeners();
    final result = await _service.currentPosition();
    locating = false;
    problem = result.problem;
    notifyListeners();
    return result.fix?.point;
  }

  void clearProblem() {
    if (problem == null) return;
    problem = null;
    notifyListeners();
  }

  /// Opens the settings page that can fix a problem: the system location
  /// page when location is off, otherwise this app's permission page.
  ///
  /// [forProblem] is the problem the screen is showing. It is passed by
  /// screens whose position is read by another controller (the driver's
  /// trip); without it, this controller's own [problem] decides.
  Future<void> openSettings([LocationProblem? forProblem]) async {
    if ((forProblem ?? problem) == LocationProblem.serviceOff) {
      await _service.openLocationSettings();
    } else {
      await _service.openAppSettings();
    }
  }
}
