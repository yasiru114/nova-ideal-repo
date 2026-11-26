import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/sos_controller.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/services/driver_sos_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

void main() {
  const raisePath = '/api/driver/trips/1/sos';
  const activePath = '/api/driver/sos/active';
  const cancelPath = '/api/driver/sos/7/cancel';

  late FakeApi api;
  late FakeTrips trips;
  late FakeRealtime realtime;
  late FakeClock clock;
  late SosController controller;

  setUp(() {
    api = FakeApi();
    // The morning trip is in progress; the fake keeps the alert the way
    // the server does (see FakeTrips).
    trips = FakeTrips()
      ..start(1)
      ..install(api);
    realtime = FakeRealtime();
    // FakeTrips writes this moment into `createdAt`.
    clock = FakeClock(DateTime.utc(2026, 11, 25, 0, 50));
    controller = SosController(
      api: DriverSosApi(api.client),
      realtime: realtime,
      clock: clock.call,
    );
  });

  tearDown(() => controller.dispose());

  Future<void> raise([SosType type = SosType.breakdown]) async {
    final result = await controller.raise(tripId: 1, type: type);
    expect(result.ok, isTrue);
  }

  /// The server tells the driver's phone that the alert changed.
  void pushUpdate() => realtime.emitTrip(
    tripEvent('SOS_UPDATED', tripId: 1, payload: trips.sos),
  );

  group('when the driver side starts', () {
    test('no open alert: nothing to show', () async {
      await controller.check();

      expect(api.callsTo('GET', activePath), hasLength(1));
      expect(controller.loaded, isTrue);
      expect(controller.alert, isNull);
      expect(controller.hasOpenAlert, isFalse);
      expect(controller.closedElsewhere, isFalse);
      expect(controller.elapsed, Duration.zero);
      expect(realtime.subscribedTrips, isEmpty);
    });

    test('an alert sent before the app was closed is found again', () async {
      trips.raiseSos(1, 'ACCIDENT');

      await controller.check();

      expect(controller.hasOpenAlert, isTrue);
      expect(controller.alert?.id, 7);
      expect(controller.alert?.sosType, SosType.accident);
      expect(controller.alert?.status, SosStatus.active);
      // And it is followed live from now on.
      expect(realtime.subscribedTrips, {1});
    });

    test('the real server\'s answer is understood', () async {
      api.fixture('GET', activePath, 'live_sos_active');

      await controller.check();

      final alert = controller.alert!;
      final captured = fixtureMap('live_sos_active');
      expect(alert.id, captured['id']);
      expect(alert.sosType?.wire, captured['sosType']);
      expect(alert.tripId, captured['tripId']);
      expect(alert.isOpen, isTrue);
      expect(realtime.subscribedTrips, {captured['tripId']});
    });

    test('the server cannot be reached: the reason is kept', () async {
      api.offline('GET', activePath);

      await controller.check();

      expect(controller.checkError?.isConnectivity, isTrue);
      expect(controller.alert, isNull);
      expect(controller.loaded, isFalse);

      // The next check that works clears it.
      trips.install(api);
      await controller.check();
      expect(controller.checkError, isNull);
      expect(controller.loaded, isTrue);
    });

    test('two checks at once ask the server once', () async {
      final gate = api.hold('GET', activePath);

      final first = controller.check();
      final second = controller.check();
      gate.complete();
      await Future.wait([first, second]);

      expect(api.callsTo('GET', activePath), hasLength(1));
    });
  });

  group('sending the alert', () {
    test('sends the type and the position, and the alert is open', () async {
      final result = await controller.raise(
        tripId: 1,
        type: SosType.breakdown,
        point: const GeoPoint(6.9, 79.86),
      );

      expect(result.ok, isTrue);
      expect(api.callsTo('POST', raisePath).single.json, {
        'sosType': 'BREAKDOWN',
        'latitude': 6.9,
        'longitude': 79.86,
      });
      expect(result.value?.id, 7);
      expect(controller.alert?.status, SosStatus.active);
      expect(controller.alert?.sosType, SosType.breakdown);
      expect(controller.alert?.point, const GeoPoint(6.9, 79.86));
      expect(controller.alert?.studentsOnBoard, 0);
      expect(controller.hasOpenAlert, isTrue);
      expect(realtime.subscribedTrips, {1});
    });

    test('with no GPS position the alert still goes out', () async {
      await raise(SosType.childUnwell);

      expect(api.callsTo('POST', raisePath).single.json, {
        'sosType': 'CHILD_UNWELL',
      });
      expect(controller.alert?.point, isNull);
      expect(controller.hasOpenAlert, isTrue);
    });

    test('every type is sent under the server\'s name', () async {
      const names = {
        SosType.accident: 'ACCIDENT',
        SosType.breakdown: 'BREAKDOWN',
        SosType.childUnwell: 'CHILD_UNWELL',
        SosType.securityThreat: 'SECURITY_THREAT',
        SosType.other: 'OTHER',
      };
      expect(names.keys, SosType.values);
      for (final entry in names.entries) {
        trips.sos = null;
        await raise(entry.key);
        expect(
          api.callsTo('POST', raisePath).last.json['sosType'],
          entry.value,
        );
        expect(controller.alert?.sosType, entry.key);
      }
    });

    test('while it is being sent the screen is busy and a second hold is '
        'ignored', () async {
      final gate = api.hold('POST', raisePath);

      final first = controller.raise(tripId: 1, type: SosType.accident);
      expect(controller.busy, isTrue);
      final second = await controller.raise(tripId: 1, type: SosType.accident);
      expect(second.ignored, isTrue);
      gate.complete();
      await first;

      expect(controller.busy, isFalse);
      expect(api.callsTo('POST', raisePath), hasLength(1));
    });

    test('no connection: the driver is told, and no alert is shown as '
        'sent', () async {
      api.offline('POST', raisePath);

      final result = await controller.raise(tripId: 1, type: SosType.accident);

      expect(result.ok, isFalse);
      expect(result.error?.isConnectivity, isTrue);
      expect(controller.alert, isNull);
      expect(controller.hasOpenAlert, isFalse);
      expect(controller.busy, isFalse);
      expect(realtime.subscribedTrips, isEmpty);
    });

    test('the server refuses (the trip is not in progress)', () async {
      // HAND-WRITTEN: the live test only raises an alert on its own
      // running trip, so these words are not recorded.
      api.fail(
        'POST',
        raisePath,
        409,
        'An alert can only be sent while a trip is in progress.',
      );

      final result = await controller.raise(tripId: 1, type: SosType.other);

      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(
        result.error?.message,
        'An alert can only be sent while a trip is in progress.',
      );
      expect(controller.hasOpenAlert, isFalse);
    });

    test('raising again while one is open shows the open one', () async {
      await raise(SosType.breakdown);

      final again = await controller.raise(tripId: 1, type: SosType.accident);

      expect(again.value?.id, 7);
      expect(controller.alert?.sosType, SosType.breakdown);
    });
  });

  group('following the alert live', () {
    setUp(raise);

    test('an administrator acknowledges it', () {
      trips.acknowledgeSos(by: 'Admin Nimal');
      pushUpdate();

      expect(controller.alert?.status, SosStatus.acknowledged);
      expect(controller.alert?.acknowledgedByName, 'Admin Nimal');
      expect(controller.alert?.isAcknowledged, isTrue);
      // Help is on the way, but it is not over.
      expect(controller.hasOpenAlert, isTrue);
      expect(realtime.subscribedTrips, {1});
    });

    test('an administrator resolves it: closed, with how it ended', () {
      trips
        ..acknowledgeSos()
        ..resolveSos(resolution: 'A standby van collected the students.');
      pushUpdate();

      expect(controller.alert?.status, SosStatus.resolved);
      expect(
        controller.alert?.resolution,
        'A standby van collected the students.',
      );
      expect(controller.alert?.isAcknowledged, isTrue);
      expect(controller.hasOpenAlert, isFalse);
      expect(controller.closedElsewhere, isFalse);
      // Nothing left to listen for.
      expect(realtime.subscribedTrips, isEmpty);
    });

    test('listeners are told, so the status screen redraws', () {
      var changes = 0;
      controller.addListener(() => changes++);

      trips.acknowledgeSos();
      pushUpdate();

      expect(changes, 1);
    });

    test('news about a different alert is ignored', () {
      realtime.emitTrip(
        tripEvent(
          'SOS_UPDATED',
          tripId: 1,
          payload: {...trips.sos!, 'id': 99, 'status': 'RESOLVED'},
        ),
      );

      expect(controller.alert?.id, 7);
      expect(controller.hasOpenAlert, isTrue);
    });

    test('other events of the trip are ignored', () {
      realtime
        ..emitTrip(tripEvent('ROSTER_CHANGED', tripId: 1))
        ..emitTrip(tripEvent('SOS_UPDATED', tripId: 1))
        ..emitTrip(locationEvent(tripId: 1));

      expect(controller.alert?.status, SosStatus.active);
    });

    test('in case an event was missed, the server is asked every 10 '
        'seconds', () async {
      expect(AppConfig.sosRefresh, const Duration(seconds: 10));
      trips.acknowledgeSos();

      // Too early: only the counter moves.
      clock.advance(const Duration(seconds: 9));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), isEmpty);
      expect(controller.alert?.status, SosStatus.active);

      clock.advance(const Duration(seconds: 1));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), hasLength(1));
      expect(controller.alert?.status, SosStatus.acknowledged);

      // And again ten seconds after that, not before.
      clock.advance(const Duration(seconds: 5));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), hasLength(1));
      clock.advance(const Duration(seconds: 5));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), hasLength(2));
    });

    test('the timer does this by itself while the alert is open', () async {
      clock.advance(const Duration(seconds: 10));

      // The real timer fires once a second.
      await Future<void>.delayed(const Duration(milliseconds: 1300));

      expect(api.callsTo('GET', activePath), isNotEmpty);
    });

    test('closed by an administrator while this phone was not listening: '
        'the screen only says it is closed', () async {
      trips.resolveSos();

      clock.advance(const Duration(seconds: 10));
      controller.tick();
      await pumpEventQueue();

      expect(controller.closedElsewhere, isTrue);
      expect(controller.hasOpenAlert, isFalse);
      // What was last known is kept for the status screen.
      expect(controller.alert?.id, 7);
      expect(realtime.subscribedTrips, isEmpty);

      // A closed alert is not asked about any more.
      clock.advance(const Duration(minutes: 1));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), hasLength(1));
    });

    test('a failed check is tried again after 10 seconds, not every '
        'second', () async {
      api.offline('GET', activePath);
      clock.advance(const Duration(seconds: 10));
      controller.tick();
      await pumpEventQueue();
      expect(controller.checkError?.isConnectivity, isTrue);
      // Not knowing is not the same as closed.
      expect(controller.hasOpenAlert, isTrue);

      clock.advance(const Duration(seconds: 1));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), hasLength(1));

      clock.advance(const Duration(seconds: 9));
      controller.tick();
      await pumpEventQueue();
      expect(api.callsTo('GET', activePath), hasLength(2));
    });

    test('when the connection comes back the server is asked at once', () async {
      trips.acknowledgeSos();

      realtime.emitReconnected();
      await pumpEventQueue();

      expect(api.callsTo('GET', activePath), hasLength(1));
      expect(controller.alert?.status, SosStatus.acknowledged);
    });

    test('the counter shows how long ago it was sent', () {
      expect(controller.elapsed, Duration.zero);

      clock.advance(const Duration(seconds: 75));
      expect(controller.elapsed, const Duration(seconds: 75));
    });

    test('a phone clock that is behind never shows a negative time', () {
      clock.now = DateTime.utc(2026, 11, 25, 0, 49);
      expect(controller.elapsed, Duration.zero);
    });
  });

  group('cancelling ("it was a mistake")', () {
    setUp(raise);

    test('the alert is closed as cancelled by the driver', () async {
      final result = await controller.cancel();

      expect(result.ok, isTrue);
      expect(api.callsTo('POST', cancelPath), hasLength(1));
      expect(controller.alert?.status, SosStatus.cancelled);
      expect(controller.alert?.resolution, 'Cancelled by the driver');
      expect(controller.hasOpenAlert, isFalse);
      expect(controller.closedElsewhere, isFalse);
      expect(realtime.subscribedTrips, isEmpty);
    });

    test('the real server\'s answer is understood', () async {
      api.fixture('POST', cancelPath, 'live_sos_cancelled');

      final result = await controller.cancel();

      expect(result.value?.status, SosStatus.cancelled);
      expect(
        result.value?.resolution,
        fixtureMap('live_sos_cancelled')['resolution'],
      );
      expect(controller.hasOpenAlert, isFalse);
    });

    test('no connection: the alert stays open and the driver is told', () async {
      api.offline('POST', cancelPath);

      final result = await controller.cancel();

      expect(result.error?.isConnectivity, isTrue);
      expect(controller.alert?.status, SosStatus.active);
      expect(controller.hasOpenAlert, isTrue);
      expect(realtime.subscribedTrips, {1});
    });

    test('already closed by an administrator (409): the screen shows what '
        'is true now', () async {
      trips.resolveSos();

      final result = await controller.cancel();

      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(result.error?.message, 'This alert is already closed.');
      // It asked the server and found no open alert.
      expect(api.callsTo('GET', activePath), hasLength(1));
      expect(controller.hasOpenAlert, isFalse);
      expect(controller.closedElsewhere, isTrue);
    });

    test('a second tap while cancelling is ignored', () async {
      final gate = api.hold('POST', cancelPath);

      final first = controller.cancel();
      final second = await controller.cancel();
      expect(second.ignored, isTrue);
      gate.complete();
      await first;

      expect(api.callsTo('POST', cancelPath), hasLength(1));
    });

    test('after cancelling, a new alert can be sent', () async {
      await controller.cancel();

      await raise(SosType.accident);

      expect(controller.hasOpenAlert, isTrue);
      expect(controller.alert?.sosType, SosType.accident);
      expect(realtime.subscribedTrips, {1});
    });
  });

  test('cancelling with no alert is refused without a request', () async {
    final result = await controller.cancel();

    expect(result.ok, isFalse);
    expect(result.error?.message, 'There is no alert to cancel.');
    expect(api.calls, isEmpty);
  });

  group('leaving the status screen', () {
    test('an open alert is never forgotten', () async {
      await raise();

      controller.dismiss();

      expect(controller.alert, isNotNull);
      expect(controller.hasOpenAlert, isTrue);
    });

    test('a cancelled alert is forgotten', () async {
      await raise();
      await controller.cancel();

      controller.dismiss();

      expect(controller.alert, isNull);
      expect(controller.elapsed, Duration.zero);
    });

    test('an alert closed elsewhere is forgotten too', () async {
      await raise();
      trips.resolveSos();
      await controller.check();
      expect(controller.closedElsewhere, isTrue);

      controller.dismiss();

      expect(controller.alert, isNull);
      expect(controller.closedElsewhere, isFalse);
    });
  });

  test('with no alert the timer round does nothing', () async {
    controller.tick();
    await pumpEventQueue();

    expect(api.calls, isEmpty);
  });

  test('signing out stops the listening', () async {
    final own = SosController(
      api: DriverSosApi(api.client),
      realtime: realtime,
      clock: clock.call,
    );
    await own.raise(tripId: 1, type: SosType.other);
    expect(realtime.subscribedTrips, {1});

    own.dispose();

    expect(realtime.subscribedTrips, isEmpty);
    realtime.emitReconnected();
    await pumpEventQueue();
    // Only the controller that is still alive (from setUp) asks.
    expect(api.callsTo('GET', activePath), hasLength(1));
  });
}
