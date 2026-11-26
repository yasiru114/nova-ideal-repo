import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/driver_earnings_controller.dart';
import 'package:novasys_mobile/controllers/driver_leave_controller.dart';
import 'package:novasys_mobile/controllers/driver_nav_controller.dart';
import 'package:novasys_mobile/controllers/driver_ratings_controller.dart';
import 'package:novasys_mobile/controllers/driver_requests_controller.dart';
import 'package:novasys_mobile/controllers/driver_students_controller.dart';
import 'package:novasys_mobile/controllers/driver_today_controller.dart';
import 'package:novasys_mobile/controllers/support_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/leave_request.dart';
import 'package:novasys_mobile/models/trip_detail.dart';
import 'package:novasys_mobile/services/driver_earnings_api.dart';
import 'package:novasys_mobile/services/driver_profile_api.dart';
import 'package:novasys_mobile/services/driver_requests_api.dart';
import 'package:novasys_mobile/services/driver_trips_api.dart';
import 'package:novasys_mobile/services/support_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';

void main() {
  // 06:00 in Colombo on the day of the captured trips.
  final sixInTheMorning = DateTime.utc(2026, 11, 25, 0, 30);

  group('DriverRequestsController (seat requests from parents)', () {
    late FakeApi api;
    late DriverRequestsController controller;

    setUp(() async {
      api = FakeApi()..fixture('GET', '/api/driver/requests', 'driver_requests');
      controller = DriverRequestsController(DriverRequestsApi(api.client));
      await controller.load();
    });

    test('the seats and the request waiting for an answer', () {
      expect(controller.seats.capacity, 14);
      expect(controller.seats.left(TripType.morning), 10);
      expect(controller.pendingCount, 1);
      expect(controller.pending.single.studentName, 'Amaya Silva');
      expect(controller.decided, isEmpty);
    });

    test('approving gives the seat, then reloads the seat usage', () async {
      api.fixture(
        'POST',
        '/api/driver/requests/1/approve',
        'live_request_approved',
      );
      // After the approval the server counts one more seat.
      final after = fixtureWith('driver_requests', {
        'seats': {'morningUsed': 5, 'afternoonUsed': 4},
        'requests': [
          {...fixtureMap('live_request_approved'), 'id': 1},
        ],
      });

      final loadsBefore = api.callsTo('GET', '/api/driver/requests').length;
      api.reply('GET', '/api/driver/requests', after);
      final result = await controller.approve(1, note: ' Welcome aboard ');

      expect(result.ok, isTrue);
      expect(result.value?.status, RequestStatus.approved);
      expect(api.callsTo('POST', '/api/driver/requests/1/approve').single.json, {
        'note': 'Welcome aboard',
      });
      expect(
        api.callsTo('GET', '/api/driver/requests').length,
        loadsBefore + 1,
      );
      expect(controller.pendingCount, 0);
      expect(controller.decided.single.status, RequestStatus.approved);
      expect(controller.seats.left(TripType.morning), 9);
      expect(controller.decidingId, isNull);
      expect(controller.busy, isFalse);
    });

    test('approving without a note sends an empty body', () async {
      api.fixture(
        'POST',
        '/api/driver/requests/1/approve',
        'live_request_approved',
      );

      await controller.approve(1);

      expect(
        api.callsTo('POST', '/api/driver/requests/1/approve').single.json,
        isEmpty,
      );
    });

    test('the bus is full: the server refuses (409), its message is '
        'returned and the list is reloaded', () async {
      final refusal = fixtureMap('live_error_bus_full');
      api.reply(
        'POST',
        '/api/driver/requests/1/approve',
        refusal,
        status: 409,
      );
      // What is true now: the van filled up meanwhile.
      api.reply(
        'GET',
        '/api/driver/requests',
        fixtureWith('driver_requests', {
          'seats': {'morningUsed': 14, 'afternoonUsed': 14},
        }),
      );

      final result = await controller.approve(1);

      expect(result.ok, isFalse);
      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(
        result.error?.message,
        "No seats are left on the morning trip of Live Test Driver's "
        'vehicle.',
      );
      // The request is still waiting, and the seat bars now show why.
      expect(controller.pendingCount, 1);
      expect(controller.seats.left(TripType.morning), 0);
      expect(controller.seats.hasRoomFor(TripPlan.both), isFalse);
      expect(controller.decidingId, isNull);
    });

    test('declining sends the reason and moves the request to "answered"', () async {
      final declined = {...fixtureMap('live_request_rejected'), 'id': 1};
      api
        ..reply('POST', '/api/driver/requests/1/reject', declined)
        // The list as the server has it afterwards.
        ..reply(
          'GET',
          '/api/driver/requests',
          fixtureWith('driver_requests', {
            'requests': [declined],
          }),
        );

      final result = await controller.decline(
        1,
        note: 'The van is full this term.',
      );

      expect(result.ok, isTrue);
      expect(api.callsTo('POST', '/api/driver/requests/1/reject').single.json, {
        'note': 'The van is full this term.',
      });
      expect(controller.pendingCount, 0);
      expect(controller.decided.single.status, RequestStatus.rejected);
      expect(controller.decided.single.decisionNote, 'The van is full this term.');
    });

    test('no connection: the request stays as it was', () async {
      api.offline('POST', '/api/driver/requests/1/approve');

      final result = await controller.approve(1);

      expect(result.error?.isConnectivity, isTrue);
      expect(controller.pendingCount, 1);
    });

    test('a double tap decides once; the card being decided is known', () async {
      api.fixture(
        'POST',
        '/api/driver/requests/1/approve',
        'live_request_approved',
      );
      final gate = api.hold('POST', '/api/driver/requests/1/approve');

      final first = controller.approve(1);
      expect(controller.decidingId, 1);
      final second = await controller.approve(1);
      gate.complete();
      await first;

      expect(second.ignored, isTrue);
      expect(api.callsTo('POST', '/api/driver/requests/1/approve'), hasLength(1));
    });

    test('no requests yet', () async {
      api.reply('GET', '/api/driver/requests', {
        'seats': {'capacity': 0, 'morningUsed': 0, 'afternoonUsed': 0},
        'requests': <Object>[],
      });

      await controller.load();

      expect(controller.loaded, isTrue);
      expect(controller.requests, isEmpty);
      expect(controller.seats.capacity, 0);
    });
  });

  group('DriverTodayController (today\'s trips)', () {
    late FakeApi api;
    late FakeTrips trips;
    late FakeClock clock;
    late DriverTodayController controller;

    setUp(() {
      api = FakeApi();
      trips = FakeTrips()..install(api);
      clock = FakeClock(sixInTheMorning);
      controller = DriverTodayController(
        api: DriverTripsApi(api.client),
        clock: clock.call,
      );
    });

    test('the morning trip, then the afternoon trip, with their students', () async {
      await controller.load();

      expect(controller.today, const Day(2026, 11, 25));
      expect(controller.trips.map((trip) => trip.tripType), [
        TripType.morning,
        TripType.afternoon,
      ]);
      expect(controller.details.keys, {1, 2});
      expect(controller.details[1]?.roster, hasLength(4));
      expect(controller.rosterError, isNull);
      expect(controller.running, isNull);
      expect(controller.absentees, isEmpty);
    });

    test('"Starts in 15 min" follows the clock, in Colombo time', () async {
      await controller.load();
      final morning = controller.trips.first;

      // 06:15 in Colombo is 00:45 UTC.
      expect(controller.startOf(morning), DateTime.utc(2026, 11, 25, 0, 45));
      expect(controller.minutesUntil(morning), 15);

      clock.advance(const Duration(minutes: 20));
      expect(controller.minutesUntil(morning), -5);
      expect(controller.minutesUntil(controller.trips.last), 430);
    });

    test('a student reported absent for both trips is listed once', () async {
      trips
        ..mark(1, 3, 'ABSENT')
        ..mark(2, 3, 'ABSENT')
        ..mark(1, 4, 'ABSENT');

      await controller.load();

      // In the order of the morning trip's list of students.
      final absentees = controller.absentees;
      expect(absentees.map((absent) => absent.entry.studentName), [
        'Hiruni Bandara',
        'Thisal Gunawardena',
      ]);
      expect(absentees.first.trips, [TripType.morning]);
      expect(absentees.last.trips, [TripType.morning, TripType.afternoon]);
      expect(controller.trips.first.absent, 2);
    });

    test('the trip in progress is found', () async {
      trips.start(2);

      await controller.load();

      expect(controller.running?.id, 2);
    });

    test('no trips today (a weekend or a holiday)', () async {
      api.reply('GET', '/api/driver/trips/today', <Object>[]);

      await controller.load();

      expect(controller.loaded, isTrue);
      expect(controller.trips, isEmpty);
      expect(controller.absentees, isEmpty);
    });

    test('a trip\'s students cannot be loaded: the cards still show', () async {
      api.fail('GET', '/api/driver/trips/2', 500, 'Internal Server Error');

      await controller.load();

      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.trips, hasLength(2));
      expect(controller.details.keys, {1});
      expect(controller.rosterError?.kind, ApiErrorKind.server);
    });

    test('the trips cannot be loaded at all', () async {
      api.offline('GET', '/api/driver/trips/today');

      await controller.load();

      expect(controller.loaded, isFalse);
      expect(controller.error?.kind, ApiErrorKind.noConnection);
    });

    test('a quiet refresh that fails keeps the trips on screen', () async {
      await controller.load();
      api.offline('GET', '/api/driver/trips/today');

      await controller.refresh();

      expect(controller.trips, hasLength(2));
      expect(controller.error, isNull);
    });

    test('a trip changed on another screen is taken over at once', () async {
      await controller.load();
      trips
        ..start(1)
        ..mark(1, 1, 'BOARDED');
      var notified = 0;
      controller.addListener(() => notified++);

      controller.applyDetail(TripDetail.fromJson(trips.detail(1)));

      expect(controller.running?.id, 1);
      expect(controller.trips.first.boarded, 1);
      expect(controller.details[1]?.entry(1)?.isBoarded, isTrue);
      expect(notified, 1);
      // No request was needed for it.
      expect(api.callsTo('GET', '/api/driver/trips/today'), hasLength(1));
    });
  });

  group('DriverStudentsController (my students, my route)', () {
    test('the students and both planned routes', () async {
      final api = FakeApi()
        ..fixture('GET', '/api/driver/students', 'driver_students')
        ..fixture('GET', '/api/driver/routes', 'driver_routes');
      final controller = DriverStudentsController(
        DriverRequestsApi(api.client),
      );

      await controller.load();

      expect(controller.students, hasLength(4));
      // The start, four students and two schools.
      expect(controller.routeFor(TripType.morning)?.stops, hasLength(7));
      expect(controller.routeFor(TripType.morning)?.totalDistanceKm, 16.0);
      expect(controller.routeFor(TripType.afternoon)?.totalDistanceKm, 14.77);
    });

    test('a new driver has no students and no route', () async {
      final api = FakeApi()
        ..reply('GET', '/api/driver/students', <Object>[])
        ..reply('GET', '/api/driver/routes', <Object>[]);
      final controller = DriverStudentsController(
        DriverRequestsApi(api.client),
      );

      await controller.load();

      expect(controller.loaded, isTrue);
      expect(controller.students, isEmpty);
      expect(controller.routeFor(TripType.morning), isNull);
    });
  });

  group('DriverRatingsController', () {
    test('the reviews and how many gave each number of stars', () async {
      final api = FakeApi()
        ..fixture('GET', '/api/driver/ratings', 'driver_ratings');
      final controller = DriverRatingsController(DriverProfileApi(api.client));

      await controller.load();

      expect(controller.reviews, hasLength(3));
      expect(controller.starCounts, {5: 2, 4: 1, 3: 0, 2: 0, 1: 0});
      // From five stars down to one.
      expect(controller.starCounts.keys, [5, 4, 3, 2, 1]);
    });
  });

  group('DriverEarningsController (the Payments tab)', () {
    late FakeApi api;
    late FakeClock clock;
    late DriverEarningsController controller;

    /// The month asked for in each request so far.
    List<String?> monthsAsked() => [
      for (final call in api.callsTo('GET', '/api/driver/earnings'))
        call.query['month'],
    ];

    setUp(() {
      api = FakeApi()
        ..handle('GET', '/api/driver/earnings', (call) {
          // Like the server: the figures of the month that was asked for.
          final month = call.query['month'];
          return FakeReply.ok(
            month == '2026-11'
                ? fixtureMap('driver_earnings')
                : fixtureWith('driver_earnings', {
                    'month': month,
                    'lines': <Object>[],
                    'dueCount': 0,
                    'outstanding': 0,
                  }),
          );
        });
      clock = FakeClock(sixInTheMorning);
      controller = DriverEarningsController(
        api: DriverEarningsApi(api.client),
        clock: clock.call,
      );
    });

    test('this month, in Colombo time, is shown first', () async {
      expect(controller.currentMonth, const Month(2026, 11));
      expect(controller.month, const Month(2026, 11));
      expect(controller.earnings, isNull);

      await controller.load();

      expect(monthsAsked(), ['2026-11']);
      expect(controller.earnings?.lines, hasLength(4));
      expect(controller.earnings?.unpaidCount, 4);
      expect(controller.thisMonth, same(controller.earnings));
    });

    test('the month changes at midnight in Colombo, not in UTC', () {
      // 30 November 20:00 UTC is already 1 December 01:30 in Colombo.
      clock.now = DateTime.utc(2026, 11, 30, 20);
      expect(controller.currentMonth, const Month(2026, 12));
      expect(controller.today, const Day(2026, 12, 1));
    });

    test('the switcher goes back, and forward only up to this month', () async {
      await controller.load();
      expect(controller.canGoNext, isFalse);

      await controller.nextMonth();
      expect(controller.month, const Month(2026, 11));
      expect(monthsAsked(), ['2026-11']);

      await controller.previousMonth();
      expect(controller.month, const Month(2026, 10));
      expect(controller.earnings?.month, '2026-10');
      expect(controller.earnings?.lines, isEmpty);
      expect(controller.canGoNext, isTrue);
      // This month's figures are kept for the counter on Today.
      expect(controller.thisMonth?.unpaidCount, 4);

      await controller.nextMonth();
      expect(controller.month, const Month(2026, 11));
      expect(controller.earnings?.lines, hasLength(4));
      // A month seen before is shown at once and refreshed quietly.
      expect(monthsAsked(), ['2026-11', '2026-10', '2026-11']);
    });

    test('January follows December of the year before', () async {
      clock.now = DateTime.utc(2027, 1, 10);

      await controller.previousMonth();

      expect(controller.month, const Month(2026, 12));
      expect(monthsAsked(), ['2026-12']);
    });

    test('a month that cannot be loaded shows the error; going back to a '
        'month seen before shows that month again', () async {
      await controller.load();
      api.offline('GET', '/api/driver/earnings');

      await controller.previousMonth();
      expect(controller.loaded, isFalse);
      expect(controller.error?.isConnectivity, isTrue);
      expect(controller.earnings, isNull);

      // Still offline: November was loaded before and must show.
      await controller.nextMonth();
      expect(controller.month, const Month(2026, 11));
      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.earnings?.lines, hasLength(4));
    });

    test('the counter on Today is loaded without changing the month on '
        'screen', () async {
      await controller.load();
      await controller.previousMonth();

      await controller.loadThisMonth();

      expect(controller.month, const Month(2026, 10));
      expect(controller.thisMonth?.unpaidCount, 4);
    });

    test('the counter cannot be loaded: nothing breaks, the tab loads later', () async {
      api.offline('GET', '/api/driver/earnings');

      await controller.loadThisMonth();

      expect(controller.thisMonth, isNull);
      expect(controller.loaded, isFalse);
      expect(controller.error, isNull);
    });
  });

  group('DriverLeaveController ("I can\'t drive")', () {
    late FakeApi api;
    late SupportController support;
    late DriverLeaveController controller;

    // The number of the ticket the live test created ("S-4"); it is a
    // new one in every capture.
    final ticketRef = fixtureMap('live_leave_ticket')['ref'] as String;

    setUp(() {
      api = FakeApi()
        ..reply('GET', '/api/support/tickets', <Object>[])
        ..fixture('POST', '/api/support/tickets', 'live_leave_ticket');
      support = SupportController(SupportApi(api.client));
      controller = DriverLeaveController(
        support: support,
        clock: () => sixInTheMorning,
      );
    });

    test('the days that can be chosen: from today to about three months '
        'ahead', () {
      expect(controller.today, const Day(2026, 11, 25));
      expect(controller.lastDay, const Day(2027, 2, 23));
    });

    test('the dates are checked before anything is sent', () {
      const today = Day(2026, 11, 25);
      expect(
        controller.validate(from: null, to: null),
        'Choose the first day you cannot drive',
      );
      expect(
        controller.validate(from: today, to: null),
        'Choose the last day you cannot drive',
      );
      expect(
        controller.validate(from: const Day(2026, 11, 24), to: today),
        'The first day cannot be in the past',
      );
      expect(
        controller.validate(
          from: const Day(2026, 11, 28),
          to: const Day(2026, 11, 27),
        ),
        'The last day cannot be before the first day',
      );
      // Today, and a single day, are fine.
      expect(controller.validate(from: today, to: today), isNull);
      expect(
        controller.validate(
          from: const Day(2026, 11, 28),
          to: const Day(2026, 11, 29),
        ),
        isNull,
      );
    });

    test('sending creates a DRIVER_LEAVE ticket with the two dates', () async {
      final result = await controller.send(
        const LeaveRequestInput(
          reason: LeaveReason.plannedLeave,
          from: Day(2026, 11, 28),
          to: Day(2026, 11, 29),
          trips: TripPlan.morning,
          note: 'Family wedding',
        ),
      );

      expect(result.ok, isTrue);
      expect(result.value?.ref, ticketRef);
      expect(api.callsTo('POST', '/api/support/tickets').single.json, {
        'kind': 'SERVICE_REQUEST',
        'requestType': 'DRIVER_LEAVE',
        'subject': 'Planned leave',
        'message':
            'Reason: Planned leave\nTrips: Morning only\nNote: Family wedding',
        'dateFrom': '2026-11-28',
        'dateTo': '2026-11-29',
      });
      // The request is in the shared ticket list, so Help shows it too.
      expect(support.tickets.single.ref, ticketRef);
      expect(controller.requests.single.ref, ticketRef);
      expect(controller.byRef(ticketRef)?.status, TicketStatus.open);
      expect(controller.byRef('S-404'), isNull);
    });

    test('only leave requests are listed, not other tickets', () async {
      api.reply('GET', '/api/support/tickets', [
        fixtureMap('live_leave_ticket'),
        ...fixtureList('tickets'),
      ]);

      await support.load();

      expect(support.tickets.length, greaterThan(1));
      expect(controller.requests.map((ticket) => ticket.ref), [ticketRef]);
    });

    test('the request cannot be sent: the reason comes back, nothing is '
        'listed', () async {
      api.fail(
        'POST',
        '/api/support/tickets',
        400,
        'The last day cannot be before the first day.',
      );

      final result = await controller.send(
        const LeaveRequestInput(
          reason: LeaveReason.sick,
          from: Day(2026, 11, 28),
          to: Day(2026, 11, 28),
        ),
      );

      expect(result.ok, isFalse);
      expect(
        result.error?.message,
        'The last day cannot be before the first day.',
      );
      expect(controller.requests, isEmpty);
      expect(controller.busy, isFalse);
    });

    test('no connection while sending', () async {
      api.offline('POST', '/api/support/tickets');

      final result = await controller.send(
        const LeaveRequestInput(
          reason: LeaveReason.breakdown,
          from: Day(2026, 11, 28),
          to: Day(2026, 11, 28),
        ),
      );

      expect(result.error?.isConnectivity, isTrue);
    });
  });

  group('DriverNavController (the four tabs)', () {
    test('switching tab notifies once; the same tab again does not', () {
      final nav = DriverNavController();
      var notified = 0;
      nav.addListener(() => notified++);

      expect(nav.tab, DriverTab.today);
      nav.goTo(DriverTab.payments);
      nav.goTo(DriverTab.payments);

      expect(nav.tab, DriverTab.payments);
      expect(notified, 1);
    });
  });
}
