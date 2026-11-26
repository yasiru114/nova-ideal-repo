import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/models/road_path.dart';

import '../support/fixtures.dart';

/// The road between two stops arrives as an encoded polyline (precision
/// 5, the format of Google Maps and OSRM; docs/CLIENT_GUIDE.md 5a). These
/// tests read such lines and measure along them.
void main() {
  /// Three points in a right angle, in Colombo: 0.01 degrees north
  /// (1112 m), then 0.01 degrees east (1104 m).
  const a = GeoPoint(6.90, 79.86);
  const b = GeoPoint(6.91, 79.86);
  const c = GeoPoint(6.91, 79.87);
  const corner = [a, b, c];
  final firstPart = a.distanceTo(b);
  final whole = firstPart + b.distanceTo(c);

  /// The road from Ruwan's start point to the first home, as the server
  /// sent it.
  List<GeoPoint> realLeg() {
    final stops = fixtureMap('driver_trip_morning')['stops'] as List;
    return RoadPath.decode(asMap(stops.first)['path'] as String?);
  }

  group('decoding', () {
    test('the reference example of the format', () {
      expect(RoadPath.decode('_p~iF~ps|U_ulLnnqC_mqNvxq`@'), const [
        GeoPoint(38.5, -120.2),
        GeoPoint(40.7, -120.95),
        GeoPoint(43.252, -126.453),
      ]);
    });

    test('nothing to read gives no points', () {
      expect(RoadPath.decode(null), isEmpty);
      expect(RoadPath.decode(''), isEmpty);
    });

    test('a point that repeats the one before it', () {
      // "?" stands for 0: no change in latitude, none in longitude.
      expect(RoadPath.decode('_p~iF~ps|U??'), const [
        GeoPoint(38.5, -120.2),
        GeoPoint(38.5, -120.2),
      ]);
    });

    test('a text cut off in the middle keeps the points before the cut', () {
      const full = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
      // The third latitude is there, its longitude is not.
      expect(RoadPath.decode(full.substring(0, full.length - 4)), const [
        GeoPoint(38.5, -120.2),
        GeoPoint(40.7, -120.95),
      ]);
      // Cut in the middle of a number.
      expect(RoadPath.decode('_p~iF~ps'), isEmpty);
    });

    test('a character that is not part of the format ends the reading', () {
      expect(RoadPath.decode('_p~iF~ps|U _ulLnnqC'), const [
        GeoPoint(38.5, -120.2),
      ]);
    });

    test('a real leg from the server: a line of road points through '
        'Colombo, none far from the one before', () {
      final road = realLeg();

      expect(road.length, greaterThan(100));
      for (final point in road) {
        expect(point.latitude, inInclusiveRange(6.85, 6.95));
        expect(point.longitude, inInclusiveRange(79.85, 79.95));
      }
      for (var i = 1; i < road.length; i++) {
        expect(road[i - 1].distanceTo(road[i]), lessThan(400));
      }
      // The server calls this leg 3.44 km.
      expect(RoadPath.lengthOf(road), closeTo(3440, 60));
    });
  });

  group('measuring', () {
    test('the length of a line is the sum of its parts', () {
      expect(RoadPath.lengthOf(const []), 0);
      expect(RoadPath.lengthOf(const [a]), 0);
      expect(RoadPath.lengthOf(const [a, b]), closeTo(1112, 1));
      expect(RoadPath.lengthOf(corner), closeTo(1112 + 1104, 2));
    });

    test('a point part of the way between two others', () {
      expect(RoadPath.between(a, b, 0), a);
      expect(RoadPath.between(a, b, 1), b);
      final half = RoadPath.between(a, b, 0.5);
      expect(half.latitude, closeTo(6.905, 1e-9));
      expect(half.longitude, 79.86);
    });
  });

  group('where a position falls on the line', () {
    test('beside the first part: the nearest point, how far along it is '
        'and how far away', () {
      // Half-way up the first part and 55 m to the east of it.
      final found = RoadPath.locate(corner, const GeoPoint(6.905, 79.8605))!;

      expect(found.point.latitude, closeTo(6.905, 1e-6));
      expect(found.point.longitude, closeTo(79.86, 1e-6));
      expect(found.along, closeTo(firstPart / 2, 1));
      expect(found.away, closeTo(55, 1));
    });

    test('on the second part the first part is counted in', () {
      final found = RoadPath.locate(corner, const GeoPoint(6.91, 79.865))!;

      expect(found.along, closeTo(firstPart + 552, 1));
      expect(found.away, closeTo(0, 0.5));
    });

    test('at the corner', () {
      final found = RoadPath.locate(corner, b)!;

      expect(found.point, b);
      expect(found.along, closeTo(firstPart, 0.5));
      expect(found.away, 0);
    });

    test('before the start and past the end it is the nearest end', () {
      final before = RoadPath.locate(corner, const GeoPoint(6.89, 79.86))!;
      expect(before.point, a);
      expect(before.along, 0);
      expect(before.away, closeTo(1112, 1));

      final past = RoadPath.locate(corner, const GeoPoint(6.91, 79.88))!;
      expect(past.point, c);
      expect(past.along, closeTo(whole, 0.5));
      expect(past.away, closeTo(1104, 1));
    });

    test('a line of one point, and no line at all', () {
      final only = RoadPath.locate(const [a], b)!;
      expect(only.point, a);
      expect(only.along, 0);
      expect(only.away, closeTo(1112, 1));

      expect(RoadPath.locate(const [], b), isNull);
    });
  });

  group('the rest of the line', () {
    test('from the start it is the whole line', () {
      expect(RoadPath.after(corner, 0), same(corner));
      expect(RoadPath.after(corner, -5), same(corner));
    });

    test('from part of the way in: the point there, then every later '
        'point', () {
      final rest = RoadPath.after(corner, 500);

      expect(rest, hasLength(3));
      expect(rest.first.longitude, 79.86);
      expect(a.distanceTo(rest.first), closeTo(500, 0.5));
      expect(rest.sublist(1), const [b, c]);
      expect(RoadPath.lengthOf(rest), closeTo(whole - 500, 0.5));

      // Past the corner only the end is left to reach.
      final late = RoadPath.after(corner, firstPart + 100);
      expect(late, hasLength(2));
      expect(b.distanceTo(late.first), closeTo(100, 0.5));
      expect(late.last, c);
    });

    test('at or past the end only the last point is left', () {
      expect(RoadPath.after(corner, whole + 1), const [c]);
      expect(RoadPath.after(const [a], 10), const [a]);
      expect(RoadPath.after(const [], 10), isEmpty);
    });

    test('on a real leg, a point found again lies where it was taken from', () {
      final road = realLeg();
      final length = RoadPath.lengthOf(road);

      for (final share in [0.1, 0.25, 0.5, 0.75, 0.9]) {
        final rest = RoadPath.after(road, length * share);
        final found = RoadPath.locate(road, rest.first)!;

        expect(found.away, lessThan(1), reason: 'at $share');
        expect(found.along, closeTo(length * share, 2), reason: 'at $share');
        expect(
          RoadPath.lengthOf(rest),
          closeTo(length * (1 - share), 2),
          reason: 'at $share',
        );
      }
    });
  });
}
