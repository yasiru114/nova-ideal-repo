import 'dart:math' as math;

import 'geo_point.dart';

/// Where a position falls on a road line (see [RoadPath.locate]).
class PathPosition {
  const PathPosition({
    required this.along,
    required this.away,
    required this.point,
  });

  /// Metres from the start of the line to [point], following the line.
  final double along;

  /// Metres between the position and the line.
  final double away;

  /// The point of the line nearest to the position.
  final GeoPoint point;
}

/// The roads between two stops, as the server sends them: a line of
/// points packed into a short text (an "encoded polyline" of precision 5,
/// the format of Google Maps and OSRM). Pure Dart.
///
/// The server works out the roads; the app only reads the line, draws it
/// and measures along it.
class RoadPath {
  const RoadPath._();

  /// Unpacks [encoded] into its points. An empty or broken text gives the
  /// points that could be read, never an error.
  ///
  /// Each coordinate is stored as the difference from the one before it,
  /// multiplied by 100000, in groups of five bits; see CLIENT_GUIDE.md 5a.
  static List<GeoPoint> decode(String? encoded) {
    final text = encoded ?? '';
    final points = <GeoPoint>[];
    var index = 0;
    var latitude = 0;
    var longitude = 0;

    // Reads one number; null when the text ends in the middle of it.
    int? next() {
      var result = 0;
      var shift = 0;
      while (index < text.length) {
        final chunk = text.codeUnitAt(index++) - 63;
        if (chunk < 0) return null;
        result |= (chunk & 0x1f) << shift;
        shift += 5;
        if (chunk < 0x20) {
          // An odd number stands for a negative one. Written with a minus
          // and not with `~`, which gives a different answer in a browser.
          return result.isOdd ? -(result >> 1) - 1 : result >> 1;
        }
      }
      return null;
    }

    while (index < text.length) {
      final dLat = next();
      final dLng = next();
      if (dLat == null || dLng == null) break;
      latitude += dLat;
      longitude += dLng;
      points.add(GeoPoint(latitude / 1e5, longitude / 1e5));
    }
    return points;
  }

  /// Metres along [points] from the first to the last.
  static double lengthOf(List<GeoPoint> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += points[i - 1].distanceTo(points[i]);
    }
    return total;
  }

  /// The point of [path] nearest to [position], and how far along the
  /// line it lies. Null for an empty path.
  static PathPosition? locate(List<GeoPoint> path, GeoPoint position) {
    if (path.isEmpty) return null;
    var best = PathPosition(
      along: 0,
      away: position.distanceTo(path.first),
      point: path.first,
    );
    var before = 0.0;
    for (var i = 1; i < path.length; i++) {
      final a = path[i - 1];
      final b = path[i];
      final length = a.distanceTo(b);
      final part = _partOf(a, b, position);
      final point = between(a, b, part);
      final away = position.distanceTo(point);
      if (away < best.away) {
        best = PathPosition(
          along: before + length * part,
          away: away,
          point: point,
        );
      }
      before += length;
    }
    return best;
  }

  /// The rest of [path] from [along] metres in: the point there, then
  /// every later point. Empty when the path ends before that.
  static List<GeoPoint> after(List<GeoPoint> path, double along) {
    if (path.isEmpty) return const [];
    if (along <= 0) return path;
    var before = 0.0;
    for (var i = 1; i < path.length; i++) {
      final length = path[i - 1].distanceTo(path[i]);
      if (before + length > along) {
        final part = length == 0 ? 0.0 : (along - before) / length;
        return [between(path[i - 1], path[i], part), ...path.skip(i)];
      }
      before += length;
    }
    return [path.last];
  }

  /// The point [part] of the way from [a] to [b] (0 is a, 1 is b). Over
  /// the few hundred metres between two road points a straight line in
  /// latitude and longitude is exact enough.
  static GeoPoint between(GeoPoint a, GeoPoint b, double part) => GeoPoint(
    a.latitude + (b.latitude - a.latitude) * part,
    a.longitude + (b.longitude - a.longitude) * part,
  );

  /// How far along the segment a-b the point nearest to [p] lies, from 0
  /// to 1. Longitudes are scaled by the cosine of the latitude so that
  /// both directions are measured in the same unit.
  static double _partOf(GeoPoint a, GeoPoint b, GeoPoint p) {
    final scale = math.cos(a.latitude * math.pi / 180);
    final bx = (b.longitude - a.longitude) * scale;
    final by = b.latitude - a.latitude;
    final px = (p.longitude - a.longitude) * scale;
    final py = p.latitude - a.latitude;
    final lengthSquared = bx * bx + by * by;
    if (lengthSquared == 0) return 0;
    return ((px * bx + py * by) / lengthSquared).clamp(0.0, 1.0);
  }
}
