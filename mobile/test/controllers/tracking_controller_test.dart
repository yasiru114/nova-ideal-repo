import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/rules_controller.dart';
import 'package:novasys_mobile/controllers/tracking_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/tracking.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/tracking_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

const trackingPath = '/api/parent/students/*/tracking';

// `runningTrip` and `locationEvent` (test/support/samples.dart) are
// hand-written samples: the demo data had no trip in progress when the
// fixtures were captured.

void main() {
  late FakeApi api;
  late FakeRealtime realtime;
  late FakeClock clock;
  late RulesController rules;
  late TrackingController controller;

  setUp(() {
    api = FakeApi();
    realtime = FakeRealtime();
    // 06:40 in Colombo, during the morning trip.
    clock = FakeClock(DateTime.utc(2026, 11, 25, 1, 10));
    rules = RulesController(CommonApi(api.client));
    controller = TrackingController(
      api: TrackingApi(api.client),
      realtime: realtime,
      rules: rules,
      clock: clock.call,
    );
  });

  tearDown(() => controller.dispose());

  int restCalls() => api.callsTo('GET', trackingPath).length;

  group('loading', () {
    test(
      'shows loading, then the trip, and listens to its live events',
      () async {
        api.fixture('GET', trackingPath, 'tracking_scheduled');
        final gate = api.hold('GET', trackingPath);

        final loading = controller.watch(1);
        expect(controller.loading, isTrue);
        expect(controller.tracking, isNull);

        gate.complete();
        await loading;
        expect(controller.loading, isFalse);
        expect(controller.loaded, isTrue);
        expect(controller.tracking?.studentName, 'Sanuli Perera');
        expect(api.calls.single.path, '/api/parent/students/1/tracking');
        expect(realtime.subscribedTrips, {1});
      },
    );

    test('a failure on the first load is the error', () async {
      api.offline('GET', trackingPath);
      await controller.watch(1);
      expect(controller.tracking, isNull);
      expect(controller.error?.kind, ApiErrorKind.noConnection);
      expect(controller.loading, isFalse);
    });

    test('no trip today: nothing to subscribe to', () async {
      api.reply('GET', trackingPath, {
        'studentId': 1,
        'studentName': 'Sanuli Perera',
        'assignment': {'driverId': 1, 'driverName': 'Ruwan Jayasinghe'},
        'stops': [],
        'statusText': 'No trip is scheduled for today.',
      });
      await controller.watch(1);
      expect(controller.loaded, isTrue);
      expect(controller.tracking?.trip, isNull);
      expect(controller.signal, isNull);
      expect(realtime.subscribedTrips, isEmpty);
    });
  });

  group('how the bus position is presented', () {
    test('a trip that has not started has no bus signal', () async {
      api.fixture('GET', trackingPath, 'tracking_scheduled');
      await controller.watch(1);
      expect(controller.signal, isNull);
      expect(controller.secondsSinceFix, isNull);
      expect(controller.eta, isNull);
    });

    test('LIVE while the position is fresh', () async {
      api.reply('GET', trackingPath, runningTrip(secondsSinceUpdate: 8));
      await controller.watch(1);
      expect(controller.signal, BusSignal.live);
      expect(controller.secondsSinceFix, 8);
    });

    test(
      'the same position turns STALE once it is older than the limit',
      () async {
        api.reply('GET', trackingPath, runningTrip(secondsSinceUpdate: 8));
        await controller.watch(1);

        clock.advance(const Duration(seconds: 52)); // 60s old: the limit
        expect(controller.secondsSinceFix, 60);
        expect(controller.signal, BusSignal.live);

        clock.advance(const Duration(seconds: 1)); // 61s old
        expect(controller.signal, BusSignal.stale);

        clock.advance(const Duration(minutes: 2));
        expect(controller.secondsSinceFix, 181);
        expect(controller.signal, BusSignal.stale);
      },
    );

    test(
      'STALE at once when the server already reports an old position',
      () async {
        api.reply('GET', trackingPath, runningTrip(secondsSinceUpdate: 300));
        await controller.watch(1);
        expect(controller.signal, BusSignal.stale);
        expect(controller.secondsSinceFix, 300);
      },
    );

    test(
      'UNAVAILABLE when the trip runs but no position has arrived',
      () async {
        api.reply('GET', trackingPath, runningTrip(withPosition: false));
        await controller.watch(1);
        expect(controller.signal, BusSignal.unavailable);
        expect(controller.secondsSinceFix, isNull);
      },
    );

    test('the stale limit comes from the server settings', () async {
      api
        ..reply('GET', '/api/settings', {'staleLocationSeconds': 30})
        ..reply('GET', trackingPath, runningTrip(secondsSinceUpdate: 31));
      await rules.load();
      await controller.watch(1);
      expect(controller.signal, BusSignal.stale);
    });

    test('a wrong phone clock does not make a live bus look stale', () async {
      // The phone is a day ahead of the server; age is still 8 seconds
      // because it is measured from the moment the answer arrived.
      clock.now = DateTime.utc(2026, 11, 26, 1, 10);
      api.reply('GET', trackingPath, runningTrip(secondsSinceUpdate: 8));
      await controller.watch(1);
      expect(controller.secondsSinceFix, 8);
      expect(controller.signal, BusSignal.live);
    });

    test('arrival time counts from when the answer arrived', () async {
      api.reply('GET', trackingPath, runningTrip(etaMinutes: 12));
      await controller.watch(1);
      expect(controller.eta, DateTime.utc(2026, 11, 25, 1, 22));
      // It does not drift while the screen stays open.
      clock.advance(const Duration(minutes: 3));
      expect(controller.eta, DateTime.utc(2026, 11, 25, 1, 22));
    });
  });

  group('live events', () {
    setUp(() async {
      api.reply('GET', trackingPath, runningTrip(secondsSinceUpdate: 8));
      await controller.watch(1);
    });

    test('a LOCATION event moves the bus without asking the server', () async {
      clock.advance(const Duration(minutes: 5));
      expect(controller.signal, BusSignal.stale);
      var notified = 0;
      controller.addListener(() => notified++);

      realtime.emitTrip(locationEvent(latitude: 6.9050));

      expect(
        controller.tracking?.lastLocation?.point,
        const GeoPoint(6.9050, 79.8650),
      );
      expect(controller.secondsSinceFix, 0);
      expect(controller.signal, BusSignal.live);
      expect(notified, 1);
      expect(restCalls(), 1);
    });

    test('an event of another trip is ignored', () async {
      final before = controller.tracking?.lastLocation?.point;
      realtime.emitTrip(locationEvent(tripId: 99));
      expect(controller.tracking?.lastLocation?.point, before);
    });

    test('TRIP_STATUS reloads, because the whole picture changed', () async {
      api.fixture('GET', trackingPath, 'tracking_scheduled');
      realtime.emitTrip(
        TripEvent.fromJson(const {
          'type': 'TRIP_STATUS',
          'tripId': 1,
          'payload': {'id': 1, 'status': 'COMPLETED'},
        }),
      );
      await pumpEventQueue();
      expect(restCalls(), 2);
      expect(controller.tracking?.trip?.status, TripStatus.scheduled);
      expect(controller.signal, isNull);
    });

    test('ATTENDANCE reloads, so "On the bus" appears', () async {
      api.reply('GET', trackingPath, runningTrip(attendance: 'BOARDED'));
      realtime.emitTrip(
        TripEvent.fromJson(const {'type': 'ATTENDANCE', 'tripId': 1}),
      );
      await pumpEventQueue();
      expect(restCalls(), 2);
      expect(controller.tracking?.attendanceStatus, AttendanceStatus.boarded);
    });

    test('after a reconnect missed events are made up by reloading', () async {
      realtime.emitReconnected();
      await pumpEventQueue();
      expect(restCalls(), 2);
    });

    test(
      'a failed background refresh keeps the last position on screen',
      () async {
        api.offline('GET', trackingPath);
        await controller.refresh();
        expect(controller.tracking, isNotNull);
        expect(controller.error, isNull);
        expect(controller.loading, isFalse);
        // With no fresh data the position simply ages into "stale".
        clock.advance(const Duration(minutes: 2));
        expect(controller.signal, BusSignal.stale);
      },
    );
  });

  group('switching and stopping', () {
    test('another child replaces the trip and its subscription', () async {
      api.reply('GET', '/api/parent/students/1/tracking', runningTrip());
      api.reply(
        'GET',
        '/api/parent/students/2/tracking',
        fixtureWith('tracking_scheduled', {
          'studentId': 2,
          'studentName': 'Kavin Perera',
          'trip': {'id': 7},
        }),
      );
      await controller.watch(1);
      expect(realtime.subscribedTrips, {1});

      final switching = controller.watch(2);
      // The first child's trip must not stay on screen while loading.
      expect(controller.tracking, isNull);
      await switching;
      expect(controller.tracking?.studentName, 'Kavin Perera');
      expect(realtime.subscribedTrips, {7});
    });

    test('a slow answer for the previous child is thrown away', () async {
      api.reply('GET', '/api/parent/students/1/tracking', runningTrip());
      api.reply(
        'GET',
        '/api/parent/students/2/tracking',
        fixtureWith('tracking_scheduled', {'studentId': 2}),
      );
      final gate = api.hold('GET', '/api/parent/students/1/tracking');
      final first = controller.watch(1);
      await controller.watch(2);
      gate.complete();
      await first;
      expect(controller.tracking?.studentId, 2);
    });

    test('clear() forgets the trip and stops listening', () async {
      api.reply('GET', trackingPath, runningTrip());
      await controller.watch(1);
      controller.clear();
      expect(controller.tracking, isNull);
      expect(controller.studentId, isNull);
      expect(controller.loaded, isFalse);
      expect(realtime.subscribedTrips, isEmpty);
    });
  });

  group('timers', () {
    testWidgets('reloads every 20 seconds even when the socket is silent', (
      tester,
    ) async {
      final api = FakeApi()..reply('GET', trackingPath, runningTrip());
      final controller = TrackingController(
        api: TrackingApi(api.client),
        realtime: FakeRealtime(),
        rules: RulesController(CommonApi(api.client)),
      );
      addTearDown(controller.dispose);

      await controller.watch(1);
      expect(api.calls, hasLength(1));

      await tester.pump(const Duration(seconds: 20));
      expect(api.calls, hasLength(2));
      await tester.pump(const Duration(seconds: 20));
      expect(api.calls, hasLength(3));

      // In the background nothing is requested.
      controller.pause();
      await tester.pump(const Duration(minutes: 2));
      expect(api.calls, hasLength(3));

      // Coming back reloads at once and restarts the timer.
      controller.resume();
      await tester.pump();
      expect(api.calls, hasLength(4));
      await tester.pump(const Duration(seconds: 20));
      expect(api.calls, hasLength(5));
    });

    testWidgets('views are rebuilt every 5 seconds so the age keeps counting', (
      tester,
    ) async {
      final api = FakeApi()..reply('GET', trackingPath, runningTrip());
      final controller = TrackingController(
        api: TrackingApi(api.client),
        realtime: FakeRealtime(),
        rules: RulesController(CommonApi(api.client)),
        refreshEvery: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);
      await controller.watch(1);

      var notified = 0;
      controller.addListener(() => notified++);
      await tester.pump(const Duration(seconds: 15));
      expect(notified, 3);
    });
  });
}
