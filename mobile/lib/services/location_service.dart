import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/geo_point.dart';

/// Why the device's position could not be read.
enum LocationProblem {
  /// Location is switched off in the device settings.
  serviceOff,

  /// The user said no this time; the app may ask again.
  denied,

  /// The user said no permanently; only the settings page can change it.
  deniedForever,

  /// Permission is fine but no position arrived (indoors, timeout).
  unavailable,
}

/// One position reading with what the driver side needs to post it.
class LocationFix {
  const LocationFix({
    required this.point,
    this.speed,
    this.heading,
    this.accuracy,
  });

  final GeoPoint point;

  /// Metres per second.
  final double? speed;
  final double? heading;

  /// Metres.
  final double? accuracy;
}

/// Either a position or the reason there is none.
class LocationResult {
  const LocationResult.found(LocationFix this.fix) : problem = null;

  const LocationResult.failed(LocationProblem this.problem) : fix = null;

  final LocationFix? fix;
  final LocationProblem? problem;

  bool get ok => fix != null;
}

/// The device's GPS. Views never call the plugin directly, so the
/// permission-denied and location-off cases are handled in one place.
abstract class LocationService {
  /// Asks for permission if needed, then reads the position once.
  Future<LocationResult> currentPosition();

  /// Continuous positions for the driver's trip screen. Call
  /// [currentPosition] first so permission has been granted.
  Stream<LocationFix> positionStream({int distanceFilterMeters = 10});

  /// Opens this app's page in the system settings (to grant permission).
  Future<bool> openAppSettings();

  /// Opens the system location settings (to switch location on).
  Future<bool> openLocationSettings();
}

class GeolocatorLocationService implements LocationService {
  @override
  Future<LocationResult> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationResult.failed(LocationProblem.serviceOff);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationResult.failed(LocationProblem.deniedForever);
      }
      if (permission == LocationPermission.denied) {
        return const LocationResult.failed(LocationProblem.denied);
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return LocationResult.found(_fix(position));
    } on LocationServiceDisabledException {
      return const LocationResult.failed(LocationProblem.serviceOff);
    } on PermissionDeniedException {
      return const LocationResult.failed(LocationProblem.denied);
    } catch (_) {
      return const LocationResult.failed(LocationProblem.unavailable);
    }
  }

  @override
  Stream<LocationFix> positionStream({int distanceFilterMeters = 10}) =>
      Geolocator.getPositionStream(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMeters,
        ),
      ).map(_fix);

  @override
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  LocationFix _fix(Position position) => LocationFix(
    point: GeoPoint(position.latitude, position.longitude),
    speed: position.speed,
    heading: position.heading,
    accuracy: position.accuracy,
  );
}
