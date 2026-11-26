import 'dart:math' as math;

import 'fake_api.dart';
import 'fixtures.dart';

/// The trips of the fake driver server.
///
/// The real server answers every action on a trip (start, board, drop
/// off ...) with the whole updated trip. To test a trip from Start to End,
/// the fake therefore has to remember the trip and change it the way the
/// server does.
///
/// It starts from the demo driver's two captured trips (trip 1 in the
/// morning, trip 2 in the afternoon), with the stops in the server's
/// driving order and the roads between them. The changes it makes, and
/// the words of its refusals, are the ones the live contract test
/// recorded from the real server: see `test/fixtures/live_trip_*.json`,
/// `live_directions_*.json` and `live_error_*.json`. Where no recording
/// exists the comment says so.
///
/// ```dart
/// final trips = FakeTrips();
/// final api = demoDriverServer(trips: trips);
/// trips.start(1);            // the morning trip is already running
/// trips.mark(1, 3, 'BOARDED');
/// ```
class FakeTrips {
  FakeTrips({
    List<String> fixtures = const [
      'driver_trip_morning',
      'driver_trip_afternoon',
    ],
  }) {
    for (final name in fixtures) {
      final detail = fixtureMap(name);
      final id = _summary(detail)['id'] as int;
      _trips[id] = detail;
      // The planned stops are kept: a stop leaves the answer while its
      // students are absent and returns when that is undone.
      _plannedStops[id] = [
        for (final stop in detail['stops'] as List)
          (stop as Map).cast<String, dynamic>(),
      ];
    }
  }

  /// How close to a stop counts as "arrived" (`arrivalRadiusMeters`).
  static const double arrivalRadiusMeters = 80;

  /// The time written into the answers.
  static const String now = '2026-11-25T00:50:00Z';

  final Map<int, Map<String, dynamic>> _trips = {};
  final Map<int, List<Map<String, dynamic>>> _plannedStops = {};

  /// Stops the vehicle was already told it reached; each is told once.
  final Set<String> _prompted = {};

  /// The open or last alert, as the server would send it.
  Map<String, dynamic>? sos;

  /// The trip as the server would answer it now.
  Map<String, dynamic> detail(int id) => _refresh(_trips[id]!);

  /// Puts trip [id] in progress without a request, for tests that begin
  /// in the middle of a trip.
  void start(int id) {
    _summary(_trips[id]!)
      ..['status'] = 'IN_PROGRESS'
      ..['startedAt'] = now;
  }

  /// Ends trip [id] without a request.
  void complete(int id) {
    _summary(_trips[id]!)
      ..['status'] = 'COMPLETED'
      ..['completedAt'] = now;
  }

  /// Sets a student's attendance without a request: `EXPECTED`, `ABSENT`,
  /// `BOARDED`, `NO_SHOW` or `DROPPED_OFF`.
  void mark(int id, int studentId, String status) =>
      _setStatus(_entry(_trips[id]!, studentId)!, status);

  /// Opens an alert for trip [id] without a request, as if the driver had
  /// sent it before the app was closed.
  void raiseSos(int id, String type) {
    final trip = _trips[id]!;
    final summary = _summary(trip);
    sos = {
      ...fixtureMap('live_sos_raised'),
      'id': 7,
      'sosType': type,
      'createdAt': now,
      'tripId': summary['id'],
      'tripType': summary['tripType'],
      'driverId': summary['driverId'],
      'driverName': summary['driverName'],
      'driverPhone': summary['driverPhone'],
      'vehicleRegistrationNo': summary['vehicleRegistrationNo'],
      'studentsOnBoard': _count(trip, 'BOARDED'),
    }..remove('message');
  }

  /// What an administrator does with the alert: acknowledge it.
  ///
  /// HAND-WRITTEN: the live test may not act as an administrator on an
  /// alert, so these two fields follow `SosDto` in docs/API.md.
  void acknowledgeSos({String by = 'Admin Nimal'}) {
    sos = {
      ...?sos,
      'status': 'ACKNOWLEDGED',
      'acknowledgedByName': by,
      'acknowledgedAt': now,
    };
  }

  /// What an administrator does with the alert: close it (hand-written
  /// like [acknowledgeSos]).
  void resolveSos({String resolution = 'A standby van collected the students.'}) {
    sos = {
      ...?sos,
      'status': 'RESOLVED',
      'resolvedAt': now,
      'resolution': resolution,
    };
  }

  /// Registers the trip endpoints on [api].
  void install(FakeApi api) {
    api
      ..handle('GET', '/api/driver/trips/*', (call) {
        final trip = _trips[_tripId(call)];
        return trip == null ? _notFound() : FakeReply.ok(_refresh(trip));
      })
      // Registered after the line above: the newest registration wins,
      // and `*` would otherwise also match "today".
      ..handle(
        'GET',
        '/api/driver/trips/today',
        (_) => FakeReply.ok([
          for (final trip in _trips.values) _summary(_refresh(trip)),
        ]),
      )
      ..handle('GET', '/api/driver/trips/*/directions', _directions)
      ..handle('POST', '/api/driver/trips/*/start', _start)
      ..handle('POST', '/api/driver/trips/*/complete', _complete)
      ..handle('POST', '/api/driver/trips/*/location', _location)
      ..handle('POST', '/api/driver/trips/*/students/*/*', _studentAction)
      ..handle('POST', '/api/driver/trips/*/sos', _raiseSos)
      ..handle('GET', '/api/driver/sos/active', (_) {
        final open = sos != null && _isOpen(sos!);
        // No open alert: 204 with an empty body, like the server.
        return open ? FakeReply.ok(sos) : const FakeReply(204);
      })
      ..handle('POST', '/api/driver/sos/*/cancel', _cancelSos);
  }

  // ---- Requests -----------------------------------------------------

  FakeReply _start(RecordedCall call) {
    final trip = _trips[_tripId(call)];
    if (trip == null) return _notFound();
    final another = _trips.values.any(
      (other) => other != trip && _summary(other)['status'] == 'IN_PROGRESS',
    );
    if (another) {
      return FakeReply.error(
        409,
        'Finish your current trip before starting another one.',
      );
    }
    start(_tripId(call));
    return FakeReply.ok(_refresh(trip));
  }

  FakeReply _complete(RecordedCall call) {
    final trip = _trips[_tripId(call)];
    if (trip == null) return _notFound();
    final onBoard = _count(trip, 'BOARDED');
    if (onBoard > 0) {
      return FakeReply.error(
        409,
        '$onBoard ${onBoard == 1 ? 'student is' : 'students are'} still on '
        'board. Record every drop-off before ending the trip.',
      );
    }
    final waiting = _count(trip, 'EXPECTED');
    if (waiting > 0) {
      return FakeReply.error(
        409,
        '$waiting ${waiting == 1 ? 'student has' : 'students have'} not '
        'been picked up. Mark them as boarded or not present before ending '
        'the trip.',
      );
    }
    _summary(trip)
      ..['status'] = 'COMPLETED'
      ..['completedAt'] = now;
    return FakeReply.ok(_refresh(trip));
  }

  /// `GET /api/driver/trips/{id}/directions?lat=&lng=`
  ///
  /// The real server asks its routing service for the roads from the
  /// position it is given. The fake has no roads of its own, so it
  /// answers with the leg the trip planned to the next stop
  /// (`stops[].path`): the same shape and the server's own sentences, but
  /// only the two steps every answer has, setting off and arriving. The
  /// turns in between are in the recorded `live_directions_*.json`.
  FakeReply _directions(RecordedCall call) {
    final trip = _trips[_tripId(call)];
    if (trip == null) return _notFound();
    final summary = _summary(trip);
    if (summary['status'] != 'IN_PROGRESS') {
      return FakeReply.error(
        409,
        'Directions are available while the trip is in progress.',
      );
    }
    final roadBased = trip['roadBased'] ?? true;
    Map<String, dynamic>? target;
    for (final stop in _refresh(trip)['stops'] as List) {
      if (stop['done'] != true) {
        target = (stop as Map).cast<String, dynamic>();
        break;
      }
    }
    if (target == null) {
      return FakeReply.ok({
        'roadBased': roadBased,
        'summary': 'Every stop is done. You can end the trip.',
        'distanceMeters': 0.0,
        'minutes': 0,
        'steps': const <Object>[],
      });
    }

    // From the position in the request, else the last one that was
    // posted, else where the driver sets off.
    double origin(String parameter, String last, String start) =>
        double.tryParse(call.query[parameter] ?? '') ??
        ((summary[last] ?? trip[start]) as num).toDouble();
    final fromLatitude = origin('lat', 'lastLatitude', 'startLatitude');
    final fromLongitude = origin('lng', 'lastLongitude', 'startLongitude');
    final toLatitude = (target['latitude'] as num).toDouble();
    final toLongitude = (target['longitude'] as num).toDouble();
    final heading = _compass(
      fromLatitude,
      fromLongitude,
      toLatitude,
      toLongitude,
    );
    final metres = (target['distanceFromPreviousKm'] as num) * 1000.0;
    final morning = summary['tripType'] == 'MORNING';
    final purpose = switch (target['stopType']) {
      'PICKUP' => 'Pick up',
      'SCHOOL' when !morning => 'Collect students',
      _ => 'Drop off',
    };
    return FakeReply.ok({
      'roadBased': roadBased,
      // The stop without its planned leg, as the server sends it here.
      'target': {
        ...target,
        'distanceFromPreviousKm': 0.0,
        'minutesFromPrevious': 0,
      }..remove('path'),
      'summary': '$purpose at ${target['name']}',
      'distanceMeters': metres,
      'minutes': target['minutesFromPrevious'],
      'path': target['path'],
      'steps': [
        {
          'instruction': 'Head $heading',
          'distanceMeters': metres,
          'maneuver': 'depart',
          'latitude': fromLatitude,
          'longitude': fromLongitude,
        },
        {
          'instruction': 'Arrive at the stop',
          'distanceMeters': 0.0,
          'maneuver': 'arrive',
          'latitude': toLatitude,
          'longitude': toLongitude,
        },
      ],
    });
  }

  FakeReply _location(RecordedCall call) {
    final trip = _trips[_tripId(call)];
    if (trip == null) return _notFound();
    final summary = _summary(trip);
    if (summary['status'] != 'IN_PROGRESS') {
      return FakeReply.error(
        409,
        'Location is only shared while a trip is in progress.',
      );
    }
    final latitude = (call.json['latitude'] as num).toDouble();
    final longitude = (call.json['longitude'] as num).toDouble();
    summary
      ..['lastLatitude'] = latitude
      ..['lastLongitude'] = longitude
      ..['lastSpeed'] = call.json['speed'] ?? 0.0
      ..['lastLocationAt'] = now;

    final prompts = <Map<String, dynamic>>[];
    for (final stop in _refresh(trip)['stops'] as List) {
      final key = '${summary['id']}/${stop['key']}';
      final metres = _metresBetween(
        latitude,
        longitude,
        (stop['latitude'] as num).toDouble(),
        (stop['longitude'] as num).toDouble(),
      );
      if (stop['done'] == true || metres > arrivalRadiusMeters) continue;
      if (!_prompted.add(key)) continue;
      prompts.add({
        'stopName': stop['name'],
        'stopType': stop['stopType'],
        'studentIds': stop['studentIds'],
      });
    }
    return FakeReply.ok({'recordedAt': now, 'prompts': prompts});
  }

  /// `POST /api/driver/trips/{id}/students/{studentId}/{action}`
  FakeReply _studentAction(RecordedCall call) {
    final parts = call.path.split('/');
    final trip = _trips[_tripId(call)];
    final entry = trip == null ? null : _entry(trip, int.parse(parts[6]));
    if (trip == null || entry == null) return _notFound();
    final name = entry['studentName'];
    final status = entry['status'];

    switch (parts[7]) {
      case 'board':
        if (status == 'BOARDED') {
          return FakeReply.error(409, '$name is already marked as boarded.');
        }
        _setStatus(entry, 'BOARDED');
      case 'no-show':
        _setStatus(entry, 'NO_SHOW');
      case 'undo':
        _setStatus(entry, 'EXPECTED');
      case 'handover-issue':
        entry['handoverIssue'] = true;
      case 'drop-off':
        final body = call.body is Map ? call.json : const <String, dynamic>{};
        _setStatus(entry, 'DROPPED_OFF');
        // Only a home drop-off keeps the name of the receiving adult.
        final atHome = _summary(trip)['tripType'] == 'AFTERNOON';
        if (atHome && body['receivedBy'] != null) {
          entry['receivedBy'] = body['receivedBy'];
        }
      default:
        return _notFound();
    }
    return FakeReply.ok(_refresh(trip));
  }

  FakeReply _raiseSos(RecordedCall call) {
    final trip = _trips[_tripId(call)];
    if (trip == null) return _notFound();
    // Raising again while one is open returns the open one.
    if (sos == null || !_isOpen(sos!)) {
      raiseSos(_tripId(call), call.json['sosType'] as String);
      sos = {
        ...sos!,
        'message': call.json['message'],
        'latitude': call.json['latitude'],
        'longitude': call.json['longitude'],
      }..removeWhere((_, value) => value == null);
    }
    return FakeReply.ok(sos);
  }

  FakeReply _cancelSos(RecordedCall call) {
    final current = sos;
    if (current == null) return _notFound();
    if (!_isOpen(current)) {
      // HAND-WRITTEN: docs/API.md says 409; the words are not recorded.
      return FakeReply.error(409, 'This alert is already closed.');
    }
    sos = {
      ...current,
      'status': 'CANCELLED',
      'resolvedAt': now,
      'resolution': 'Cancelled by the driver',
    };
    return FakeReply.ok(sos);
  }

  // ---- The rules of a trip ------------------------------------------

  /// Works out everything the server derives from the attendance: the
  /// counters, which stops are left and which are done, and the alert.
  Map<String, dynamic> _refresh(Map<String, dynamic> trip) {
    final summary = _summary(trip);
    for (final status in const {
      'expected': 'EXPECTED',
      'absent': 'ABSENT',
      'boarded': 'BOARDED',
      'droppedOff': 'DROPPED_OFF',
      'noShow': 'NO_SHOW',
    }.entries) {
      summary[status.key] = _count(trip, status.value);
    }

    final morning = summary['tripType'] == 'MORNING';
    final stops = <Map<String, dynamic>>[];
    for (final planned in _plannedStops[summary['id']]!) {
      // Absent and not-found students are not in a stop's list, and a
      // stop without students is left out (live_trip_morning_no_show).
      // The real server then also plans the road to the stop after it
      // again; the fake has no roads to plan with and keeps the old leg.
      final travelling = [
        for (final id in planned['studentIds'] as List)
          if (!const {'ABSENT', 'NO_SHOW'}.contains(
            _entry(trip, id as int)?['status'],
          ))
            id,
      ];
      if (travelling.isEmpty) continue;
      final statuses = [
        for (final id in travelling) _entry(trip, id)?['status'],
      ];
      // Students get on at a home in the morning and at a school in the
      // afternoon; such a stop is done when nobody is waiting there any
      // more. Everywhere else it is done when everyone has got off.
      final boardingStop =
          planned['stopType'] == 'PICKUP' ||
          (planned['stopType'] == 'SCHOOL' && !morning);
      stops.add({
        ...planned,
        'order': stops.length + 1,
        'studentIds': travelling,
        'done': boardingStop
            ? !statuses.contains('EXPECTED')
            : statuses.every((status) => status == 'DROPPED_OFF'),
      });
    }
    trip['stops'] = stops;

    final alert = sos;
    if (alert != null && _isOpen(alert) && alert['tripId'] == summary['id']) {
      trip['activeSos'] = alert;
    } else {
      trip.remove('activeSos');
    }
    return trip;
  }

  void _setStatus(Map<String, dynamic> entry, String status) {
    entry['status'] = status;
    switch (status) {
      case 'BOARDED':
        entry['boardedAt'] = now;
      case 'DROPPED_OFF':
        entry['droppedAt'] = now;
        entry['handoverIssue'] = false;
      case 'EXPECTED' || 'NO_SHOW' || 'ABSENT':
        entry
          ..remove('boardedAt')
          ..remove('droppedAt');
    }
  }

  // ---- Small helpers ------------------------------------------------

  static Map<String, dynamic> _summary(Map<String, dynamic> trip) =>
      (trip['trip'] as Map).cast<String, dynamic>();

  static Map<String, dynamic>? _entry(Map<String, dynamic> trip, int studentId) {
    for (final entry in trip['roster'] as List) {
      if (entry['studentId'] == studentId) return entry as Map<String, dynamic>;
    }
    return null;
  }

  static int _count(Map<String, dynamic> trip, String status) =>
      (trip['roster'] as List).where((e) => e['status'] == status).length;

  static bool _isOpen(Map<String, dynamic> alert) =>
      alert['status'] == 'ACTIVE' || alert['status'] == 'ACKNOWLEDGED';

  /// The trip id in `/api/driver/trips/{id}/...`.
  static int _tripId(RecordedCall call) =>
      int.tryParse(call.path.split('/')[4]) ?? -1;

  static FakeReply _notFound() =>
      FakeReply.error(404, 'We could not find that trip.');

  /// Distance in metres, exact enough for points a few kilometres apart.
  static double _metresBetween(
    double latitude1,
    double longitude1,
    double latitude2,
    double longitude2,
  ) {
    const metresPerDegree = 111320.0;
    final north = (latitude2 - latitude1) * metresPerDegree;
    final east =
        (longitude2 - longitude1) *
        metresPerDegree *
        math.cos(latitude1 * math.pi / 180);
    return math.sqrt(north * north + east * east);
  }

  /// The direction from the first point to the second in the server's
  /// words: "north", "south-east" ...
  static String _compass(
    double latitude1,
    double longitude1,
    double latitude2,
    double longitude2,
  ) {
    final north = latitude2 - latitude1;
    final east =
        (longitude2 - longitude1) * math.cos(latitude1 * math.pi / 180);
    final degrees = (math.atan2(east, north) * 180 / math.pi + 360) % 360;
    const names = [
      'north',
      'north-east',
      'east',
      'south-east',
      'south',
      'south-west',
      'west',
      'north-west',
    ];
    return names[(degrees / 45).round() % 8];
  }
}
