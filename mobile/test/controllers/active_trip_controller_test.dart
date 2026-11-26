import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/active_trip_controller.dart';
import 'package:novasys_mobile/controllers/driver_today_controller.dart';
import 'package:novasys_mobile/controllers/trip_location_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/trip_detail.dart';
import 'package:novasys_mobile/services/driver_trips_api.dart';
import 'package:novasys_mobile/services/location_service.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

/// The trip controller against a fake server that keeps the two demo
/// trips and changes them the way the real server does ([FakeTrips]).
///
/// Morning trip 1, in driving order: Hiruni (4) at 3 Station Road, Sanuli
/// (1) and Kavin (2) at 42 Lake Drive, Thisal (3) at 15 Nawala Road; then
/// Visakha Vidyalaya (Sanuli, Hiruni) and Royal College (Kavin, Thisal).
/// Afternoon trip 2: Sanuli from Visakha Vidyalaya, Kavin and Thisal from
/// Royal College; then home to 15 Nawala Road and to 42 Lake Drive.
void main() {
  const stationRoad = 'P:6.8905,79.9022';
  const lakeDrive = 'P:6.908,79.8975';
  const nawalaRoad = 'P:6.8965,79.89';
  const visakha = 'S:1';
  const royalCollege = 'S:2';

  late FakeApi api;
  late FakeTrips trips;
  late FakeRealtime realtime;
  late FakeLocation location;
  late TripLocationController sharing;
  late DriverTodayController today;
  late ActiveTripController controller;

  setUp(() {
    api = FakeApi();
    trips = FakeTrips()..install(api);
    realtime = FakeRealtime();
    location = FakeLocation();
    final tripsApi = DriverTripsApi(api.client);
    sharing = TripLocationController(api: tripsApi, location: location);
    today = DriverTodayController(api: tripsApi);
    controller = ActiveTripController(
      api: tripsApi,
      realtime: realtime,
      sharing: sharing,
      today: today,
    );
  });

  tearDown(() {
    controller.dispose();
    sharing.dispose();
    today.dispose();
  });

  /// Lets everything that was started (requests, the first position)
  /// finish.
  Future<void> settle() => pumpEventQueue();

  /// Opens trip [id] already in progress.
  Future<void> openRunning(int id) async {
    trips.start(id);
    await controller.open(id);
    await settle();
  }

  AttendanceStatus? statusOf(int studentId) =>
      controller.trip?.entry(studentId)?.status;

  List<RecordedCall> posts(String path) => api.callsTo('POST', path);

  group('opening a trip', () {
    test('a trip that has not started: its stops, and no location is shared', () async {
      await controller.open(1);
      await settle();

      expect(controller.loaded, isTrue);
      expect(controller.trip?.trip.isScheduled, isTrue);
      expect(controller.currentStop?.key, stationRoad);
      expect(controller.targetStop?.key, stationRoad);
      expect(controller.numberOf(controller.currentStop!), 1);
      expect(controller.stopAfterCurrent?.key, lakeDrive);
      expect(realtime.subscribedTrips, {1});
      expect(sharing.isActive, isFalse);
      expect(location.asked, 0);
      expect(posts('/api/driver/trips/1/location'), isEmpty);
    });

    test('a trip in progress: location sharing starts by itself', () async {
      await openRunning(1);

      expect(controller.trip?.trip.isRunning, isTrue);
      expect(sharing.tripId, 1);
      expect(location.isListening, isTrue);
      expect(posts('/api/driver/trips/1/location'), hasLength(1));
    });

    test('no connection: the error, and "connection lost"', () async {
      api.offline('GET', '/api/driver/trips/1');

      await controller.open(1);

      expect(controller.trip, isNull);
      expect(controller.error?.isConnectivity, isTrue);
      expect(controller.connectionLost, isTrue);

      // Retry after the connection is back.
      trips.install(api);
      await controller.refresh();
      expect(controller.trip?.id, 1);
      expect(controller.connectionLost, isFalse);
      expect(controller.error, isNull);
    });

    test('a trip that does not exist (or is another driver\'s)', () async {
      await controller.open(99);

      expect(controller.trip, isNull);
      expect(controller.error?.kind, ApiErrorKind.notFound);
      expect(controller.connectionLost, isFalse);
    });

    test('opening another trip forgets the first one', () async {
      await controller.open(1);
      controller.focusStop(controller.trip!.stops[2]);

      await controller.open(2);

      expect(controller.tripId, 2);
      expect(controller.trip?.isMorning, isFalse);
      expect(controller.focusedStopKey, isNull);
      // In the afternoon the first stop is a school.
      expect(controller.currentStop?.key, visakha);
      expect(realtime.subscribedTrips, {2});
    });
  });

  group('starting', () {
    test('Start trip: in progress, the Today tab knows, and the location '
        'is shared', () async {
      await today.load();

      final result = await controller.start(1);
      await settle();

      expect(result.ok, isTrue);
      expect(posts('/api/driver/trips/1/start'), hasLength(1));
      expect(controller.trip?.trip.isRunning, isTrue);
      expect(controller.trip?.trip.startedAt, isNotNull);
      // The Today tab shows the same state without asking the server.
      expect(today.running?.id, 1);
      expect(sharing.tripId, 1);
      expect(location.isListening, isTrue);
      expect(realtime.subscribedTrips, {1});
    });

    test('refused while another trip is running: the server\'s reason', () async {
      trips.start(2);

      final result = await controller.start(1);
      await settle();

      expect(result.ok, isFalse);
      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(
        result.error?.message,
        'Finish your current trip before starting another one.',
      );
      // The trip was reloaded and is still waiting to start.
      expect(controller.trip?.trip.isScheduled, isTrue);
      expect(sharing.isActive, isFalse);
    });

    test('refused for a suspended driver (403): nothing starts', () async {
      // HAND-WRITTEN: the live test has no suspended driver of its own.
      api.fail(
        'POST',
        '/api/driver/trips/1/start',
        403,
        'Your account is suspended. You cannot start trips.',
      );

      final result = await controller.start(1);
      await settle();

      expect(result.error?.kind, ApiErrorKind.forbidden);
      expect(
        result.error?.message,
        'Your account is suspended. You cannot start trips.',
      );
      expect(sharing.isActive, isFalse);
    });

    test('no connection: the trip does not start, and it says so', () async {
      await controller.open(1);
      api.offline('POST', '/api/driver/trips/1/start');

      final result = await controller.start(1);

      expect(result.error?.isConnectivity, isTrue);
      expect(controller.connectionLost, isTrue);
      expect(controller.trip?.trip.isScheduled, isTrue);
    });
  });

  group('at a pickup stop (morning)', () {
    setUp(() => openRunning(1));

    test('Board: the student is on board and the counters follow', () async {
      final result = await controller.board(1);

      expect(result.ok, isTrue);
      expect(posts('/api/driver/trips/1/students/1/board'), hasLength(1));
      expect(statusOf(1), AttendanceStatus.boarded);
      expect(controller.trip?.entry(1)?.boardedAt, isNotNull);
      expect(controller.trip?.trip.boarded, 1);
      expect(controller.trip?.trip.expected, 3);
      expect(controller.busyStudentId, isNull);
      expect(controller.busy, isFalse);
      // Her stop is in front now, and Kavin is still waiting at that gate.
      expect(controller.currentStop?.key, lakeDrive);
      expect(controller.currentStop?.done, isFalse);
      // The Today tab's card shows the same numbers.
      expect(today.details[1]?.trip.boarded, 1);
    });

    test('the button that was tapped shows progress while the request runs', () async {
      final gate = api.hold('POST', '/api/driver/trips/1/students/1/board');

      final boarding = controller.board(1);
      expect(controller.busyStudentId, 1);
      expect(controller.busy, isTrue);

      // A second tap, on any student, is ignored meanwhile.
      final second = await controller.board(2);
      expect(second.ignored, isTrue);

      gate.complete();
      await boarding;
      expect(controller.busyStudentId, isNull);
      expect(posts('/api/driver/trips/1/students/2/board'), isEmpty);
    });

    test('when the stop is finished it stays in front until "Continue", so '
        'a wrong tap can still be undone', () async {
      await controller.board(4);

      expect(controller.currentStop?.key, stationRoad);
      expect(controller.currentStop?.done, isTrue);
      // The van, however, should head for the next stop.
      expect(controller.targetStop?.key, lakeDrive);
      expect(controller.stopAfterCurrent?.key, lakeDrive);

      controller.continueToNext();

      expect(controller.currentStop?.key, lakeDrive);
      expect(controller.numberOf(controller.currentStop!), 2);
    });

    test('Not at stop: the student is marked, and a stop with nobody left '
        'leaves the route', () async {
      expect(controller.currentStop?.key, stationRoad);

      final result = await controller.noShow(4);

      expect(result.ok, isTrue);
      expect(posts('/api/driver/trips/1/students/4/no-show'), hasLength(1));
      expect(statusOf(4), AttendanceStatus.noShow);
      expect(controller.trip?.trip.noShow, 1);
      // Hiruni was the only one there: the stop is gone ...
      expect(
        controller.trip?.stops.map((stop) => stop.key),
        isNot(contains(stationRoad)),
      );
      // ... and so is she from her school's list.
      expect(
        controller.trip?.stops
            .firstWhere((stop) => stop.key == visakha)
            .studentIds,
        [1],
      );
      // The screen moves to the first stop that still has work.
      expect(controller.focusedStopKey, isNull);
      expect(controller.currentStop?.key, lakeDrive);
      expect(controller.numberOf(controller.currentStop!), 1);
    });

    test('Undo takes back a Board', () async {
      await controller.board(1);

      final result = await controller.undo(1);

      expect(result.ok, isTrue);
      expect(posts('/api/driver/trips/1/students/1/undo'), hasLength(1));
      expect(statusOf(1), AttendanceStatus.expected);
      expect(controller.trip?.entry(1)?.boardedAt, isNull);
      expect(controller.trip?.trip.boarded, 0);
    });

    test('Undo takes back a "Not at stop": the stop returns to the route', () async {
      await controller.noShow(3);
      expect(controller.trip?.stops, hasLength(4));

      await controller.undo(3);

      // Back in its old place: the order of a started trip is fixed.
      expect(statusOf(3), AttendanceStatus.expected);
      expect(controller.trip?.stops, hasLength(5));
      expect(controller.trip?.stops[2].key, nawalaRoad);
    });

    test('already boarded (409): the reason, and the screen shows what is '
        'true now', () async {
      // Marked from somewhere else; this screen still shows "waiting".
      trips.mark(1, 1, 'BOARDED');
      expect(statusOf(1), AttendanceStatus.expected);

      final result = await controller.board(1);

      expect(result.ok, isFalse);
      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(
        result.error?.message,
        'Sanuli Perera is already marked as boarded.',
      );
      expect(statusOf(1), AttendanceStatus.boarded);
    });

    test('connection lost: nothing is recorded, the screen knows, and '
        'Retry brings it back', () async {
      api.offline('POST', '/api/driver/trips/1/students/1/board');

      final result = await controller.board(1);

      expect(result.ok, isFalse);
      expect(result.error?.isConnectivity, isTrue);
      expect(controller.connectionLost, isTrue);
      expect(statusOf(1), AttendanceStatus.expected);
      expect(controller.busyStudentId, isNull);

      // Still no connection when the driver taps Retry.
      api.offline('GET', '/api/driver/trips/1');
      await controller.refresh();
      expect(controller.connectionLost, isTrue);
      expect(controller.trip, isNotNull);

      // The connection is back.
      trips.install(api);
      await controller.refresh();
      expect(controller.connectionLost, isFalse);

      final again = await controller.board(1);
      expect(again.ok, isTrue);
      expect(statusOf(1), AttendanceStatus.boarded);
    });

    test('the driver can look at another stop and come back', () async {
      final school = controller.trip!.stops.firstWhere(
        (stop) => stop.key == royalCollege,
      );

      controller.focusStop(school);
      expect(controller.currentStop?.key, royalCollege);
      expect(controller.numberOf(school), 5);
      // The demo van drives to the stop the driver chose.
      expect(controller.targetStop?.key, royalCollege);

      // A tap on a student of another stop brings that stop forward.
      await controller.board(4);
      expect(controller.currentStop?.key, stationRoad);
    });
  });

  group('at a school (morning)', () {
    setUp(() async {
      trips.start(1);
      for (final student in [1, 2, 3, 4]) {
        trips.mark(1, student, 'BOARDED');
      }
      await controller.open(1);
      await settle();
    });

    test('the pickups are done, so the next stop is the first school', () {
      expect(controller.currentStop?.key, visakha);
      expect(controller.trip?.doneStops, 3);
      expect(controller.trip?.onBoard, hasLength(4));
    });

    test('one drop-off at a school: the request names nobody', () async {
      final result = await controller.dropOff(1);

      expect(result.ok, isTrue);
      final sent = posts('/api/driver/trips/1/students/1/drop-off').single;
      expect(sent.json, isEmpty);
      expect(statusOf(1), AttendanceStatus.droppedOff);
      expect(controller.trip?.entry(1)?.droppedAt, isNotNull);
      expect(controller.trip?.entry(1)?.receivedBy, isNull);
      // Hiruni is still on board, so the school is not done.
      expect(controller.currentStop?.key, visakha);
      expect(controller.currentStop?.done, isFalse);
    });

    test('"Select all" drops off everyone of the school, one request each', () async {
      var updates = 0;
      controller.addListener(() => updates++);

      final result = await controller.dropOffAll([1, 4]);

      expect(result.ok, isTrue);
      expect(posts('/api/driver/trips/1/students/*/drop-off'), hasLength(2));
      expect(statusOf(1), AttendanceStatus.droppedOff);
      expect(statusOf(4), AttendanceStatus.droppedOff);
      expect(controller.trip?.trip.droppedOff, 2);
      expect(
        controller.trip?.stops.firstWhere((stop) => stop.key == visakha).done,
        isTrue,
      );
      // The screen was told after each student, not only at the end.
      expect(updates, greaterThanOrEqualTo(3));
    });

    test('afterwards the school stays in front and "Next stop" leads on '
        'from it, so no later school is skipped', () async {
      // The trip was opened in the middle: no stop was chosen by hand.
      expect(controller.focusedStopKey, isNull);
      expect(controller.currentStop?.key, visakha);

      await controller.dropOffAll([1, 4]);

      // Still Visakha Vidyalaya, now done; Royal College is next.
      expect(controller.currentStop?.key, visakha);
      expect(controller.currentStop?.done, isTrue);
      expect(controller.targetStop?.key, royalCollege);
      expect(controller.stopAfterCurrent?.name, 'Royal College');

      controller.continueToNext();
      expect(controller.currentStop?.name, 'Royal College');
    });

    test('it stops at the first refusal; those before stay dropped off', () async {
      api.fail(
        'POST',
        '/api/driver/trips/1/students/3/drop-off',
        409,
        'Thisal Gunawardena is not on board.',
      );

      final result = await controller.dropOffAll([2, 3, 1]);

      expect(result.ok, isFalse);
      expect(result.error?.message, 'Thisal Gunawardena is not on board.');
      expect(statusOf(2), AttendanceStatus.droppedOff);
      expect(statusOf(3), AttendanceStatus.boarded);
      // Sanuli came after the refusal and was not sent.
      expect(posts('/api/driver/trips/1/students/1/drop-off'), isEmpty);
      expect(statusOf(1), AttendanceStatus.boarded);
    });
  });

  group('handing over at home (afternoon)', () {
    const thisalHome = 'P:6.8965,79.89';

    setUp(() async {
      trips.start(2);
      for (final student in [1, 2, 3]) {
        trips.mark(2, student, 'BOARDED');
      }
      await controller.open(2);
      await settle();
    });

    test('in the afternoon the schools are where students get on', () {
      expect(controller.trip?.isMorning, isFalse);
      // Everyone is on board, so the next stop is the first home.
      expect(controller.currentStop?.key, thisalHome);
      expect(controller.currentStop?.stopType, StopType.dropoff);
    });

    test('a safe handover: one request with the name of the adult who '
        'received the child, and nothing else', () async {
      final result = await controller.dropOff(
        3,
        const DropOffInput(receivedBy: ' Chathura Gunawardena '),
      );

      expect(result.ok, isTrue);
      final sent = posts('/api/driver/trips/2/students/3/drop-off').single;
      expect(sent.json, {'receivedBy': 'Chathura Gunawardena'});
      final entry = controller.trip!.entry(3)!;
      expect(entry.isDroppedOff, isTrue);
      expect(entry.receivedBy, 'Chathura Gunawardena');
      expect(entry.droppedAt, isNotNull);
      expect(controller.trip?.trip.droppedOff, 1);
      // The stop stays in front until the driver continues.
      expect(controller.currentStop?.key, thisalHome);
      expect(controller.currentStop?.done, isTrue);
      expect(controller.stopAfterCurrent?.key, lakeDrive);
    });

    test('two children at one gate are handed over one by one', () async {
      controller.continueToNext();
      expect(controller.currentStop?.key, lakeDrive);

      await controller.dropOff(
        1,
        const DropOffInput(receivedBy: 'Kamala Dissanayake'),
      );
      // Kavin is still on board: the home is not done yet.
      expect(controller.currentStop?.key, lakeDrive);
      expect(controller.currentStop?.done, isFalse);

      await controller.dropOff(
        2,
        const DropOffInput(receivedBy: 'Nadeesha Perera'),
      );
      expect(controller.currentStop?.done, isTrue);
      expect(controller.trip!.entry(1)!.receivedBy, 'Kamala Dissanayake');
      expect(controller.trip!.entry(2)!.receivedBy, 'Nadeesha Perera');
    });

    test('connection lost during a handover: nothing is recorded and the '
        'child stays on board', () async {
      api.offline('POST', '/api/driver/trips/2/students/3/drop-off');

      final result = await controller.dropOff(
        3,
        const DropOffInput(receivedBy: 'Chathura Gunawardena'),
      );

      expect(result.ok, isFalse);
      expect(result.error?.isConnectivity, isTrue);
      expect(controller.connectionLost, isTrue);
      expect(statusOf(3), AttendanceStatus.boarded);
      expect(controller.trip?.trip.droppedOff, 0);
    });

    test('"No one at home": the child stays on board with a flag, and the '
        'home is visited again after the others', () async {
      final result = await controller.handoverIssue(3);

      expect(result.ok, isTrue);
      expect(
        posts('/api/driver/trips/2/students/3/handover-issue'),
        hasLength(1),
      );
      final entry = controller.trip!.entry(3)!;
      expect(entry.isBoarded, isTrue);
      expect(entry.handoverIssue, isTrue);
      expect(controller.currentStop?.key, thisalHome);
      expect(controller.currentStop?.done, isFalse);

      // On to the last home ...
      controller.continueToNext();
      expect(controller.currentStop?.key, lakeDrive);
      const mother = DropOffInput(receivedBy: 'Nadeesha Perera');
      await controller.dropOff(1, mother);
      await controller.dropOff(2, mother);

      // ... and from there back to the home where nobody was in.
      expect(controller.targetStop?.key, thisalHome);
      expect(controller.stopAfterCurrent?.key, thisalHome);
      controller.continueToNext();
      expect(controller.currentStop?.key, thisalHome);

      // This time somebody is there; the flag is cleared.
      await controller.dropOff(
        3,
        const DropOffInput(receivedBy: 'Chathura Gunawardena'),
      );
      expect(controller.trip!.entry(3)!.handoverIssue, isFalse);
      expect(controller.trip?.nextStop, isNull);
      expect(controller.stopAfterCurrent, isNull);
    });
  });

  group('ending', () {
    test('refused while students are on board: the server says how many, '
        'and the trip goes on', () async {
      trips
        ..start(1)
        ..mark(1, 1, 'BOARDED')
        ..mark(1, 2, 'BOARDED')
        ..mark(1, 3, 'NO_SHOW')
        ..mark(1, 4, 'NO_SHOW');
      await controller.open(1);
      await settle();

      final result = await controller.complete();
      await settle();

      expect(result.ok, isFalse);
      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(
        result.error?.message,
        '2 students are still on board. Record every drop-off before '
        'ending the trip.',
      );
      expect(controller.trip?.trip.isRunning, isTrue);
      expect(sharing.tripId, 1);
    });

    test('refused while students are still waiting at their stops', () async {
      await openRunning(1);

      final result = await controller.complete();
      await settle();

      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(
        result.error?.message,
        '4 students have not been picked up. Mark them as boarded or not '
        'present before ending the trip.',
      );
      expect(controller.trip?.trip.isRunning, isTrue);
    });

    test('when everyone is accounted for the trip ends and the location '
        'is no longer shared', () async {
      await today.load();
      trips.start(1);
      for (final student in [1, 2, 3, 4]) {
        trips.mark(1, student, 'DROPPED_OFF');
      }
      await controller.open(1);
      await settle();
      expect(sharing.tripId, 1);
      expect(location.isListening, isTrue);

      final result = await controller.complete();
      await settle();

      expect(result.ok, isTrue);
      expect(posts('/api/driver/trips/1/complete'), hasLength(1));
      expect(controller.trip?.trip.isCompleted, isTrue);
      expect(controller.trip?.trip.completedAt, isNotNull);
      expect(controller.currentStop, isNull);
      expect(sharing.isActive, isFalse);
      expect(sharing.status, SharingStatus.off);
      expect(location.isListening, isFalse);
      expect(today.running, isNull);
      expect(today.trips.first.isCompleted, isTrue);
    });

    test('no connection: the trip is not ended, and it says so', () async {
      await openRunning(1);
      api.offline('POST', '/api/driver/trips/1/complete');

      final result = await controller.complete();

      expect(result.error?.isConnectivity, isTrue);
      expect(controller.connectionLost, isTrue);
      expect(controller.trip?.trip.isRunning, isTrue);
    });

    test('nothing can be done before a trip was opened', () async {
      final result = await controller.board(1);

      expect(result.ignored, isTrue);
      expect(api.calls, isEmpty);
    });
  });

  group('changes that come from the server', () {
    setUp(() => openRunning(1));

    test('ROSTER_CHANGED (a parent reported an absence): the trip is '
        'reloaded and the student leaves the route', () async {
      controller.focusStop(controller.trip!.stops[2]); // Thisal's stop
      expect(controller.currentStop?.key, nawalaRoad);
      trips.mark(1, 3, 'ABSENT');

      realtime.emitTrip(tripEvent('ROSTER_CHANGED', tripId: 1));
      await settle();

      expect(statusOf(3), AttendanceStatus.absent);
      expect(controller.trip?.trip.absent, 1);
      expect(controller.trip?.stops, hasLength(4));
      // The stop that was in front no longer exists.
      expect(controller.focusedStopKey, isNull);
      expect(controller.currentStop?.key, stationRoad);
      expect(controller.trip?.notTravelling.single.studentId, 3);
    });

    test('ARRIVAL_PROMPT: the stop the van reached comes to the front', () async {
      realtime.emitTrip(
        tripEvent(
          'ARRIVAL_PROMPT',
          tripId: 1,
          payload: [
            {
              'stopName': '15 Nawala Road, Nawala',
              'stopType': 'PICKUP',
              'studentIds': [3],
            },
          ],
        ),
      );

      expect(controller.arrivedStopKey, nawalaRoad);
      expect(controller.currentStop?.key, nawalaRoad);

      controller.continueToNext();
      expect(controller.arrivedStopKey, isNull);
    });

    test('the same prompt in the answer to a posted position: the phone '
        'is within 80 m of the stop', () async {
      location.emit(
        const LocationFix(point: GeoPoint(6.8965, 79.89), accuracy: 6),
      );
      await settle();
      await sharing.tick();

      expect(controller.arrivedStopKey, nawalaRoad);
      expect(controller.currentStop?.key, nawalaRoad);
    });

    test('a prompt for a stop that is already done does not pull the '
        'screen back', () async {
      await controller.board(1);
      await controller.board(2);
      controller.continueToNext();
      expect(controller.currentStop?.key, nawalaRoad);

      realtime.emitTrip(
        tripEvent(
          'ARRIVAL_PROMPT',
          tripId: 1,
          payload: [
            {
              'stopName': '42 Lake Drive, Rajagiriya',
              'stopType': 'PICKUP',
              'studentIds': [1, 2],
            },
          ],
        ),
      );

      expect(controller.arrivedStopKey, lakeDrive);
      expect(controller.currentStop?.key, nawalaRoad);
    });

    test('TRIP_STATUS: ended somewhere else, so this screen follows', () async {
      for (final student in [1, 2, 3, 4]) {
        trips.mark(1, student, 'DROPPED_OFF');
      }
      trips.complete(1);

      realtime.emitTrip(
        tripEvent(
          'TRIP_STATUS',
          tripId: 1,
          payload: (trips.detail(1)['trip'] as Map).cast<String, dynamic>(),
        ),
      );
      await settle();

      expect(controller.trip?.trip.isCompleted, isTrue);
      expect(sharing.isActive, isFalse);
    });

    test('SOS_RAISED or SOS_UPDATED: the trip is reloaded with its alert', () async {
      trips.raiseSos(1, 'BREAKDOWN');

      realtime.emitTrip(
        tripEvent('SOS_RAISED', tripId: 1, payload: trips.sos),
      );
      await settle();

      expect(controller.trip?.activeSos?.sosType, SosType.breakdown);
    });

    test('events without news do not reload: positions, and a status the '
        'screen already shows', () async {
      final loads = api.callsTo('GET', '/api/driver/trips/1').length;

      realtime
        ..emitTrip(locationEvent(tripId: 1))
        ..emitTrip(
          tripEvent(
            'TRIP_STATUS',
            tripId: 1,
            payload: (trips.detail(1)['trip'] as Map).cast<String, dynamic>(),
          ),
        );
      await settle();

      expect(api.callsTo('GET', '/api/driver/trips/1'), hasLength(loads));
    });

    test('the socket reconnected: whatever was missed is fetched', () async {
      trips.mark(1, 4, 'ABSENT');

      realtime.emitReconnected();
      await settle();

      expect(statusOf(4), AttendanceStatus.absent);
    });

    test('the server refuses a position because the trip is over (409): '
        'sharing stops and the trip is reloaded', () async {
      for (final student in [1, 2, 3, 4]) {
        trips.mark(1, student, 'DROPPED_OFF');
      }
      trips.complete(1);

      await sharing.tick();
      await settle();

      expect(sharing.isActive, isFalse);
      expect(controller.trip?.trip.isCompleted, isTrue);
    });
  });

  group('the demo drive', () {
    test('the simulated van is sent to the stop the driver heads for, '
        'along the roads the server planned to it', () async {
      await openRunning(1);
      final stops = controller.trip!.stops;

      final first = sharing.simulationLeg!.call()!;
      expect(first.stop, const GeoPoint(6.8905, 79.9022));
      // The roads from the driver's start point to the first home.
      expect(first.road, stops[0].road);
      expect(first.road.length, greaterThan(20));
      expect(
        first.road.first.distanceTo(controller.trip!.startPoint!),
        lessThan(200),
      );

      await controller.board(4);
      // The first stop is finished: on to the next one, on its own roads.
      final second = sharing.simulationLeg!.call()!;
      expect(second.stop, const GeoPoint(6.908, 79.8975));
      expect(second.road, stops[1].road);
    });

    test('a stop that came without a road: straight from the stop before', () async {
      // The server sends a path with every stop; the demo drive must not
      // break when one is missing.
      final plain = fixtureMap('driver_trip_morning');
      for (final stop in plain['stops'] as List) {
        (stop as Map).remove('path');
      }
      api.reply('GET', '/api/driver/trips/1', plain);
      await controller.open(1);
      final trip = controller.trip!;

      // The first leg starts where the driver sets off.
      expect(sharing.simulationLeg!.call()!.road, [
        trip.startPoint,
        trip.stops[0].point,
      ]);

      controller.focusStop(trip.stops[1]);
      expect(sharing.simulationLeg!.call()!.road, [
        trip.stops[0].point,
        trip.stops[1].point,
      ]);
    });

    test('with every stop done there is nowhere to drive', () async {
      trips.start(1);
      for (final student in [1, 2, 3, 4]) {
        trips.mark(1, student, 'DROPPED_OFF');
      }
      await controller.open(1);
      await settle();

      expect(controller.currentStop, isNull);
      expect(sharing.simulationLeg?.call(), isNull);
    });
  });

  test('after dispose the controller no longer listens to anything', () async {
    final tripsApi = DriverTripsApi(api.client);
    final ownSharing = TripLocationController(
      api: tripsApi,
      location: location,
    );
    final own = ActiveTripController(
      api: tripsApi,
      realtime: realtime,
      sharing: ownSharing,
      today: today,
    );
    await own.open(1);
    expect(realtime.subscribedTrips, {1});

    own.dispose();

    expect(realtime.subscribedTrips, isEmpty);
    expect(ownSharing.onPrompts, isNull);
    expect(ownSharing.simulationLeg, isNull);
    ownSharing.dispose();
    // A captured answer is still parsed fine afterwards (no late error).
    expect(TripDetail.fromJson(fixtureMap('driver_trip_morning')).id, 1);
  });
}
