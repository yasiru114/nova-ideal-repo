import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/active_trip_controller.dart';
import 'package:novasys_mobile/controllers/driver_today_controller.dart';
import 'package:novasys_mobile/controllers/trip_directions_controller.dart';
import 'package:novasys_mobile/controllers/trip_location_controller.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/directions.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/models/road_path.dart';
import 'package:novasys_mobile/services/driver_trips_api.dart';
import 'package:novasys_mobile/services/location_service.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';

/// The directions controller against a fake server that keeps the trip
/// the live contract test ran with its own accounts
/// (`live_trip_morning_started.json`) and answers with the directions the
/// real server gave for it (`live_directions_first_stop.json`, and
/// `live_directions_next_stop.json` once the first child is on board).
///
/// The trip: 2.44 km from the start point to "14 Test Road", 0.55 km on
/// to "9 Test Gardens", then 3.39 km to Royal College. The recorded way
/// to the first home: 136 m along 36th Lane, left onto Galle Road for
/// 1830 m, right onto De Kretser Place for 394 m, left onto Layard's Road
/// for 81 m, and the stop is on the left.
void main() {
  final tripId =
      asMap(fixtureMap('live_trip_morning_started')['trip'])['id'] as int;
  final path = '/api/driver/trips/$tripId/directions';
  final toFirst = Directions.fromJson(
    fixtureMap('live_directions_first_stop'),
  );
  final toSecond = Directions.fromJson(
    fixtureMap('live_directions_next_stop'),
  );
  final firstStudent = toFirst.target!.studentIds.single;
  final road = toFirst.road;
  final roadLength = RoadPath.lengthOf(road);

  // Metres from the start of the road to each turn, as the server names
  // them: the steps before a turn, added up.
  final toGalleRoad = toFirst.steps[0].distanceMeters!;
  final toDeKretserPlace = toGalleRoad + toFirst.steps[1].distanceMeters!;

  late FakeApi api;
  late FakeTrips trips;
  late FakeLocation location;
  late FakeClock clock;
  late TripLocationController sharing;
  late DriverTodayController today;
  late ActiveTripController trip;
  late TripDirectionsController directions;

  /// A controller whose timer never fires during a test; the tests call
  /// `tick()` themselves and move the clock by hand.
  TripDirectionsController create({
    Duration refreshEvery = const Duration(hours: 1),
  }) => TripDirectionsController(
    api: DriverTripsApi(api.client),
    trip: trip,
    sharing: sharing,
    clock: clock.call,
    refreshEvery: refreshEvery,
  );

  /// The fake server with [tripFixture] as its only trip, and the phone
  /// standing where the recorded road begins.
  void serve(String tripFixture) {
    api = FakeApi();
    trips = FakeTrips(fixtures: [tripFixture])..install(api);
    // Registered after the trips: the newest registration wins.
    api.fixture('GET', path, 'live_directions_first_stop');
    location = FakeLocation(
      result: LocationResult.found(LocationFix(point: road.first, accuracy: 8)),
    );
    clock = FakeClock(DateTime.utc(2026, 11, 25, 0, 50));
    final tripsApi = DriverTripsApi(api.client);
    sharing = TripLocationController(
      api: tripsApi,
      location: location,
      clock: clock.call,
      interval: const Duration(hours: 1),
    );
    today = DriverTodayController(api: tripsApi);
    trip = ActiveTripController(
      api: tripsApi,
      realtime: FakeRealtime(),
      sharing: sharing,
      today: today,
    );
    directions = create();
  }

  void close() {
    directions.dispose();
    trip.dispose();
    sharing.dispose();
    today.dispose();
  }

  setUp(() => serve('live_trip_morning_started'));

  tearDown(close);

  /// Lets everything that was started (requests, the first position)
  /// finish.
  Future<void> settle() => pumpEventQueue();

  /// The trip screen opens on the running trip: the trip is loaded, its
  /// position is shared and the directions are watched.
  Future<void> openScreen() async {
    await trip.open(tripId);
    await settle();
    directions.watch();
    await settle();
  }

  List<RecordedCall> asked() => api.callsTo('GET', path);

  /// The point [metres] along the recorded road to the first home.
  GeoPoint along(double metres) => RoadPath.after(road, metres).first;

  /// The GPS reports [point].
  Future<void> moveTo(GeoPoint point) async {
    location.emit(LocationFix(point: point, accuracy: 6));
    await settle();
  }

  group('when the trip screen opens', () {
    test('nothing is asked before the screen watches', () async {
      await trip.open(tripId);
      await settle();

      expect(asked(), isEmpty);
      expect(directions.answer, isNull);
    });

    test('it asks at once, from where the vehicle is, and the answer '
        'guides to the first stop', () async {
      await openScreen();

      expect(asked().single.query, {
        'lat': '${road.first.latitude}',
        'lng': '${road.first.longitude}',
      });
      expect(directions.error, isNull);
      expect(directions.target?.key, toFirst.target!.key);
      expect(directions.summary, 'Pick up at 14 Test Road, Colombo 05');
      expect(directions.roadBased, isTrue);
      // The next turn, and how far it is.
      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
      expect(directions.maneuver?.maneuver, 'turn');
      expect(directions.maneuver?.modifier, 'left');
      expect(directions.metersToManeuver, closeTo(toGalleRoad, 0.5));
      // The whole way, as the server named it.
      expect(directions.metersToStop, toFirst.distanceMeters);
      expect(directions.metersToStop, 2441);
      expect(directions.minutesToStop, 6);
      // Every instruction is still ahead, and so is the whole road.
      expect(directions.stepsAhead.map((step) => step.instruction), [
        'Head east on 36th Lane',
        'Turn left onto Galle Road',
        'Turn right onto De Kretser Place',
        "At the end of the road turn left onto Layard's Road",
        'Arrive: the stop is on your left',
      ]);
      expect(directions.roadAhead, road);
    });

    test('until the answer arrives the leg the trip planned stands in', () async {
      final gate = api.hold('GET', path);

      await openScreen();

      final stop = trip.trip!.stops.first;
      expect(asked(), hasLength(1));
      expect(directions.answer, isNull);
      expect(directions.target?.key, stop.key);
      // No turns yet: the screen says "Head to" the stop ...
      expect(directions.summary, isNull);
      expect(directions.maneuver, isNull);
      expect(directions.metersToManeuver, isNull);
      expect(directions.stepsAhead, isEmpty);
      // ... with the planned distance, time and road.
      expect(directions.metersToStop, closeTo(2440, 0.001));
      expect(directions.minutesToStop, 6);
      expect(directions.roadAhead, trip.trip!.legTo(stop));
      expect(directions.roadAhead.length, greaterThan(20));

      gate.complete();
      await settle();

      expect(directions.answer, isNotNull);
      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
    });

    test('watching twice asks once', () async {
      await openScreen();

      directions.watch();
      await settle();

      expect(asked(), hasLength(1));
    });

    test('a trip that has not started is not guided; starting it asks '
        'for the way to the first stop', () async {
      close();
      serve('live_trip_morning_scheduled');
      await openScreen();

      expect(asked(), isEmpty);
      expect(directions.target, isNull);
      expect(directions.metersToStop, isNull);
      expect(directions.minutesToStop, isNull);
      expect(directions.roadAhead, isEmpty);
      // The regular round has nothing to ask about either.
      await directions.tick();
      expect(asked(), isEmpty);

      await trip.start(tripId);
      await settle();

      // At once, before the phone has said where it is, and again with
      // its first position.
      expect(asked(), hasLength(2));
      expect(asked().first.query, isEmpty);
      expect(asked().last.query, {
        'lat': '${road.first.latitude}',
        'lng': '${road.first.longitude}',
      });
      expect(directions.target?.key, toFirst.target!.key);
      expect(directions.summary, 'Pick up at 14 Test Road, Colombo 05');
    });

    test('the server says the roads are only straight lines: so does '
        'the controller', () async {
      // HAND-WRITTEN flag: the routing service was reachable for every
      // capture.
      api.reply('GET', path, {
        ...fixtureMap('live_directions_first_stop'),
        'roadBased': false,
      });

      await openScreen();

      expect(directions.answer, isNotNull);
      expect(directions.roadBased, isFalse);
    });
  });

  group('between two answers the vehicle moves', () {
    setUp(openScreen);

    test('the distances to the turn and to the stop shrink with every '
        'position, without asking the server', () async {
      await moveTo(along(56));

      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
      expect(directions.metersToManeuver, closeTo(toGalleRoad - 56, 1));
      expect(directions.metersToStop, closeTo(2441 - 56, 2));
      expect(RoadPath.lengthOf(directions.roadAhead), closeTo(roadLength - 56, 1));

      await moveTo(along(110));

      expect(directions.metersToManeuver, closeTo(toGalleRoad - 110, 1));
      expect(directions.metersToStop, closeTo(2441 - 110, 2));
      expect(asked(), hasLength(1));
    });

    test('past a turn the next instruction takes over', () async {
      await moveTo(along(toGalleRoad + 100));

      expect(
        directions.maneuver?.instruction,
        'Turn right onto De Kretser Place',
      );
      expect(
        directions.metersToManeuver,
        closeTo(toDeKretserPlace - toGalleRoad - 100, 5),
      );
      // The list of steps begins with the road being driven.
      expect(directions.stepsAhead.first.road, 'Galle Road');
      expect(directions.stepsAhead, hasLength(4));
      expect(directions.minutesToStop, 6);
    });

    test('a few metres past a turn it is still the turn to take: the GPS '
        'is never that exact', () async {
      await moveTo(along(toGalleRoad + 4));

      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
      expect(directions.metersToManeuver, 0);
    });

    test('half-way there half of the time is left', () async {
      await moveTo(along(roadLength / 2));

      expect(directions.metersToStop, closeTo(2441 / 2, 2));
      expect(directions.minutesToStop, 3);
      expect(
        directions.maneuver?.instruction,
        'Turn right onto De Kretser Place',
      );
    });

    test('on the last metres only the arrival is left', () async {
      await moveTo(along(roadLength - 20));

      expect(directions.maneuver?.isArrival, isTrue);
      expect(
        directions.maneuver?.instruction,
        'Arrive: the stop is on your left',
      );
      expect(directions.metersToManeuver, closeTo(20, 2));
      expect(directions.metersToStop, closeTo(20, 2));
      expect(directions.minutesToStop, 1);
      expect(directions.stepsAhead, hasLength(2));

      await moveTo(road.last);

      expect(directions.metersToManeuver, closeTo(0, 0.01));
      expect(directions.metersToStop, closeTo(0, 0.01));
      expect(directions.minutesToStop, lessThanOrEqualTo(1));
      expect(RoadPath.lengthOf(directions.roadAhead), closeTo(0, 0.01));
    });

    test('a vehicle that has left the suggested road counts from its '
        'start again, and new directions are asked for from where it is: '
        'once, not again and again', () async {
      // About 1.1 km east of the road.
      final astray = GeoPoint(road.first.latitude, road.first.longitude + 0.01);
      await moveTo(astray);

      // Nothing of the suggested road counts as driven.
      expect(directions.metersToStop, 2441);
      expect(directions.metersToManeuver, closeTo(toGalleRoad, 0.5));
      expect(directions.roadAhead, road);
      // The last request was a moment ago: not yet.
      expect(asked(), hasLength(1));

      clock.advance(AppConfig.directionsMinimumGap);
      await moveTo(astray);

      expect(asked(), hasLength(2));
      expect(asked().last.query, {
        'lat': '${astray.latitude}',
        'lng': '${astray.longitude}',
      });

      // Parked there: the answer for this place is already known.
      clock.advance(AppConfig.directionsMinimumGap);
      await moveTo(astray);
      await moveTo(
        GeoPoint(astray.latitude + 0.0001, astray.longitude),
      );
      expect(asked(), hasLength(2));
    });
  });

  group('fresh directions', () {
    test('about every 15 seconds, from where the vehicle is then', () async {
      // Unless a test says otherwise the app's own interval is used.
      final real = TripDirectionsController(
        api: DriverTripsApi(api.client),
        trip: trip,
        sharing: sharing,
      );
      expect(real.refreshEvery, const Duration(seconds: 15));
      real.dispose();

      await openScreen();
      await moveTo(along(150));

      clock.advance(const Duration(seconds: 15));
      await directions.tick();

      expect(asked(), hasLength(2));
      final from = along(150);
      expect(asked().last.query, {
        'lat': '${from.latitude}',
        'lng': '${from.longitude}',
      });
      expect(directions.error, isNull);
    });

    test('the timer asks by itself, and no longer once the screen has '
        'closed', () async {
      directions.dispose();
      directions = create(refreshEvery: const Duration(milliseconds: 20));
      await openScreen();

      await Future<void>.delayed(const Duration(milliseconds: 200));
      final count = asked().length;
      expect(count, greaterThan(2));

      directions.unwatch();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(asked(), hasLength(count));
    });

    test('while the position is unknown the server is asked once, without '
        'a position, and again as soon as there is one', () async {
      location.result = const LocationResult.failed(
        LocationProblem.unavailable,
      );
      await openScreen();

      // The server then starts from the last position it was sent.
      expect(asked().single.query, isEmpty);
      expect(directions.answer, isNotNull);
      expect(directions.metersToStop, 2441);

      // The regular round has nothing new to ask about.
      await directions.tick();
      expect(asked(), hasLength(1));

      // The driver switches location on.
      location.result = LocationResult.found(
        LocationFix(point: along(40), accuracy: 9),
      );
      await sharing.retry();
      await settle();

      expect(asked(), hasLength(2));
      expect(asked().last.query, {
        'lat': '${along(40).latitude}',
        'lng': '${along(40).longitude}',
      });
      expect(directions.metersToManeuver, closeTo(toGalleRoad - 40, 1));
    });

    test('when the next stop changes: the planned leg at once, then the '
        'directions to the new stop', () async {
      await openScreen();
      api.fixture('GET', path, 'live_directions_next_stop');
      final gate = api.hold('GET', path);

      // The first child gets on: the first stop is done.
      await trip.board(firstStudent);
      await settle();

      final second = trip.trip!.stops[1];
      expect(asked(), hasLength(2));
      expect(directions.target?.key, second.key);
      // The answer for the stop before is gone ...
      expect(directions.answer, isNull);
      expect(directions.maneuver, isNull);
      // ... and the leg the trip planned to the new stop stands in.
      expect(directions.metersToStop, closeTo(550, 0.001));
      expect(directions.minutesToStop, 1);
      expect(directions.roadAhead, trip.trip!.legTo(second));

      gate.complete();
      await settle();

      expect(directions.summary, 'Pick up at 9 Test Gardens, Colombo 05');
      expect(directions.answer?.target?.key, second.key);
      expect(
        directions.maneuver?.instruction,
        toSecond.steps[1].instruction,
      );
      expect(directions.metersToStop, 549);
      expect(directions.stepsAhead, hasLength(toSecond.steps.length));
    });

    test('an answer that is for another stop is not shown', () async {
      await openScreen();

      // The server still answers with the way to the first stop.
      await trip.board(firstStudent);
      await settle();

      expect(asked(), hasLength(2));
      expect(directions.answer, isNull);
      expect(directions.error, isNull);
      expect(directions.summary, isNull);
      expect(directions.metersToStop, closeTo(550, 0.001));
    });

    test('a stop the driver chose out of order: the server cannot be '
        'asked about it, so the planned leg guides there', () async {
      await openScreen();
      final school = trip.trip!.stops.last;

      trip.focusStop(school);
      await settle();

      expect(directions.target?.key, school.key);
      expect(asked(), hasLength(1));
      expect(directions.answer, isNull);
      expect(directions.maneuver, isNull);
      expect(directions.metersToStop, closeTo(3390, 0.001));
      expect(directions.minutesToStop, 8);
      expect(directions.roadAhead, trip.trip!.legTo(school));
      // The regular round does not ask either.
      await directions.tick();
      expect(asked(), hasLength(1));

      // Back to the stop that is next in order.
      trip.focusStop(trip.trip!.stops.first);
      await settle();

      expect(asked(), hasLength(2));
      expect(directions.summary, 'Pick up at 14 Test Road, Colombo 05');
    });
  });

  group('when a request fails', () {
    test('the last answer stays, with the reason; the next round that '
        'gets through clears it', () async {
      await openScreen();
      final answer = directions.answer;
      await moveTo(along(56));
      api.offline('GET', path);

      await directions.tick();

      expect(asked(), hasLength(2));
      expect(directions.answer, same(answer));
      expect(directions.error?.isConnectivity, isTrue);
      // The screen keeps guiding with what it has.
      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
      expect(directions.metersToManeuver, closeTo(toGalleRoad - 56, 1));

      api.fixture('GET', path, 'live_directions_first_stop');
      await directions.tick();

      expect(directions.error, isNull);
      expect(directions.answer, isNot(same(answer)));
    });

    test('a refusal of the server is kept as the reason too', () async {
      await openScreen();
      // What the server answers once the trip is no longer in progress.
      api.reply(
        'GET',
        path,
        fixture('live_error_directions_not_running'),
        status: 409,
      );

      await directions.tick();

      expect(directions.error?.kind, ApiErrorKind.conflict);
      expect(
        directions.error?.message,
        'Directions are available while the trip is in progress.',
      );
      expect(directions.answer, isNotNull);
    });

    test('with no answer at all the planned leg guides, and the next '
        'round asks again', () async {
      api.offline('GET', path);

      await openScreen();

      expect(directions.answer, isNull);
      expect(directions.error?.isConnectivity, isTrue);
      expect(directions.maneuver, isNull);
      expect(directions.stepsAhead, isEmpty);
      expect(directions.metersToStop, closeTo(2440, 0.001));
      expect(directions.minutesToStop, 6);
      expect(directions.roadAhead.length, greaterThan(20));
      // The planned leg is measured along like an answer would be.
      await moveTo(along(500));
      expect(directions.metersToStop, closeTo(2440 - 500, 15));

      api.fixture('GET', path, 'live_directions_first_stop');
      await directions.tick();

      expect(directions.error, isNull);
      expect(directions.summary, 'Pick up at 14 Test Road, Colombo 05');
    });
  });

  group('"Demo: simulate driving"', () {
    /// One round of the demo drive: five seconds pass and the pretend
    /// van's new position is sent.
    Future<void> drive() async {
      clock.advance(const Duration(seconds: 5));
      await sharing.tick();
      await settle();
    }

    test('the pretend van follows the planned road and the distances '
        'count down with it, turn after turn, until it has arrived', () async {
      await openScreen();
      await sharing.startSimulation();
      await settle();
      expect(sharing.simulating, isTrue);

      // 10 m/s: 100 m after two rounds, 36 m before the first turn.
      await drive();
      await drive();
      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
      expect(directions.metersToManeuver, closeTo(toGalleRoad - 100, 10));
      expect(directions.metersToStop, closeTo(2441 - 100, 10));

      // 200 m: round the corner and on Galle Road.
      await drive();
      await drive();
      expect(
        directions.maneuver?.instruction,
        'Turn right onto De Kretser Place',
      );
      expect(
        directions.metersToManeuver,
        closeTo(toDeKretserPlace - 200, 10),
      );

      // On to the stop: never further away, and fresh directions every
      // 15 seconds on the way.
      var left = directions.metersToStop!;
      var rounds = 4;
      while (trip.arrivedStopKey == null && rounds < 80) {
        await drive();
        rounds++;
        if (rounds % 3 == 0) await directions.tick();
        expect(
          directions.metersToStop,
          lessThan(left + 1),
          reason: 'round $rounds',
        );
        left = directions.metersToStop!;
      }

      // 2.44 km at 10 m/s are about fifty rounds of five seconds.
      expect(rounds, inInclusiveRange(44, 52));
      expect(trip.arrivedStopKey, toFirst.target!.key);
      expect(directions.maneuver?.isArrival, isTrue);
      expect(directions.metersToStop, lessThan(100));
      expect(directions.minutesToStop, lessThanOrEqualTo(1));
      expect(asked().length, greaterThan(10));
      expect(directions.error, isNull);
    });
  });

  group('when the screen closes or the trip ends', () {
    test('closing the screen: nothing is kept, nothing more is asked and '
        'nobody is notified', () async {
      await openScreen();
      api.offline('GET', path);
      await directions.tick();
      expect(directions.error, isNotNull);
      var notified = 0;
      directions.addListener(() => notified++);

      directions.unwatch();

      expect(notified, 0);
      expect(directions.answer, isNull);
      expect(directions.error, isNull);
      expect(directions.maneuver, isNull);
      expect(directions.roadAhead, isEmpty);

      // Positions, the regular round and a new next stop: all ignored.
      final count = asked().length;
      await moveTo(along(200));
      clock.advance(const Duration(minutes: 1));
      await directions.tick();
      await trip.board(firstStudent);
      await settle();

      expect(asked(), hasLength(count));
      expect(notified, 0);
      expect(directions.answer, isNull);
    });

    test('an answer that arrives after the screen closed is dropped', () async {
      final gate = api.hold('GET', path);
      await openScreen();

      directions.unwatch();
      gate.complete();
      await settle();

      expect(directions.answer, isNull);
    });

    test('opening the screen again starts afresh', () async {
      await openScreen();
      directions.unwatch();

      directions.watch();
      await settle();

      expect(asked(), hasLength(2));
      expect(directions.maneuver?.instruction, 'Turn left onto Galle Road');
    });

    test('every stop is done: nowhere to guide to', () async {
      await openScreen();
      for (final entry in trip.trip!.roster) {
        trips.mark(tripId, entry.studentId, 'DROPPED_OFF');
      }

      await trip.refresh();
      await settle();

      expect(trip.trip!.nextStop, isNull);
      expect(directions.target, isNull);
      expect(directions.answer, isNull);
      expect(directions.maneuver, isNull);
      expect(directions.metersToStop, isNull);
      expect(directions.roadAhead, isEmpty);
      // The server is not asked about a trip with nothing left to do.
      await directions.tick();
      expect(asked(), hasLength(1));
    });

    test('the trip ends: the guiding ends with it', () async {
      await openScreen();
      trips.complete(tripId);

      await trip.refresh();
      await settle();

      expect(trip.trip!.trip.isRunning, isFalse);
      expect(directions.target, isNull);
      expect(directions.answer, isNull);
      await directions.tick();
      expect(asked(), hasLength(1));
    });

    test('after dispose nothing is left: no timer, no requests, and '
        'changes of the trip and of the position go unnoticed', () async {
      final own = create(refreshEvery: const Duration(milliseconds: 20));
      await trip.open(tripId);
      await settle();
      own.watch();
      await settle();
      var notified = 0;
      own.addListener(() => notified++);

      own.dispose();

      final count = asked().length;
      await moveTo(along(300));
      await trip.board(firstStudent);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(asked(), hasLength(count));
      expect(notified, 0);
      expect(own.answer, isNull);
      expect(own.isDisposed, isTrue);
    });
  });
}
