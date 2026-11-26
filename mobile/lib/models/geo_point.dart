import 'dart:math' as math;

/// A latitude and longitude. The app uses its own type so screens do not
/// depend on whichever map package draws them.
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  /// Returns a point only when both coordinates are present.
  static GeoPoint? maybe(double? latitude, double? longitude) =>
      latitude == null || longitude == null
      ? null
      : GeoPoint(latitude, longitude);

  /// Central Colombo: where maps open before a real position is known.
  static const GeoPoint colombo = GeoPoint(6.9147, 79.8757);

  final double latitude;
  final double longitude;

  static const double _earthRadiusMeters = 6371000;

  /// Metres to [other] in a straight line over the ground (haversine).
  double distanceTo(GeoPoint other) {
    final lat1 = _radians(latitude);
    final lat2 = _radians(other.latitude);
    final dLat = lat2 - lat1;
    final dLng = _radians(other.longitude - longitude);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadiusMeters * math.asin(math.min(1, math.sqrt(a)));
  }

  /// The compass direction towards [other]: 0 is north, 90 is east.
  double bearingTo(GeoPoint other) {
    final lat1 = _radians(latitude);
    final lat2 = _radians(other.latitude);
    final dLng = _radians(other.longitude - longitude);
    final y = math.sin(dLng) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  static double _radians(double degrees) => degrees * math.pi / 180;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}
