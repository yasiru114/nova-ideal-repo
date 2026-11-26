import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/route_simulator.dart';
import 'package:novasys_mobile/controllers/trip_location_controller.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/road_path.dart';
import 'package:novasys_mobile/models/trip_detail.dart';
import 'package:novasys_mobile/services/driver_trips_api.dart';
import 'package:novasys_mobile/services/location_service.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';

void main() {
  // A stop of the demo morning trip, and a point about 445 m south of it
  // (0.004 degrees of latitude).
  const lakeDrive = GeoPoint(6.908, 79.8975);
  const southOfIt = GeoPoint(6.904, 79.8975);

  // A road with a corner: 442 m east from [southOfIt], then 445 m north
  // to a gate on the far side.
  const corner = GeoPoint(6.904, 79.9015);
  const gate = GeoPoint(6.908, 79.9015);
  const cornerRoad = [southOfIt, corner, gate];

  /// Straight to Lake Drive: a leg the server sent no road for.
  const straight = SimulatedLeg(stop: lakeDrive);

  group('RouteSimulator (the demo vehicle)', () {
    group('with no road to follow', () {
      test('it drives straight towards the stop at 10 m/s', () {
        final van = RouteSimulator(position: southOfIt);
        final before = van.position.distanceTo(lakeDrive);

        final fix = van.advance(straight, const Duration(seconds: 5));

        // 5 seconds at 10 m/s is 50 metres closer.
        expect(before - fix.point.distanceTo(lakeDrive), closeTo(50, 0.5));
        expect(fix.speed, AppConfig.simulatedSpeedMetersPerSecond);
        expect(fix.speed, 10);
        // The stop is due north.
        expect(fix.heading, closeTo(0, 0.1));
        // It looks like an exact GPS reading.
        expect(fix.accuracy, RouteSimulator.accuracy);
        expect(fix.point.longitude, 79.8975);
      });

      test('the heading follows the direction: east is 90 degrees', () {
        final van = RouteSimulator(position: const GeoPoint(6.908, 79.8930));

        final fix = van.advance(straight, const Duration(seconds: 5));

        expect(fix.heading, closeTo(90, 0.5));
      });

      test('it arrives exactly at the stop and stands still there', () {
        final van = RouteSimulator(position: southOfIt);

        // 445 m need 45 s; a minute is more than enough.
        final arrived = van.advance(straight, const Duration(minutes: 1));
        expect(arrived.point, lakeDrive);
        expect(arrived.speed, 0);

        final later = van.advance(straight, const Duration(seconds: 5));
        expect(later.point, lakeDrive);
        expect(later.speed, 0);
        // The direction it came from is kept while it waits.
        expect(later.heading, closeTo(0, 0.1));
      });

      test('step by step it needs as long as the distance says', () {
        final van = RouteSimulator(position: southOfIt);
        var seconds = 0;
        while (van.position != lakeDrive) {
          van.advance(straight, const Duration(seconds: 5));
          seconds += 5;
        }
        // 444.8 m at 10 m/s: there within 45 s, in steps of 5 s.
        expect(seconds, 45);
      });

      test('a slower vehicle covers less ground', () {
        final van = RouteSimulator(position: southOfIt, speed: 4);
        final before = van.position.distanceTo(lakeDrive);

        final fix = van.advance(straight, const Duration(seconds: 10));

        expect(before - fix.point.distanceTo(lakeDrive), closeTo(40, 0.5));
        expect(fix.speed, 4);
      });
    });

    group('along the road of its leg', () {
      const leg = SimulatedLeg(stop: gate, road: cornerRoad);

      test('it follows the road round the corner instead of cutting '
          'across', () {
        final van = RouteSimulator(position: southOfIt);

        // 200 m: still on the first stretch, heading east.
        final first = van.advance(leg, const Duration(seconds: 20));
        expect(first.point.latitude, closeTo(6.904, 1e-9));
        expect(southOfIt.distanceTo(first.point), closeTo(200, 0.5));
        expect(first.heading, closeTo(90, 0.5));
        expect(first.speed, 10);

        // 600 m: round the corner (after 442 m) and 158 m up the second
        // stretch, heading north.
        final second = van.advance(leg, const Duration(seconds: 40));
        expect(second.point.longitude, closeTo(79.9015, 1e-9));
        expect(
          corner.distanceTo(second.point),
          closeTo(600 - southOfIt.distanceTo(corner), 0.5),
        );
        expect(second.heading, closeTo(0, 0.5));
        // 600 m of road are behind it.
        final spot = RoadPath.locate(cornerRoad, second.point)!;
        expect(spot.along, closeTo(600, 1));
      });

      test('it needs as long as the road is long, not the straight line', () {
        final van = RouteSimulator(position: southOfIt);
        final road = RoadPath.lengthOf(cornerRoad);
        expect(road, closeTo(886, 2));
        expect(southOfIt.distanceTo(gate), closeTo(627, 2));

        var seconds = 0;
        while (van.position != gate) {
          van.advance(leg, const Duration(seconds: 5));
          seconds += 5;
        }
        // 886 m at 10 m/s, in steps of 5 s.
        expect(seconds, 90);
        expect(van.advance(leg, const Duration(seconds: 5)).speed, 0);
      });

      test('beside the road it first joins it at the nearest point', () {
        // 22 m south of the first stretch, 165 m along it.
        final van = RouteSimulator(position: const GeoPoint(6.9038, 79.899));

        final fix = van.advance(leg, const Duration(seconds: 5));

        // 22 m up to the road, then the other 28 m along it.
        final spot = RoadPath.locate(cornerRoad, fix.point)!;
        expect(spot.away, lessThan(0.5));
        expect(spot.along, closeTo(165.6 + 27.8, 1.5));
        expect(fix.heading, closeTo(90, 0.5));
      });

      test('a stop that lies beside the road: from the end of the road it '
          'drives to the stop itself', () {
        // The house is 33 m past the last point of the road.
        const house = GeoPoint(6.9083, 79.9015);
        final van = RouteSimulator(position: southOfIt);

        final fix = van.advance(
          const SimulatedLeg(stop: house, road: cornerRoad),
          const Duration(minutes: 5),
        );

        expect(fix.point, house);
        expect(fix.speed, 0);
      });

      test('a new stop: it takes the road of the new leg from where it '
          'stands', () {
        final van = RouteSimulator(position: southOfIt)
          ..advance(leg, const Duration(minutes: 5));
        expect(van.position, gate);

        // Back the way it came, to the corner.
        final fix = van.advance(
          const SimulatedLeg(stop: corner, road: [gate, corner]),
          const Duration(seconds: 5),
        );

        expect(gate.distanceTo(fix.point), closeTo(50, 0.5));
        expect(fix.heading, closeTo(180, 0.5));
        expect(fix.speed, 10);
      });

      test('a real road from the server (the first leg of the demo morning '
          'trip): it stays on it all the way and arrives on time', () {
        final trip = TripDetail.fromJson(fixtureMap('driver_trip_morning'));
        final stop = trip.stops.first;
        final road = stop.road;
        final length = RoadPath.lengthOf(road);
        // 3.44 km in more than a hundred points.
        expect(road.length, greaterThan(100));
        expect(length / 1000, closeTo(stop.distanceFromPreviousKm!, 0.1));

        final van = RouteSimulator(position: road.first);
        final realLeg = SimulatedLeg(stop: stop.point!, road: road);
        var rounds = 0;
        while (van.position != stop.point && rounds < 500) {
          final before = van.position;
          final fix = van.advance(realLeg, const Duration(seconds: 5));
          rounds++;
          // Never faster than its speed, corners included.
          expect(before.distanceTo(fix.point), lessThan(50.5));
          // On the road until its end, then the last metres to the gate.
          if (rounds * 50 < length) {
            expect(
              RoadPath.locate(road, fix.point)!.away,
              lessThan(1),
              reason: 'round $rounds',
            );
          }
        }

        final whole = length + road.last.distanceTo(stop.point!);
        expect(rounds, (whole / 50).ceil());
        expect(van.position, stop.point);
      });
    });

    test('with no stop left it stays where it is', () {
      final van = RouteSimulator(position: southOfIt);

      final fix = van.advance(null, const Duration(minutes: 5));

      expect(fix.point, southOfIt);
      expect(fix.speed, 0);
    });

    test('no time passed: no movement', () {
      final van = RouteSimulator(position: southOfIt);

      final fix = van.advance(straight, Duration.zero);

      expect(fix.point, southOfIt);
      expect(fix.speed, 0);
    });

    test('with no known position it starts a few hundred metres before '
        'the first stop', () {
      final start = RouteSimulator.before(lakeDrive);
      expect(start.distanceTo(lakeDrive), closeTo(445, 5));
    });
  });

  group('TripLocationController (sharing the position)', () {
    const path = '/api/driver/trips/1/location';

    late FakeApi api;
    late FakeTrips trips;
    late FakeLocation location;
    late FakeClock clock;
    late TripLocationController controller;
    late List<List<ArrivalPrompt>> prompts;
    late int tripOverCalls;

    /// A controller whose timer never fires during a test; the tests
    /// call `tick()` themselves and move the clock by hand.
    TripLocationController create({
      Duration interval = const Duration(hours: 1),
    }) => TripLocationController(
      api: DriverTripsApi(api.client),
      location: location,
      clock: clock.call,
      interval: interval,
    );

    setUp(() {
      api = FakeApi();
      trips = FakeTrips()
        ..start(1)
        ..install(api);
      location = FakeLocation(
        result: const LocationResult.found(
          LocationFix(
            point: GeoPoint(6.9, 79.86),
            speed: 8.5,
            heading: 270,
            accuracy: 8,
          ),
        ),
      );
      clock = FakeClock(DateTime.utc(2026, 11, 25, 0, 50));
      prompts = [];
      tripOverCalls = 0;
      controller = create()
        ..onPrompts = prompts.add
        ..onTripNotRunning = () => tripOverCalls++;
    });

    tearDown(() => controller.dispose());

    List<RecordedCall> sent() => api.callsTo('POST', path);

    test('before a trip nothing is shared', () async {
      expect(controller.status, SharingStatus.off);
      expect(controller.isActive, isFalse);

      await controller.tick();

      expect(location.asked, 0);
      expect(api.calls, isEmpty);
    });

    test('starting asks for the position and sends it at once', () async {
      await controller.start(1);

      expect(controller.tripId, 1);
      expect(location.asked, 1);
      expect(location.isListening, isTrue);
      expect(sent().single.json, {
        'latitude': 6.9,
        'longitude': 79.86,
        'speed': 8.5,
        'heading': 270,
        'accuracy': 8,
      });
      expect(controller.status, SharingStatus.sharing);
      expect(controller.lastSentAt, clock.now);
      expect(controller.lastFix?.point, const GeoPoint(6.9, 79.86));
      expect(controller.problem, isNull);
      expect(controller.sendError, isNull);
    });

    test('starting again for the same trip does nothing', () async {
      await controller.start(1);
      await controller.start(1);

      expect(location.asked, 1);
      expect(sent(), hasLength(1));
    });

    test('each round sends the newest position from the GPS', () async {
      await controller.start(1);

      location
        ..emit(const LocationFix(point: GeoPoint(6.901, 79.861), accuracy: 9))
        ..emit(const LocationFix(point: GeoPoint(6.902, 79.862), accuracy: 7));
      await pumpEventQueue();
      clock.advance(const Duration(seconds: 5));
      await controller.tick();

      expect(sent(), hasLength(2));
      expect(sent().last.json, {
        'latitude': 6.902,
        'longitude': 79.862,
        'accuracy': 7,
      });
      expect(controller.lastSentAt, clock.now);
    });

    test('the timer sends a position every interval without being asked', () async {
      controller.dispose();
      controller = create(interval: const Duration(milliseconds: 20));

      await controller.start(1);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final count = sent().length;
      expect(count, greaterThan(2));

      // After stop() the timer is gone.
      controller.stop();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(sent(), hasLength(count));
    });

    test('the interval is about five seconds unless a test changes it', () {
      final real = TripLocationController(
        api: DriverTripsApi(api.client),
        location: location,
      );
      expect(real.interval, const Duration(seconds: 5));
      real.dispose();
    });

    group('GPS problems', () {
      test('a weak signal (worse than 60 m) is still sent, with a warning', () async {
        location.result = const LocationResult.found(
          LocationFix(point: GeoPoint(6.9, 79.86), accuracy: 120),
        );

        await controller.start(1);

        expect(controller.status, SharingStatus.weakSignal);
        expect(sent().single.json['accuracy'], 120);
      });

      test('exactly 60 m is still fine', () async {
        location.result = const LocationResult.found(
          LocationFix(point: GeoPoint(6.9, 79.86), accuracy: 60),
        );

        await controller.start(1);

        expect(controller.status, SharingStatus.sharing);
      });

      test('permission refused: blocked, nothing is sent, and rounds do '
          'not keep asking', () async {
        location.result = const LocationResult.failed(LocationProblem.denied);

        await controller.start(1);
        await controller.tick();
        await controller.tick();

        expect(controller.status, SharingStatus.blocked);
        expect(controller.problem, LocationProblem.denied);
        expect(controller.lastFix, isNull);
        expect(sent(), isEmpty);
        expect(location.asked, 1);
        expect(location.isListening, isFalse);
        // The trip itself is unaffected: sharing stays "on" for it.
        expect(controller.isActive, isTrue);
      });

      test('"Try again" after the driver allowed it: sharing starts', () async {
        location.result = const LocationResult.failed(
          LocationProblem.deniedForever,
        );
        await controller.start(1);
        expect(controller.problem, LocationProblem.deniedForever);

        location.result = const LocationResult.found(
          LocationFix(point: GeoPoint(6.9, 79.86), accuracy: 10),
        );
        await controller.retry();

        expect(controller.problem, isNull);
        expect(controller.status, SharingStatus.sharing);
        expect(location.isListening, isTrue);
        expect(sent(), hasLength(1));
      });

      test('location switched off on the phone', () async {
        location.result = const LocationResult.failed(
          LocationProblem.serviceOff,
        );

        await controller.start(1);

        expect(controller.status, SharingStatus.blocked);
        expect(controller.problem, LocationProblem.serviceOff);
        expect(sent(), isEmpty);
      });

      test('no position found (indoors)', () async {
        location.result = const LocationResult.failed(
          LocationProblem.unavailable,
        );

        await controller.start(1);

        expect(controller.status, SharingStatus.blocked);
        expect(controller.problem, LocationProblem.unavailable);
        expect(sent(), isEmpty);
      });

      test('the GPS goes quiet for more than 30 s: "no position yet", and '
          'an old position is not sent as if it were new', () async {
        await controller.start(1);
        expect(controller.status, SharingStatus.sharing);

        clock.advance(const Duration(seconds: 31));
        expect(controller.status, SharingStatus.waitingForFix);

        // The round asks the phone once more; it still has nothing.
        location.result = const LocationResult.failed(
          LocationProblem.unavailable,
        );
        await controller.tick();
        expect(location.asked, 2);
        expect(sent(), hasLength(1));
        expect(controller.status, SharingStatus.blocked);
      });

      test('after a quiet spell the next reading is sent again', () async {
        await controller.start(1);
        clock.advance(const Duration(seconds: 45));

        location.result = const LocationResult.found(
          LocationFix(point: GeoPoint(6.905, 79.865), accuracy: 12),
        );
        await controller.tick();

        expect(location.asked, 2);
        expect(sent(), hasLength(2));
        expect(sent().last.json['latitude'], 6.905);
        expect(controller.status, SharingStatus.sharing);
      });

      test('location is switched off in the middle of the trip', () async {
        await controller.start(1);
        location.result = const LocationResult.failed(
          LocationProblem.serviceOff,
        );

        location.emitError();
        await pumpEventQueue();

        expect(controller.status, SharingStatus.blocked);
        expect(controller.problem, LocationProblem.serviceOff);
        expect(location.isListening, isFalse);

        await controller.tick();
        expect(sent(), hasLength(1));
      });
    });

    group('the server', () {
      test('no connection: "not being sent"; the next round that gets '
          'through clears it', () async {
        await controller.start(1);
        api.offline('POST', path);

        clock.advance(const Duration(seconds: 5));
        await controller.tick();

        expect(controller.status, SharingStatus.notSending);
        expect(controller.sendError?.isConnectivity, isTrue);
        // Still the time of the last position that did arrive.
        expect(
          controller.lastSentAt,
          clock.now.subtract(const Duration(seconds: 5)),
        );
        expect(controller.isActive, isTrue);

        // The connection is back.
        trips.install(api);
        clock.advance(const Duration(seconds: 5));
        await controller.tick();

        expect(controller.sendError, isNull);
        expect(controller.status, SharingStatus.sharing);
        expect(controller.lastSentAt, clock.now);
      });

      test('a server error does not stop the sharing either', () async {
        await controller.start(1);
        api.fail('POST', path, 500, 'Internal Server Error');

        await controller.tick();

        expect(controller.status, SharingStatus.notSending);
        expect(controller.sendError?.kind, ApiErrorKind.server);
        expect(controller.isActive, isTrue);
        expect(tripOverCalls, 0);
      });

      test('the answer names the stop the vehicle reached', () async {
        location.result = const LocationResult.found(
          LocationFix(point: lakeDrive, accuracy: 6),
        );

        await controller.start(1);

        expect(prompts, hasLength(1));
        final prompt = prompts.single.single;
        expect(prompt.stopName, '42 Lake Drive, Rajagiriya');
        expect(prompt.stopType, StopType.pickup);
        expect(prompt.studentIds, [1, 2]);

        // Standing at the stop does not prompt again.
        await controller.tick();
        expect(prompts, hasLength(1));
      });

      test('the trip is no longer in progress (409): sharing stops and '
          'the trip screen is told', () async {
        await controller.start(1);
        // An administrator ended the trip from the web.
        trips.complete(1);

        await controller.tick();

        expect(tripOverCalls, 1);
        expect(controller.isActive, isFalse);
        expect(controller.status, SharingStatus.off);
        expect(location.isListening, isFalse);

        // Later rounds send nothing.
        final count = sent().length;
        await controller.tick();
        expect(sent(), hasLength(count));
      });

      test('the trip was given to another driver (403, 404): the same', () async {
        for (final status in [403, 404]) {
          final own = create()..onTripNotRunning = () => tripOverCalls++;
          await own.start(1);
          api.fail('POST', path, status, 'This trip is not yours.');

          await own.tick();

          expect(own.isActive, isFalse, reason: '$status');
          own.dispose();
          trips.install(api);
        }
        expect(tripOverCalls, 2);
      });
    });

    test('stop() forgets the position and the problems', () async {
      await controller.start(1);
      api.offline('POST', path);
      await controller.tick();

      controller.stop();

      expect(controller.tripId, isNull);
      expect(controller.lastFix, isNull);
      expect(controller.lastSentAt, isNull);
      expect(controller.sendError, isNull);
      expect(controller.status, SharingStatus.off);
      expect(location.isListening, isFalse);
    });

    test('switching to another trip shares that one', () async {
      await controller.start(1);
      trips.start(2);

      await controller.start(2);

      expect(controller.tripId, 2);
      expect(sent(), hasLength(1));
      expect(api.callsTo('POST', '/api/driver/trips/2/location'), hasLength(1));
    });

    group('"Demo: simulate driving"', () {
      const workingGps = LocationResult.found(
        LocationFix(point: GeoPoint(6.9, 79.86), accuracy: 8),
      );

      setUp(() {
        // A leg without a road: the van drives straight to the stop, so
        // the distances below are easy to follow.
        controller.simulationLeg = () => straight;
        // The phone has no position of its own (a laptop at the viva),
        // so the pretend van starts where the test puts it.
        location.result = const LocationResult.failed(
          LocationProblem.unavailable,
        );
      });

      test('the pretend van starts where it is told and its position is '
          'sent like a real one', () async {
        location.result = const LocationResult.failed(LocationProblem.denied);
        await controller.start(1);
        expect(controller.status, SharingStatus.blocked);

        await controller.startSimulation(from: southOfIt);

        expect(controller.simulating, isTrue);
        // The GPS problem no longer matters, and it is clearly a demo.
        expect(controller.problem, isNull);
        expect(controller.status, SharingStatus.simulated);
        expect(sent().single.json, {
          'latitude': 6.904,
          'longitude': 79.8975,
          'speed': 0,
          'heading': 0,
          'accuracy': 5,
        });
      });

      test('every 5 seconds it is 50 m closer to the next stop', () async {
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);
        final start = controller.lastFix!.point.distanceTo(lakeDrive);

        clock.advance(const Duration(seconds: 5));
        await controller.tick();

        final fix = controller.lastFix!;
        expect(start - fix.point.distanceTo(lakeDrive), closeTo(50, 0.5));
        expect(fix.speed, 10);
        expect(sent().last.json['speed'], 10);
        expect(sent().last.json['latitude'], closeTo(6.90445, 0.00002));

        clock.advance(const Duration(seconds: 5));
        await controller.tick();
        expect(
          start - controller.lastFix!.point.distanceTo(lakeDrive),
          closeTo(100, 1),
        );
      });

      test('it reaches the stop, the server prompts the arrival, and it '
          'waits there', () async {
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);

        // 445 m at 10 m/s: nine rounds of 5 s.
        for (var round = 0; round < 9; round++) {
          clock.advance(const Duration(seconds: 5));
          await controller.tick();
        }

        expect(controller.lastFix?.point, lakeDrive);
        expect(controller.lastFix?.speed, 0);
        expect(prompts.single.single.stopName, '42 Lake Drive, Rajagiriya');

        clock.advance(const Duration(seconds: 5));
        await controller.tick();
        expect(controller.lastFix?.point, lakeDrive);
      });

      test('when the stop is finished it drives on to the next one', () async {
        const nawalaRoad = GeoPoint(6.8965, 79.89);
        await controller.start(1);
        await controller.startSimulation(from: lakeDrive);

        controller.simulationLeg = () => const SimulatedLeg(stop: nawalaRoad);
        final start = lakeDrive.distanceTo(nawalaRoad);
        clock.advance(const Duration(seconds: 5));
        await controller.tick();

        expect(
          start - controller.lastFix!.point.distanceTo(nawalaRoad),
          closeTo(50, 0.5),
        );
      });

      test('with every stop done it stands still', () async {
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);

        controller.simulationLeg = () => null;
        clock.advance(const Duration(seconds: 5));
        await controller.tick();

        expect(controller.lastFix?.point, southOfIt);
        expect(controller.lastFix?.speed, 0);
      });

      test('with a road to the stop it sets off from the beginning of that '
          'road and follows it, corner by corner', () async {
        controller.simulationLeg = () =>
            const SimulatedLeg(stop: gate, road: cornerRoad);
        await controller.start(1);

        // The driver's home is not needed: the leg says where to start.
        await controller.startSimulation(from: lakeDrive);
        expect(controller.lastFix?.point, southOfIt);
        expect(sent().single.json['latitude'], 6.904);

        // 442 m east, then north: nine rounds are 450 m.
        for (var round = 0; round < 9; round++) {
          clock.advance(const Duration(seconds: 5));
          await controller.tick();
        }
        final fix = controller.lastFix!;
        expect(fix.point.longitude, closeTo(79.9015, 1e-9));
        expect(corner.distanceTo(fix.point), closeTo(8.4, 0.5));
        expect(fix.heading, closeTo(0, 0.5));
        // Every position on the way was sent, one per round.
        expect(sent(), hasLength(10));
        expect(sent().last.json['heading'], closeTo(0, 0.5));
      });

      test('after the app was asleep it does not jump more than 30 s of '
          'driving', () async {
        await controller.start(1);
        await controller.startSimulation(from: const GeoPoint(6.85, 79.8975));
        final start = controller.lastFix!.point.distanceTo(lakeDrive);

        clock.advance(const Duration(minutes: 10));
        await controller.tick();

        expect(
          start - controller.lastFix!.point.distanceTo(lakeDrive),
          closeTo(300, 2),
        );
      });

      test('a real position on the way to the stop: the demo carries on '
          'from there', () async {
        controller.simulationLeg = () =>
            const SimulatedLeg(stop: gate, road: cornerRoad);
        // 110 m along the first stretch and 11 m beside it.
        const onTheWay = GeoPoint(6.9041, 79.8985);
        location.result = const LocationResult.found(
          LocationFix(point: onTheWay, accuracy: 8),
        );
        await controller.start(1);

        await controller.startSimulation(from: lakeDrive);

        expect(controller.lastFix?.point, onTheWay);
        expect(sent().last.json['accuracy'], 5);
      });

      test('a real position far from the route (a laptop in another part '
          'of town): the demo starts at the beginning of the road', () async {
        controller.simulationLeg = () =>
            const SimulatedLeg(stop: gate, road: cornerRoad);
        // Four kilometres away.
        location.result = workingGps;
        await controller.start(1);
        expect(controller.lastFix?.point, const GeoPoint(6.9, 79.86));

        await controller.startSimulation(from: lakeDrive);

        expect(controller.lastFix?.point, southOfIt);
      });

      test('no road and no stop left: it stays at the last real position', () async {
        controller.simulationLeg = () => null;
        location.result = workingGps;
        await controller.start(1);

        await controller.startSimulation(from: southOfIt);

        expect(controller.lastFix?.point, const GeoPoint(6.9, 79.86));
      });

      test('with no position at all it starts a little before the stop', () async {
        await controller.start(1);

        await controller.startSimulation();

        expect(controller.lastFix?.point, RouteSimulator.before(lakeDrive));
      });

      test('with no position and no stop left it starts in Colombo', () async {
        controller.simulationLeg = () => null;
        await controller.start(1);

        await controller.startSimulation();

        expect(controller.lastFix?.point, GeoPoint.colombo);
      });

      test('real GPS is off during the demo: its readings are not used', () async {
        location.result = workingGps;
        await controller.start(1);
        expect(location.isListening, isTrue);

        await controller.startSimulation(from: southOfIt);
        expect(location.isListening, isFalse);

        final asked = location.asked;
        clock.advance(const Duration(seconds: 45));
        await controller.tick();
        expect(location.asked, asked);
        expect(controller.status, SharingStatus.simulated);
      });

      test('stopping the demo drops the pretend position and goes back to '
          'the real GPS', () async {
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);
        clock.advance(const Duration(seconds: 5));
        await controller.tick();
        location.result = const LocationResult.found(
          LocationFix(point: GeoPoint(6.91, 79.87), accuracy: 9),
        );

        await controller.stopSimulation();

        expect(controller.simulating, isFalse);
        expect(controller.status, SharingStatus.sharing);
        expect(controller.lastFix?.point, const GeoPoint(6.91, 79.87));
        expect(location.isListening, isTrue);
        expect(sent().last.json, {
          'latitude': 6.91,
          'longitude': 79.87,
          'accuracy': 9,
        });
      });

      test('stopping the demo where GPS is not allowed shows the problem '
          'again, never the pretend position', () async {
        location.result = const LocationResult.failed(LocationProblem.denied);
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);
        final count = sent().length;

        await controller.stopSimulation();

        expect(controller.lastFix, isNull);
        expect(controller.status, SharingStatus.blocked);
        await controller.tick();
        expect(sent(), hasLength(count));
      });

      test('the demo cannot start without a trip, and not twice', () async {
        await controller.startSimulation(from: southOfIt);
        expect(controller.simulating, isFalse);

        await controller.start(1);
        await controller.startSimulation(from: southOfIt);
        final count = sent().length;
        await controller.startSimulation(from: lakeDrive);

        expect(sent(), hasLength(count));
        expect(controller.lastFix?.point, southOfIt);
      });

      test('"Try again" does nothing during the demo', () async {
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);
        final asked = location.asked;

        await controller.retry();

        expect(location.asked, asked);
        expect(controller.simulating, isTrue);
      });

      test('ending the trip ends the demo', () async {
        await controller.start(1);
        await controller.startSimulation(from: southOfIt);

        controller.stop();

        expect(controller.simulating, isFalse);
        expect(controller.status, SharingStatus.off);
      });
    });
  });
}
