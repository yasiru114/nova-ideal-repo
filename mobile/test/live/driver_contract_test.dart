// The DRIVER side against the REAL backend: the app's own ApiClient and
// API classes call a running server and every answer is parsed into the
// app's models. Skipped unless NOVASYS_LIVE is 1 (see test/support/live.dart).
//
// Rules this file follows, because the backend is shared:
//  * the demo drivers are only read from, never written to;
//  * everything that writes is done by a driver and a parent registered a
//    moment ago with random phone numbers;
//  * the administrator signs in for one thing only: approving the driver
//    account this test registered.
//
// With NOVASYS_CAPTURE=1 the answers to the write requests are also saved
// into test/fixtures (names starting with `live_`), which is where the
// unit tests get a started trip, the directions to a stop and so on from.
//
// The roads come from the server's routing service. When that cannot be
// reached the server answers with straight lines (`roadBased: false`);
// the checks here hold for both, and a capture insists on real roads.
//
// Like the parent contract test, this file must not initialise the
// widget-test binding (it blocks real HTTP), so it uses plain test().
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/alert_links.dart';
import 'package:novasys_mobile/controllers/document_rules.dart';
import 'package:novasys_mobile/controllers/driver_profile_controller.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/models/assignment.dart';
import 'package:novasys_mobile/models/directions.dart';
import 'package:novasys_mobile/models/driver.dart';
import 'package:novasys_mobile/models/driver_document.dart';
import 'package:novasys_mobile/models/driver_profile.dart';
import 'package:novasys_mobile/models/driver_requests.dart';
import 'package:novasys_mobile/models/driver_route.dart';
import 'package:novasys_mobile/models/earnings.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/models/leave_request.dart';
import 'package:novasys_mobile/models/road_path.dart';
import 'package:novasys_mobile/models/school.dart';
import 'package:novasys_mobile/models/sos.dart';
import 'package:novasys_mobile/models/student.dart';
import 'package:novasys_mobile/models/support.dart';
import 'package:novasys_mobile/models/tracking.dart';
import 'package:novasys_mobile/models/transport_request.dart';
import 'package:novasys_mobile/models/trip_detail.dart';
import 'package:novasys_mobile/models/trip_phase.dart';
import 'package:novasys_mobile/models/user.dart';
import 'package:novasys_mobile/services/api_client.dart';
import 'package:novasys_mobile/services/auth_api.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/driver_earnings_api.dart';
import 'package:novasys_mobile/services/driver_profile_api.dart';
import 'package:novasys_mobile/services/driver_requests_api.dart';
import 'package:novasys_mobile/services/driver_sos_api.dart';
import 'package:novasys_mobile/services/driver_trips_api.dart';
import 'package:novasys_mobile/services/drivers_api.dart';
import 'package:novasys_mobile/services/notifications_api.dart';
import 'package:novasys_mobile/services/realtime_service.dart';
import 'package:novasys_mobile/services/requests_api.dart';
import 'package:novasys_mobile/services/students_api.dart';
import 'package:novasys_mobile/services/support_api.dart';
import 'package:novasys_mobile/services/tracking_api.dart';

import '../support/live.dart';

const String demoDriverPassword = 'Driver@123';

/// The demo drivers and the state each one is in.
const String verifiedDriver = '+94712345001';
const String underReviewDriver = '+94712345003';
const String suspendedDriver = '+94712345005';
const String noDocumentsDriver = '+94712345006';

/// The smallest real picture files (the PDF is in test/support/live.dart).
/// The server checks that the bytes are what the content type says.
List<int> pngBytes() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAC'
  'hwGA60e6kgAAAABJRU5ErkJggg==',
);

List<int> jpegBytes() => base64Decode(
  '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAAMCAgICAgMCAgIDAwMDBAYEBAQEBAgGBgUG'
  'CQgKCgkICQkKDA8MCgsOCwkJDRENDg8QEBEQCgwSExIQEw8QEBD/yQALCAABAAEBAREA'
  '/8wABgAQEAX/2gAIAQEAAD8A0s8g/9k=',
);

/// A road starts and ends on the street nearest to a place, which may be
/// this many metres from the place itself.
const double nearTheRoad = 600;

/// Checks the drive to one stop (docs/CLIENT_GUIDE.md, section 5a): its
/// distance, its minutes and a decodable road that leads from [from],
/// the stop before, to [to].
void expectLeg(
  String at, {
  required List<GeoPoint> road,
  required GeoPoint from,
  required GeoPoint to,
  required double? km,
  required int? minutes,
  required bool roadBased,
}) {
  expect(km, isNotNull, reason: '$at: the distance');
  expect(minutes, isNotNull, reason: '$at: the minutes');
  // Two students at one gate: nothing to drive, so no line to draw.
  if (km == 0) return;
  expect(road.length, greaterThanOrEqualTo(2), reason: '$at: its path');
  expect(road.first.distanceTo(from), lessThan(nearTheRoad), reason: at);
  expect(road.last.distanceTo(to), lessThan(nearTheRoad), reason: at);
  if (roadBased) {
    // The drawn line is as long as the distance the server gives.
    expect(
      RoadPath.lengthOf(road) / 1000,
      closeTo(km!, 0.03 + km * 0.03),
      reason: '$at: the length of its path',
    );
  }
}

/// Checks the road data of a trip: every stop where children get on comes
/// before every stop where they get off, each stop has its leg, and the
/// legs add up to the totals.
void expectRoadPlan(TripDetail trip) {
  final type = trip.trip.tripType;
  final phases = [for (final stop in trip.stops) trip.phaseOf(stop)];
  expect(
    phases,
    [
      ...phases.where((phase) => phase == TripPhase.collecting),
      ...phases.where((phase) => phase == TripPhase.delivering),
    ],
    reason: '$type: first every stop of part 1, then every stop of part 2',
  );
  expect(trip.startPoint, isNotNull, reason: '$type: the start point');
  var from = trip.startPoint!;
  var km = 0.0;
  var minutes = 0;
  for (final stop in trip.stops) {
    expectLeg(
      '$type stop ${stop.order} (${stop.name})',
      road: stop.road,
      from: from,
      to: stop.point!,
      km: stop.distanceFromPreviousKm,
      minutes: stop.minutesFromPrevious,
      roadBased: trip.roadBased,
    );
    km += stop.distanceFromPreviousKm!;
    minutes += stop.minutesFromPrevious!;
    from = stop.point!;
  }
  // Every figure is rounded to 10 metres.
  expect(trip.totalDistanceKm, closeTo(km, 0.011 * (trip.stops.length + 1)));
  // The estimate adds the time spent standing at the stops.
  expect(trip.estimatedMinutes, greaterThanOrEqualTo(minutes));
}

/// The same for a stored route, which begins with the start point and
/// lists one stop for each student.
void expectRoadRoute(DriverRoute route) {
  final type = route.tripType;
  expect(route.stops.first.isStart, isTrue, reason: '$type: the start');
  final stops = route.stops.skip(1).toList();
  final phases = [for (final stop in stops) route.phaseOf(stop)];
  expect(
    phases,
    [
      ...phases.where((phase) => phase == TripPhase.collecting),
      ...phases.where((phase) => phase == TripPhase.delivering),
    ],
    reason: '$type: first every stop of part 1, then every stop of part 2',
  );
  var from = route.stops.first.point!;
  var km = 0.0;
  var minutes = 0;
  for (final stop in stops) {
    expectLeg(
      '$type route stop ${stop.stopOrder} (${stop.name})',
      road: stop.road,
      from: from,
      to: stop.point!,
      km: stop.distanceFromPreviousKm,
      minutes: stop.minutesFromPrevious,
      roadBased: route.roadBased,
    );
    km += stop.distanceFromPreviousKm!;
    minutes += stop.minutesFromPrevious!;
    from = stop.point!;
  }
  expect(route.totalDistanceKm, closeTo(km, 0.011 * (stops.length + 1)));
  expect(route.estimatedMinutes, greaterThanOrEqualTo(minutes));
}

/// Checks that [directions] lead from [from] to [target]: a road between
/// the two, and steps from setting off to arriving that add up to it.
void expectDirectionsTo(
  Directions directions, {
  required Stop target,
  required GeoPoint from,
}) {
  expect(directions.target?.key, target.key);
  expect(directions.target?.stopType, target.stopType);
  expect(directions.summary, isNotEmpty);
  expect(directions.distanceMeters, isNotNull);
  expect(directions.minutes, isNotNull);

  final road = directions.road;
  expect(road.length, greaterThanOrEqualTo(2), reason: 'the path');
  expect(road.first.distanceTo(from), lessThan(nearTheRoad));
  expect(road.last.distanceTo(target.point!), lessThan(nearTheRoad));

  final steps = directions.steps;
  expect(steps.length, greaterThanOrEqualTo(2));
  expect(steps.first.isDeparture, isTrue, reason: 'the first step sets off');
  expect(steps.first.instruction, startsWith('Head '));
  expect(steps.last.isArrival, isTrue, reason: 'the last step arrives');
  var meters = 0.0;
  for (final step in steps) {
    expect(step.instruction, isNotEmpty);
    expect(step.maneuver, isNotEmpty);
    expect(step.distanceMeters, isNotNull, reason: step.instruction);
    expect(step.point, isNotNull, reason: step.instruction);
    meters += step.distanceMeters!;
  }
  // Each step is rounded to a metre, so the sum may be a little off.
  expect(meters, closeTo(directions.distanceMeters!, steps.length + 2.0));
  if (directions.roadBased) {
    final whole = directions.distanceMeters!;
    expect(
      RoadPath.lengthOf(road),
      closeTo(whole, math.max(30, whole * 0.03)),
    );
  }
}

/// The stage the driver shell would show for the account behind [client].
Future<DriverStage?> stageOf(ApiClient client) async {
  final controller = DriverProfileController(
    api: DriverProfileApi(client),
    common: CommonApi(client),
  );
  await controller.load();
  final stage = controller.stage;
  controller.dispose();
  return stage;
}

void main() {
  final skip = skipUnlessLive;

  group('demo driver, verified (read only)', skip: skip, () {
    late ApiClient client;
    late AuthSession session;

    setUpAll(() async {
      (client, session) = await signIn(verifiedDriver, demoDriverPassword);
    });

    tearDownAll(() => client.close());

    test('POST /api/auth/login: a token and the driver account', () {
      expect(session.token, isNotEmpty);
      expect(session.user.role, UserRole.driver);
      expect(session.user.phone, verifiedDriver);
      expect(session.user.driverId, isNotNull);
      expect(session.user.verificationStatus, VerificationStatus.approved);
      expect(session.user.suspended, isFalse);
    });

    test('GET /api/driver/profile: verified and set up, so the tabs', () async {
      final profile = await DriverProfileApi(client).profile();
      expect(profile.id, session.user.driverId);
      expect(profile.fullName, isNotEmpty);
      expect(profile.verificationStatus, VerificationStatus.approved);
      expect(profile.suspended, isFalse);
      expect(profile.profileComplete, isTrue);
      expect(profile.vehicle, isNotNull);
      expect(profile.vehicle!.registrationNo, isNotEmpty);
      expect(profile.vehicle!.capacity, greaterThan(0));
      expect(profile.pricePerKm, greaterThan(0));
      expect(profile.schools, isNotEmpty);
      expect(profile.homePoint, isNotNull);
      expect(await stageOf(client), DriverStage.active);
      await expectNothingLost(
        client,
        '/api/driver/profile',
        (json) => DriverProfile.fromJson(json).toJson(),
      );
    });

    test('GET /api/driver/documents: one slot per kind of document', () async {
      final slots = await DriverProfileApi(client).documents();
      expect(slots, isNotEmpty);
      for (final slot in slots) {
        expect(slot.docType, isNotNull, reason: 'a type the app knows');
        expect(slot.label, isNotEmpty);
        final document = slot.document;
        if (document != null) {
          expect(document.id, greaterThan(0));
          expect(document.status, isNotNull, reason: 'a status the app knows');
          expect(document.fileName, isNotEmpty);
        }
      }
      expect(slots.where((slot) => slot.required), isNotEmpty);
      await expectNothingLost(
        client,
        '/api/driver/documents',
        (json) => DocumentSlot.fromJson(json).toJson(),
      );
    });

    test('GET /api/driver/requests: the seats and the requests', () async {
      final result = await DriverRequestsApi(client).requests();
      expect(result.seats.capacity, greaterThan(0));
      expect(result.seats.morningUsed, greaterThanOrEqualTo(0));
      expect(result.seats.afternoonUsed, greaterThanOrEqualTo(0));
      for (final request in result.requests) {
        expect(request.id, greaterThan(0));
        expect(request.status, isNotNull, reason: 'a status the app knows');
        expect(request.plan, isNotNull);
        expect(request.studentName, isNotEmpty);
      }
      await expectNothingLost(
        client,
        '/api/driver/requests',
        (json) => DriverRequests.fromJson(json).toJson(),
      );
    });

    test('GET /api/driver/students and /api/driver/routes', () async {
      final api = DriverRequestsApi(client);
      final students = await api.students();
      expect(students, isNotEmpty);
      for (final student in students) {
        expect(student.studentId, isNotNull);
        expect(student.studentName, isNotEmpty);
        expect(student.plan, isNotNull, reason: 'a plan the app knows');
        expect(student.monthlyFee, greaterThan(0));
        expect(student.parentPhone, isNotEmpty);
      }
      await expectNothingLost(
        client,
        '/api/driver/students',
        (json) => Assignment.fromJson(json).toJson(),
      );

      final routes = await api.routes();
      expect(routes, isNotEmpty);
      for (final route in routes) {
        expect(route.tripType, isNotNull, reason: 'a trip type the app knows');
        expect(route.stops, isNotEmpty);
        for (final stop in route.stops) {
          expect(stop.stopType, isNotNull, reason: 'a stop type the app knows');
          expect(stop.point, isNotNull, reason: stop.name);
        }
        expectRoadRoute(route);
      }
      await expectNothingLost(
        client,
        '/api/driver/routes',
        (json) => DriverRoute.fromJson(json).toJson(),
      );
    });

    test('GET /api/driver/trips/today: morning before afternoon, and each '
        'trip in detail', () async {
      final api = DriverTripsApi(client);
      final today = await api.today();
      expect(today, isNotEmpty);
      expect(
        [for (final trip in today) trip.tripType],
        [
          for (final type in TripType.values)
            if (today.any((trip) => trip.tripType == type)) type,
        ],
        reason: 'the morning trip comes first',
      );
      for (final summary in today) {
        expect(summary.id, greaterThan(0));
        expect(summary.status, isNotNull, reason: 'a status the app knows');
        expect(summary.tripDate, ColomboTime.today());
        expect(summary.scheduledStart, isNotNull);

        final detail = await api.trip(summary.id);
        expect(detail.id, summary.id);
        expect(detail.roster, hasLength(summary.totalStudents));
        for (final entry in detail.roster) {
          expect(entry.studentId, greaterThan(0));
          expect(entry.studentName, isNotEmpty);
          expect(entry.status, isNotNull, reason: 'a status the app knows');
        }
        for (final stop in detail.stops) {
          expect(stop.key, isNotEmpty);
          expect(stop.stopType, isNotNull, reason: 'a stop type the app knows');
          expect(stop.point, isNotNull, reason: stop.name);
          expect(stop.studentIds, isNotEmpty, reason: stop.name);
        }
        // Several homes and schools: the order and the roads between them.
        expectRoadPlan(detail);
        await expectNothingLost(
          client,
          '/api/driver/trips/${summary.id}',
          (json) => TripDetail.fromJson(json).toJson(),
        );
      }
      await expectNothingLost(
        client,
        '/api/driver/trips/today',
        (json) => TripSummary.fromJson(json).toJson(),
      );
    });

    test('GET /api/driver/trips/{id}/directions: only while the trip is in '
        'progress', () async {
      final api = DriverTripsApi(client);
      for (final summary in await api.today()) {
        if (summary.isRunning) {
          // Someone is running this trip right now; the answer must parse.
          final directions = await api.directions(summary.id);
          expect(directions.summary, isNotEmpty);
          await expectNothingLost(
            client,
            '/api/driver/trips/${summary.id}/directions',
            (json) => Directions.fromJson(json).toJson(),
          );
        } else {
          await expectLater(
            api.directions(summary.id),
            throwsA(
              apiError(
                ApiErrorKind.conflict,
                status: 409,
              ).having((e) => e.message, 'message', isNotEmpty),
            ),
          );
        }
      }
    });

    test('GET /api/driver/trips?from=&to=: the last week', () async {
      final today = ColomboTime.today();
      final trips = await DriverTripsApi(client).between(
        today.addDays(-7),
        today,
      );
      for (final trip in trips) {
        expect(trip.tripDate, isNotNull);
        expect(trip.tripType, isNotNull);
        expect(trip.status, isNotNull, reason: 'a status the app knows');
      }
      await expectNothingLost(
        client,
        '/api/driver/trips',
        (json) => TripSummary.fromJson(json).toJson(),
        query: {'from': today.addDays(-7).toIso(), 'to': today.toIso()},
      );
    });

    test('GET /api/driver/sos/active: an alert, or 204 for none', () async {
      final alert = await DriverSosApi(client).active();
      if (alert != null) {
        expect(alert.id, greaterThan(0));
        expect(alert.status, isNotNull, reason: 'a status the app knows');
        expect(alert.sosType, isNotNull, reason: 'a type the app knows');
      }
    });

    test('GET /api/driver/earnings, this month and the one before', () async {
      final today = ColomboTime.today();
      final thisMonth = Month(today.year, today.month);
      for (final month in [thisMonth, thisMonth.previous]) {
        final earnings = await DriverEarningsApi(client).earnings(month);
        expect(earnings.month, month.toIso());
        expect(
          earnings.lines.length,
          earnings.paidCount + earnings.dueCount + earnings.overdueCount,
        );
        for (final line in earnings.lines) {
          expect(line.studentName, isNotEmpty);
          expect(line.amount, greaterThan(0));
          expect(line.status, isNotNull, reason: 'a status the app knows');
        }
        for (final payout in earnings.payouts) {
          expect(Month.tryParse(payout.payoutMonth), isNotNull);
          expect(payout.status, isNotNull, reason: 'a status the app knows');
          expect(payout.netAmount, isNotNull);
        }
        expect(earnings.commissionRate, inInclusiveRange(0, 1));
        await expectNothingLost(
          client,
          '/api/driver/earnings',
          (json) => Earnings.fromJson(json).toJson(),
          query: {'month': month.toIso()},
        );
      }
    });

    test('GET /api/driver/ratings', () async {
      final reviews = await DriverProfileApi(client).ratings();
      for (final review in reviews) {
        expect(review.stars, inInclusiveRange(1, 5));
        expect(Month.tryParse(review.ratingPeriod), isNotNull);
      }
      await expectNothingLost(
        client,
        '/api/driver/ratings',
        (json) => Review.fromJson(json).toJson(),
      );
    });

    test('GET /api/notifications, /unread-count and /api/support/tickets: '
        'every alert leads to a driver screen', () async {
      final notifications = await NotificationsApi(client).list();
      for (final notification in notifications) {
        expect(notification.type, isNotNull, reason: 'a type the app knows');
        expect(notification.title, isNotEmpty);
        // Never throws, whatever the server links the alert to.
        alertTarget(notification, UserRole.driver);
      }
      expect(
        await NotificationsApi(client).unreadCount(),
        greaterThanOrEqualTo(0),
      );
      await expectNothingLost(
        client,
        '/api/notifications',
        (json) => AppNotification.fromJson(json).toJson(),
      );
      for (final ticket in await SupportApi(client).tickets()) {
        expect(ticket.ref, matches(RegExp(r'^[CS]-\d+$')));
        expect(ticket.status, isNotNull, reason: 'a status the app knows');
      }
      await expectNothingLost(
        client,
        '/api/support/tickets',
        (json) => Ticket.fromJson(json).toJson(),
      );
    });

    test('a parent endpoint is refused for a driver (403)', () async {
      await expectLater(
        StudentsApi(client).list(),
        throwsA(apiError(ApiErrorKind.forbidden, status: 403)),
      );
    });
  });

  group('demo drivers in the other states (read only)', skip: skip, () {
    test('under review: the documents are listed and wait for an admin',
        () async {
      final (client, session) = await signIn(
        underReviewDriver,
        demoDriverPassword,
      );
      expect(session.user.verificationStatus, VerificationStatus.underReview);
      final profile = await DriverProfileApi(client).profile();
      expect(profile.verificationStatus, VerificationStatus.underReview);
      expect(await stageOf(client), DriverStage.underReview);

      final slots = await DriverProfileApi(client).documents();
      final required = slots.where((slot) => slot.required);
      expect(required, isNotEmpty);
      expect(required.every((slot) => slot.isAdded), isTrue);
      await expectNothingLost(
        client,
        '/api/driver/profile',
        (json) => DriverProfile.fromJson(json).toJson(),
      );
      await expectNothingLost(
        client,
        '/api/driver/documents',
        (json) => DocumentSlot.fromJson(json).toJson(),
      );
      client.close();
    });

    test('suspended: the reason is given and payments stay readable',
        () async {
      final (client, session) = await signIn(
        suspendedDriver,
        demoDriverPassword,
      );
      expect(session.user.suspended, isTrue);
      final profile = await DriverProfileApi(client).profile();
      expect(profile.suspended, isTrue);
      expect(profile.suspensionReason, isNotEmpty);
      expect(await stageOf(client), DriverStage.suspended);
      await expectNothingLost(
        client,
        '/api/driver/profile',
        (json) => DriverProfile.fromJson(json).toJson(),
      );

      // The suspended screen offers these three.
      final today = ColomboTime.today();
      final earnings = await DriverEarningsApi(client).earnings(
        Month(today.year, today.month),
      );
      expect(earnings.month, Month(today.year, today.month).toIso());
      expect(await DriverProfileApi(client).documents(), isNotEmpty);
      expect(await SupportApi(client).tickets(), isA<List<Ticket>>());
      client.close();
    });

    test('documents still missing: some required slots are empty', () async {
      final (client, session) = await signIn(
        noDocumentsDriver,
        demoDriverPassword,
      );
      expect(
        session.user.verificationStatus,
        VerificationStatus.pendingDocuments,
      );
      final profile = await DriverProfileApi(client).profile();
      expect(profile.verificationStatus, VerificationStatus.pendingDocuments);
      expect(profile.profileComplete, isFalse);
      expect(await stageOf(client), DriverStage.documents);

      final slots = await DriverProfileApi(client).documents();
      expect(slots, isNotEmpty);
      expect(
        slots.where((slot) => slot.required && !slot.isAdded),
        isNotEmpty,
        reason: 'this account has not uploaded everything yet',
      );
      await expectNothingLost(
        client,
        '/api/driver/profile',
        (json) => DriverProfile.fromJson(json).toJson(),
      );
      await expectNothingLost(
        client,
        '/api/driver/documents',
        (json) => DocumentSlot.fromJson(json).toJson(),
      );
      client.close();
    });
  });

  group('a newly registered driver, from documents to two finished trips '
      '(writes)', skip: skip, () {
    final driverPhone = randomPhone('70');
    final parentPhone = randomPhone('75');
    final plate = 'WP LT-${driverPhone.substring(8)}';
    const password = 'LiveTest123';

    // What the server answered to the newest request, for the checks on
    // the raw JSON and for saving fixtures.
    final recorder = RecordingClient();
    late ApiClient driver;
    late ApiClient parent;
    late AuthSession driverSession;
    late DriverProfile profile;
    late School school;
    // Two children ride; the third asks for a seat when the van is full.
    late Student child;
    late Student sibling;
    late Student cousin;
    late TransportRequest request;
    late TransportRequest siblingRequest;
    late TransportRequest cousinRequest;
    late TripSummary morning;
    late TripSummary afternoon;

    // Where things are: the two homes are 2 km south of the school and
    // 440 m apart; the driver starts 2 km further south.
    late GeoPoint schoolPoint;
    late GeoPoint homePoint;
    late GeoPoint siblingHome;
    late GeoPoint startPoint;

    DriverTripsApi trips() => DriverTripsApi(driver);

    /// The roads must be real ones when the answers become fixtures.
    void expectRoadsWhenCapturing(bool roadBased) {
      if (!capturing) return;
      expect(
        roadBased,
        isTrue,
        reason: 'The server could not reach its routing service, so this '
            'run has straight lines only. Capture again later.',
      );
    }

    /// Runs [action], which the server must refuse, and returns the error.
    Future<ApiException> refusalOf(Future<Object?> Function() action) async {
      try {
        await action();
      } on ApiException catch (error) {
        printOnFailure('refused: ${error.statusCode} ${error.message}');
        return error;
      }
      fail('The server accepted a request it should refuse.');
    }

    setUpAll(() async {
      driver = ApiClient(baseUrl: () => baseUrl, httpClient: recorder);
      driverSession = await AuthApi(driver).register(
        RegisterInput(
          role: UserRole.driver,
          fullName: 'Live Test Driver',
          phone: driverPhone,
          password: password,
          licenseNo: 'B${driverPhone.substring(5)}',
          nicNo: '19${driverPhone.substring(5)}123',
          address: '1 Test Lane, Colombo 05',
        ),
      );
      recorder.save('live_driver_register');
      driver.setToken(driverSession.token);

      parent = newClient();
      final parentSession = await AuthApi(parent).register(
        RegisterInput(
          role: UserRole.parent,
          fullName: 'Live Test Parent',
          phone: parentPhone,
          password: password,
        ),
      );
      parent.setToken(parentSession.token);
    });

    tearDownAll(() {
      driver.close();
      parent.close();
    });

    test('a new driver starts with documents to upload', () async {
      expect(driverSession.user.role, UserRole.driver);
      expect(driverSession.user.driverId, isNotNull);
      expect(
        driverSession.user.verificationStatus,
        VerificationStatus.pendingDocuments,
      );

      profile = await DriverProfileApi(driver).profile();
      recorder.save('live_driver_profile_new');
      expect(profile.verificationStatus, VerificationStatus.pendingDocuments);
      expect(profile.suspended, isFalse);
      expect(profile.profileComplete, isFalse);
      expect(profile.vehicle, isNull);
      expect(await stageOf(driver), DriverStage.documents);

      final slots = await DriverProfileApi(driver).documents();
      expect(slots.where((slot) => slot.required), isNotEmpty);
      expect(slots.any((slot) => slot.isAdded), isFalse);
    });

    test('nothing of the driver side works before verification: trips '
        'cannot be listed or started, with the reason', () async {
      // The answer may be a refusal or an empty list; either way no trip.
      try {
        expect(await trips().today(), isEmpty);
      } on ApiException catch (error) {
        printOnFailure('today refused: ${error.statusCode} ${error.message}');
        expect(error.statusCode, inInclusiveRange(400, 499));
        expect(error.message, isNotEmpty);
        recorder.save('live_error_not_verified');
      }
    });

    test('POST /api/driver/documents refuses a wrong type and a file over '
        '5 MB, each with a message', () async {
      final api = DriverProfileApi(driver);
      // The app refuses these before sending (see document_rules.dart) ...
      expect(
        checkDocumentFile(extension: 'txt', size: 10),
        UploadProblem.wrongType,
      );
      expect(
        checkDocumentFile(
          extension: 'pdf',
          size: AppConfig.maxUploadBytes + 1,
        ),
        UploadProblem.tooLarge,
      );

      // ... and the server refuses them too, in case the check is passed.
      final wrongType = await refusalOf(
        () => api.uploadDocument(
          type: DocumentType.drivingLicence,
          fileName: 'licence.txt',
          bytes: utf8.encode('not a document'),
        ),
      );
      recorder.save('live_error_upload_wrong_type');
      expect(wrongType.statusCode, inInclusiveRange(400, 499));
      expect(wrongType.message, isNotEmpty);

      final disguised = await refusalOf(
        () => api.uploadDocument(
          type: DocumentType.drivingLicence,
          fileName: 'licence.pdf',
          bytes: utf8.encode('this is not really a PDF'),
        ),
      );
      expect(disguised.statusCode, inInclusiveRange(400, 499));
      expect(disguised.message, isNotEmpty);

      final tooLarge = await refusalOf(
        () => api.uploadDocument(
          type: DocumentType.drivingLicence,
          fileName: 'licence.pdf',
          bytes: [
            ...pdfBytes(),
            ...List<int>.filled(AppConfig.maxUploadBytes, 32),
          ],
        ),
      );
      recorder.save('live_error_upload_too_large');
      expect(tooLarge.statusCode, 413);
      expect(tooLarge.kind, ApiErrorKind.tooLarge);
      expect(tooLarge.message, isNotEmpty);

      expect(
        (await api.documents()).any((slot) => slot.isAdded),
        isFalse,
        reason: 'no refused file was kept',
      );
    });

    test('submitting without the required documents is refused', () async {
      final refusal = await refusalOf(
        DriverProfileApi(driver).submitDocuments,
      );
      recorder.save('live_error_submit_incomplete');
      expect(refusal.statusCode, inInclusiveRange(400, 499));
      expect(refusal.message, isNotEmpty);
    });

    test('POST /api/driver/documents: a PDF, a JPG and a PNG are accepted, '
        'and a second file replaces the first', () async {
      final api = DriverProfileApi(driver);
      final required = [
        for (final slot in await api.documents())
          if (slot.required) slot.docType!,
      ];
      expect(required.length, greaterThanOrEqualTo(3));

      // One file of each type the app offers.
      final files = <(String, List<int>)>[
        ('document.pdf', pdfBytes()),
        ('photo.jpg', jpegBytes()),
        ('scan.png', pngBytes()),
      ];
      for (var i = 0; i < required.length; i++) {
        final (name, bytes) = files[i % files.length];
        // The answer is every slot again, with the new file in its slot.
        final answer = await api.uploadDocument(
          type: required[i],
          fileName: name,
          bytes: bytes,
        );
        if (i == 0) recorder.save('live_document_uploaded');
        recorder.expectNothingLost(
          'POST /api/driver/documents',
          (json) => DocumentSlot.fromJson(json).toJson(),
        );
        expect(
          answer.where((slot) => slot.isAdded).map((slot) => slot.docType),
          required.take(i + 1),
          reason: 'the type field decides the slot',
        );
        final uploaded = answer
            .firstWhere((slot) => slot.docType == required[i])
            .document!;
        expect(uploaded.id, greaterThan(0));
        expect(uploaded.docType, required[i]);
        expect(uploaded.fileName, name);
        expect(uploaded.sizeBytes, bytes.length);
        expect(uploaded.status, DocumentStatus.pending);
        expect(uploaded.uploadedAt, isNotNull);
      }

      // Uploading again for the same type replaces the file.
      final replaced = await api.uploadDocument(
        type: required.first,
        fileName: 'better-scan.png',
        bytes: pngBytes(),
      );
      expect(
        replaced
            .firstWhere((slot) => slot.docType == required.first)
            .document
            ?.fileName,
        'better-scan.png',
      );

      final slots = await api.documents();
      recorder.save('live_documents_uploaded');
      final byType = {for (final slot in slots) slot.docType: slot};
      for (final type in required) {
        expect(byType[type]!.isAdded, isTrue, reason: type.wire);
        expect(byType[type]!.document!.status, DocumentStatus.pending);
      }
      expect(byType[required.first]!.document!.fileName, 'better-scan.png');
    });

    test('POST /api/driver/documents/submit sends them for review', () async {
      profile = await DriverProfileApi(driver).submitDocuments();
      recorder.save('live_driver_profile_submitted');
      recorder.expectNothingLost(
        'POST /api/driver/documents/submit',
        (json) => DriverProfile.fromJson(json).toJson(),
      );
      expect(profile.verificationStatus, VerificationStatus.underReview);
      expect(await stageOf(driver), DriverStage.underReview);
      expect((await AuthApi(driver).me()).verificationStatus,
          VerificationStatus.underReview);
    });

    test('an administrator approves the account: the driver is told and '
        'the next step is the account setup', () async {
      final (admin, adminSession) = await signIn(
        'admin@novasys.lk',
        'Admin@123',
      );
      expect(adminSession.user.role, UserRole.admin);
      // The one thing the administrator does here.
      final approved = DriverProfile.fromJson(
        asMap(await admin.post('/api/admin/drivers/${profile.id}/approve')),
      );
      admin.close();
      expect(approved.id, profile.id);
      expect(approved.verificationStatus, VerificationStatus.approved);

      profile = await DriverProfileApi(driver).profile();
      recorder.save('live_driver_profile_approved');
      expect(profile.verificationStatus, VerificationStatus.approved);
      expect(profile.profileComplete, isFalse);
      expect(await stageOf(driver), DriverStage.setup);

      // The approval arrives as a notification that leads somewhere.
      final notifications = await NotificationsApi(driver).list();
      recorder.save('live_driver_notifications_approved');
      expect(notifications, isNotEmpty);
      expect(
        notifications.map((n) => n.type),
        contains(NotificationType.verification),
      );
    });

    test('PUT /api/driver/vehicle and /api/driver/profile complete the '
        'account in four steps', () async {
      final api = DriverProfileApi(driver);

      // A vehicle without a number plate is refused with the field named.
      final invalid = await refusalOf(
        () => api.saveVehicle(
          const VehicleInput(registrationNo: '', capacity: null),
        ),
      );
      recorder.save('live_error_vehicle_invalid');
      expect(invalid.statusCode, 400);
      expect(invalid.fieldErrors, isNotEmpty);

      // Step 1: the vehicle. Two seats, so that the van is full after two
      // children and a third request can be refused.
      final vehicle = await api.saveVehicle(
        VehicleInput(
          registrationNo: plate,
          capacity: 2,
          model: 'Toyota HiAce',
          modelYear: 2019,
          airConditioned: true,
          femaleAttendant: true,
        ),
      );
      recorder.save('live_vehicle_saved');
      recorder.expectNothingLost(
        'PUT /api/driver/vehicle',
        (json) => Vehicle.fromJson(json).toJson(),
      );
      expect(vehicle.registrationNo, plate);
      expect(vehicle.capacity, 2);
      expect(vehicle.model, 'Toyota HiAce');
      expect(vehicle.airConditioned, isTrue);
      expect(vehicle.femaleAttendant, isTrue);

      // Step 2: the price.
      profile = await api.saveProfile(
        const DriverProfileInput(pricePerKm: 1200),
      );
      expect(profile.pricePerKm, 1200);
      expect(profile.profileComplete, isFalse);

      // Step 3: schools and pickup areas.
      school = demoSchool(await CommonApi(driver).schools());
      schoolPoint = school.location!;
      homePoint = GeoPoint(schoolPoint.latitude - 0.018, schoolPoint.longitude);
      siblingHome = GeoPoint(homePoint.latitude, homePoint.longitude + 0.004);
      startPoint = GeoPoint(schoolPoint.latitude - 0.036, schoolPoint.longitude);
      profile = await api.saveProfile(
        DriverProfileInput(
          schoolIds: [school.id],
          pickupAreas: 'Test Town, Test Gardens',
        ),
      );
      expect([for (final s in profile.schools) s.id], [school.id]);
      expect(profile.pickupAreaList, ['Test Town', 'Test Gardens']);
      expect(profile.pricePerKm, 1200, reason: 'a field left out is kept');

      // Step 4: the home point, and the payout account.
      profile = await api.saveProfile(
        DriverProfileInput(
          homeAddress: '1 Test Lane, Colombo 05',
          homePoint: startPoint,
          bankName: 'Test Bank',
          bankAccountNo: '000111222333',
        ),
      );
      recorder.save('live_driver_profile_complete');
      recorder.expectNothingLost(
        'PUT /api/driver/profile',
        (json) => DriverProfile.fromJson(json).toJson(),
      );
      expect(profile.homePoint?.latitude, closeTo(startPoint.latitude, 1e-5));
      expect(profile.bankName, 'Test Bank');
      expect(profile.vehicle?.registrationNo, plate);
      expect(profile.profileComplete, isTrue);
      expect(await stageOf(driver), DriverStage.active);
    });

    test('a parent finds the driver and asks for seats; the driver sees '
        'the requests and approves two', () async {
      Future<Student> addChild(String name, String address, GeoPoint home) =>
          StudentsApi(parent).create(
            StudentInput(
              fullName: name,
              schoolId: school.id,
              pickupAddress: address,
              pickupLatitude: home.latitude,
              pickupLongitude: home.longitude,
              grade: 'Grade 5',
              allergies: 'Peanuts',
              medicalNotes: 'Carries an inhaler',
            ),
          );
      const firstHome = '14 Test Road, Colombo 05';
      child = await addChild('Live Test Child', firstHome, homePoint);
      sibling = await addChild(
        'Live Test Sibling',
        '9 Test Gardens, Colombo 05',
        siblingHome,
      );
      cousin = await addChild('Live Test Cousin', firstHome, homePoint);
      // Only the first child has someone listed for the afternoon.
      child = await StudentsApi(parent).addPickupPerson(
        child.id,
        const PickupPersonInput(
          name: 'Live Test Grandmother',
          relation: 'Grandmother',
          phone: '+94771112244',
        ),
      );

      final found = await DriversApi(parent).search(studentId: child.id);
      final card = found.where((card) => card.id == profile.id).single;
      expect(card.seatsLeft, 2);
      expect(card.estimatedMonthlyFee, greaterThan(0));

      // All three ask while two seats are free.
      Future<TransportRequest> ask(Student student, {String? message}) =>
          RequestsApi(parent).create(
            SeatRequestInput(
              studentId: student.id,
              driverId: profile.id,
              plan: TripPlan.both,
              message: message,
            ),
          );
      request = await ask(
        child,
        message: 'Sent by the mobile app contract test.',
      );
      siblingRequest = await ask(sibling);
      cousinRequest = await ask(cousin);
      expect(request.status, RequestStatus.pending);

      final api = DriverRequestsApi(driver);
      final before = await api.requests();
      recorder.save('live_driver_requests_pending');
      expect(before.seats.capacity, 2);
      expect(before.seats.morningUsed, 0);
      expect(
        {for (final r in before.requests) r.id},
        {request.id, siblingRequest.id, cousinRequest.id},
      );
      final listed = before.requests.firstWhere((r) => r.id == request.id);
      expect(listed.status, RequestStatus.pending);
      expect(listed.studentName, 'Live Test Child');
      expect(listed.plan, TripPlan.both);
      expect(listed.monthlyFee, greaterThan(0));
      expect(listed.distanceKm, greaterThan(0));

      final approved = await api.approve(request.id, note: 'Welcome aboard');
      recorder.save('live_request_approved');
      recorder.expectNothingLost(
        'POST /api/driver/requests/{id}/approve',
        (json) => TransportRequest.fromJson(json).toJson(),
      );
      expect(approved.id, request.id);
      expect(approved.status, RequestStatus.approved);
      expect(
        (await api.approve(siblingRequest.id)).status,
        RequestStatus.approved,
      );

      final after = await api.requests();
      expect(after.seats.morningUsed, 2);
      expect(after.seats.afternoonUsed, 2);
      expect(after.seats.hasRoomFor(TripPlan.both), isFalse);
    });

    test('the bus is full: approving one more is refused (409) with the '
        'reason; declining works', () async {
      final api = DriverRequestsApi(driver);
      final refusal = await refusalOf(() => api.approve(cousinRequest.id));
      recorder.save('live_error_bus_full');
      expect(refusal.statusCode, 409);
      expect(refusal.kind, ApiErrorKind.conflict);
      expect(refusal.message, isNotEmpty);

      final declined = await api.reject(
        cousinRequest.id,
        note: 'The van is full this term.',
      );
      recorder.save('live_request_rejected');
      expect(declined.status, RequestStatus.rejected);
      expect(
        (await api.requests()).requests.where(
          (r) => r.status == RequestStatus.pending,
        ),
        isEmpty,
      );
      // A request that was already decided cannot be decided again.
      final again = await refusalOf(() => api.approve(request.id));
      expect(again.statusCode, inInclusiveRange(400, 499));
    });

    test('the two children are now "My students" and stops on both routes, '
        'with the roads between them', () async {
      final api = DriverRequestsApi(driver);
      final students = await api.students();
      recorder.save('live_driver_students');
      expect(
        {for (final s in students) s.studentId},
        {child.id, sibling.id},
      );
      final seat = students.firstWhere((s) => s.studentId == child.id);
      expect(seat.studentName, 'Live Test Child');
      expect(seat.parentName, 'Live Test Parent');
      expect(seat.parentPhone, parentPhone);
      expect(seat.plan, TripPlan.both);
      expect(seat.monthlyFee, greaterThan(0));

      final routes = await api.routes();
      recorder.save('live_driver_routes');
      recorder.expectNothingLost(
        'GET /api/driver/routes',
        (json) => DriverRoute.fromJson(json).toJson(),
      );
      expect({for (final r in routes) r.tripType}, TripType.values.toSet());
      for (final route in routes) {
        final morningRoute = route.tripType == TripType.morning;
        // The start, then one stop for each student and one for the school.
        expect(
          [for (final stop in route.stops) stop.stopType],
          morningRoute
              ? [
                  StopType.start,
                  StopType.pickup,
                  StopType.pickup,
                  StopType.school,
                ]
              : [
                  StopType.start,
                  StopType.school,
                  StopType.dropoff,
                  StopType.dropoff,
                ],
        );
        expect(
          {for (final stop in route.stops) ?stop.studentId},
          {child.id, sibling.id},
        );
        expect(
          route.stops.where((stop) => stop.schoolId == school.id),
          hasLength(1),
        );
        expect(
          route.stops.first.point?.latitude,
          closeTo(startPoint.latitude, 1e-5),
        );
        expectRoadRoute(route);
        expectRoadsWhenCapturing(route.roadBased);
      }
    });

    test("GET /api/driver/trips/today creates today's two trips, morning "
        'first, with both children and the roads to every stop', () async {
      final today = await trips().today();
      recorder.save('live_trips_today');
      expect([for (final t in today) t.tripType], TripType.values);
      morning = today.first;
      afternoon = today.last;
      for (final summary in today) {
        expect(summary.status, TripStatus.scheduled);
        expect(summary.tripDate, ColomboTime.today());
        expect(summary.totalStudents, 2);
        expect(summary.expected, 2);
      }

      final detail = await trips().trip(morning.id);
      recorder.save('live_trip_morning_scheduled');
      recorder.expectNothingLost(
        'GET /api/driver/trips/{id}',
        (json) => TripDetail.fromJson(json).toJson(),
      );
      expect(
        {for (final entry in detail.roster) entry.studentId},
        {child.id, sibling.id},
      );
      final entry = detail.entry(child.id)!;
      expect(entry.status, AttendanceStatus.expected);
      expect(entry.allergies, 'Peanuts');
      expect(entry.medicalNotes, 'Carries an inhaler');
      expect(entry.parentName, 'Live Test Parent');
      expect(entry.parentPhone, parentPhone);
      expect(entry.pickupPeople.single.name, 'Live Test Grandmother');
      expect(detail.entry(sibling.id)!.pickupPeople, isEmpty);
      // No PIN travels with a student any more.
      expect(jsonEncode(recorder.lastJson), isNot(contains('handoverPin')));

      // Morning: every home first, then the school.
      expect(
        [for (final stop in detail.stops) stop.stopType],
        [StopType.pickup, StopType.pickup, StopType.school],
      );
      expect(
        {for (final stop in detail.stops.take(2)) stop.studentIds.single},
        {child.id, sibling.id},
      );
      expect(detail.stops.last.studentIds, hasLength(2));
      expect(detail.stops.last.schoolId, school.id);
      expect(detail.stops.every((stop) => !stop.done), isTrue);
      expect(detail.nextStop?.key, detail.stops.first.key);
      expect(detail.startPoint?.latitude, closeTo(startPoint.latitude, 1e-5));
      expect(detail.startPoint?.longitude, closeTo(startPoint.longitude, 1e-5));
      expectRoadPlan(detail);
      expectRoadsWhenCapturing(detail.roadBased);

      // Afternoon: the school first, then every home.
      final later = await trips().trip(afternoon.id);
      recorder.save('live_trip_afternoon_scheduled');
      expect(
        [for (final stop in later.stops) stop.stopType],
        [StopType.school, StopType.dropoff, StopType.dropoff],
      );
      expect(later.stops.first.studentIds, hasLength(2));
      expectRoadPlan(later);
      expectRoadsWhenCapturing(later.roadBased);
    });

    test('before the trip starts, location (409) and directions (409) are '
        'refused', () async {
      final refusal = await refusalOf(
        () => trips().postLocation(
          morning.id,
          LocationUpdate(point: startPoint),
        ),
      );
      recorder.save('live_error_location_not_running');
      expect(refusal.statusCode, 409);
      expect(refusal.message, isNotEmpty);

      final early = await refusalOf(
        () => trips().directions(morning.id, from: startPoint),
      );
      recorder.save('live_error_directions_not_running');
      expect(early.statusCode, 409);
      expect(early.kind, ApiErrorKind.conflict);
      expect(early.message, isNotEmpty);
    });

    test('the morning trip, end to end: start, directions to the first '
        'home, location and the arrival prompt, board, undo, not at stop, '
        'directions to the next home, SOS raised and cancelled, directions '
        'to the school, school drop-off, complete', () async {
      // Live events for the driver, as the trip screen receives them.
      final realtime = StompRealtimeService(baseUrl: () => baseUrl);
      final connected = realtime.statusChanges
          .firstWhere((status) => status == RealtimeStatus.connected)
          .timeout(const Duration(seconds: 15));
      realtime.connect(driverSession.token);
      await connected;
      final events = <TripEvent>[];
      final subscription = realtime.subscribeTripDriverEvents(
        morning.id,
        events.add,
      );
      await Future<void>.delayed(const Duration(seconds: 1));

      /// Waits until an event of [type] has arrived.
      Future<TripEvent> eventOf(TripEventType type) async {
        for (var i = 0; i < 50; i++) {
          for (final event in events) {
            if (event.type == type) return event;
          }
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        fail('No $type event arrived within 10 seconds.');
      }

      // Start.
      var detail = await trips().start(morning.id);
      recorder.save('live_trip_morning_started');
      recorder.expectNothingLost(
        'POST /api/driver/trips/{id}/start',
        (json) => TripDetail.fromJson(json).toJson(),
      );
      expect(detail.trip.status, TripStatus.inProgress);
      expect(detail.trip.startedAt, isNotNull);
      expectRoadPlan(detail);

      // The order of the stops is fixed from now on: two homes, then the
      // school. Which home comes first is the server's choice.
      final order = [for (final stop in detail.stops) stop.key];
      final firstHome = detail.stops[0];
      final secondHome = detail.stops[1];
      final schoolStop = detail.stops[2];
      final firstId = firstHome.studentIds.single;
      final secondId = secondHome.studentIds.single;
      expect({firstId, secondId}, {child.id, sibling.id});

      // A second trip cannot start while this one is running.
      final second = await refusalOf(() => trips().start(afternoon.id));
      recorder.save('live_error_trip_already_running');
      expect(second.statusCode, 409);
      expect(second.message, isNotEmpty);

      // Directions lead from where the driver sets off to the first home.
      var directions = await trips().directions(morning.id, from: startPoint);
      recorder.save('live_directions_first_stop');
      recorder.expectNothingLost(
        'GET /api/driver/trips/{id}/directions',
        (json) => Directions.fromJson(json).toJson(),
      );
      expectDirectionsTo(directions, target: firstHome, from: startPoint);
      expect(directions.summary, 'Pick up at ${firstHome.name}');
      expectRoadsWhenCapturing(directions.roadBased);

      // Location: far away there is no prompt ...
      var ack = await trips().postLocation(
        morning.id,
        LocationUpdate(point: startPoint, speed: 9, heading: 0, accuracy: 6),
      );
      recorder.save('live_location_ack');
      recorder.expectNothingLost(
        'POST /api/driver/trips/{id}/location',
        (json) => LocationAck.fromJson(json).toJson(),
      );
      expect(ack.recordedAt, isNotNull);
      expect(ack.prompts, isEmpty);

      // ... the parent sees the van live ...
      final tracking = await TrackingApi(parent).tracking(child.id);
      expect(tracking.tripRunning, isTrue);
      expect(tracking.live, isTrue);
      expect(
        tracking.lastLocation?.latitude,
        closeTo(startPoint.latitude, 1e-5),
      );

      // ... directions asked for without a position start from the one
      // the van reported last ...
      directions = await trips().directions(morning.id);
      expectDirectionsTo(directions, target: firstHome, from: startPoint);

      // ... and at the first home the server asks to confirm attendance.
      ack = await trips().postLocation(
        morning.id,
        LocationUpdate(
          point: firstHome.point!,
          speed: 2,
          heading: 0,
          accuracy: 6,
        ),
      );
      recorder.save('live_location_ack_prompt');
      recorder.expectNothingLost(
        'POST /api/driver/trips/{id}/location (prompt)',
        (json) => LocationAck.fromJson(json).toJson(),
      );
      expect(ack.prompts, hasLength(1));
      final prompt = ack.prompts.single;
      expect(prompt.stopType, StopType.pickup);
      expect(prompt.studentIds, [firstId]);
      expect(prompt.stopIn(detail)?.key, firstHome.key);
      // The same prompt arrives as a live event.
      final promptEvent = await eventOf(TripEventType.arrivalPrompt);
      expect(
        ArrivalPrompt.fromEvent(promptEvent).single.studentIds,
        [firstId],
      );
      // Standing at the stop does not prompt again.
      ack = await trips().postLocation(
        morning.id,
        LocationUpdate(point: firstHome.point!, speed: 0),
      );
      expect(ack.prompts, isEmpty);

      // Attendance is never set from GPS.
      detail = await trips().trip(morning.id);
      expect(detail.entry(firstId)!.status, AttendanceStatus.expected);

      // The trip cannot end while children are waiting.
      final waiting = await refusalOf(() => trips().complete(morning.id));
      recorder.save('live_error_trip_students_waiting');
      expect(waiting.statusCode, 409);
      expect(waiting.message, isNotEmpty);

      // Board, undo, not at stop, undo, board.
      detail = await trips().board(morning.id, firstId);
      recorder.save('live_trip_morning_boarded');
      expect(detail.entry(firstId)!.status, AttendanceStatus.boarded);
      expect(detail.entry(firstId)!.boardedAt, isNotNull);
      expect(detail.entry(secondId)!.status, AttendanceStatus.expected);
      expect(detail.stops.first.done, isTrue);
      expect(detail.onBoard.single.studentId, firstId);
      // The next stop is the other home, not the school yet.
      expect(detail.nextStop?.key, secondHome.key);
      expect([for (final stop in detail.stops) stop.key], order);

      final twice = await refusalOf(() => trips().board(morning.id, firstId));
      recorder.save('live_error_already_boarded');
      expect(twice.statusCode, 409);
      expect(twice.message, isNotEmpty);

      detail = await trips().undo(morning.id, firstId);
      recorder.save('live_trip_morning_undone');
      expect(detail.entry(firstId)!.status, AttendanceStatus.expected);
      expect(detail.stops.first.done, isFalse);

      // Not at the stop: the home leaves the route, and the road to the
      // next stop now starts where the driver set off.
      detail = await trips().noShow(morning.id, firstId);
      recorder.save('live_trip_morning_no_show');
      expect(detail.entry(firstId)!.status, AttendanceStatus.noShow);
      expect(detail.trip.noShow, 1);
      expect(
        [for (final stop in detail.stops) stop.key],
        [secondHome.key, schoolStop.key],
      );
      expect(detail.stops.last.studentIds, [secondId]);
      expectRoadPlan(detail);

      detail = await trips().undo(morning.id, firstId);
      expect(detail.entry(firstId)!.status, AttendanceStatus.expected);
      expect([for (final stop in detail.stops) stop.key], order);
      detail = await trips().board(morning.id, firstId);
      expect(detail.entry(firstId)!.status, AttendanceStatus.boarded);

      // After boarding, directions lead on to the next home.
      directions = await trips().directions(
        morning.id,
        from: firstHome.point,
      );
      recorder.save('live_directions_next_stop');
      expectDirectionsTo(
        directions,
        target: secondHome,
        from: firstHome.point!,
      );
      expect(directions.summary, 'Pick up at ${secondHome.name}');

      // The parent sees the child on board.
      expect(
        (await TrackingApi(parent).tracking(firstId)).attendanceStatus,
        AttendanceStatus.boarded,
      );

      // The trip cannot end while a child is on board.
      final early = await refusalOf(() => trips().complete(morning.id));
      recorder.save('live_error_trip_not_finished');
      expect(early.statusCode, inInclusiveRange(400, 409));
      expect(early.message, isNotEmpty);

      // SOS: raise, see it as the open alert, cancel.
      final sosApi = DriverSosApi(driver);
      expect(await sosApi.active(), isNull);
      final raised = await sosApi.raise(
        morning.id,
        SosInput(
          sosType: SosType.breakdown,
          message: 'Mobile app contract test. Please ignore.',
          point: homePoint,
        ),
      );
      recorder.save('live_sos_raised');
      recorder.expectNothingLost(
        'POST /api/driver/trips/{id}/sos',
        (json) => Sos.fromJson(json).toJson(),
      );
      expect(raised.id, greaterThan(0));
      expect(raised.status, SosStatus.active);
      expect(raised.isOpen, isTrue);
      expect(raised.sosType, SosType.breakdown);
      expect(raised.tripId, morning.id);
      expect(raised.studentsOnBoard, 1);
      expect(raised.point?.latitude, closeTo(homePoint.latitude, 1e-5));
      final raisedEvent = await eventOf(TripEventType.sosRaised);
      expect(Sos.fromEvent(raisedEvent)?.id, raised.id);

      final open = await sosApi.active();
      recorder.save('live_sos_active');
      expect(open?.id, raised.id);
      expect((await trips().trip(morning.id)).activeSos?.id, raised.id);
      recorder.save('live_trip_morning_with_sos');

      final cancelled = await sosApi.cancel(raised.id);
      recorder.save('live_sos_cancelled');
      expect(cancelled.id, raised.id);
      expect(cancelled.status, SosStatus.cancelled);
      expect(cancelled.isOpen, isFalse);
      final updatedEvent = await eventOf(TripEventType.sosUpdated);
      expect(Sos.fromEvent(updatedEvent)?.status, SosStatus.cancelled);
      expect(await sosApi.active(), isNull, reason: '204 when none is open');
      expect(recorder.lastStatus, 204);

      // The second home: the prompt, then the child gets on.
      ack = await trips().postLocation(
        morning.id,
        LocationUpdate(point: secondHome.point!, speed: 2),
      );
      expect(ack.prompts.single.stopType, StopType.pickup);
      expect(ack.prompts.single.studentIds, [secondId]);
      detail = await trips().board(morning.id, secondId);
      expect(detail.onBoard, hasLength(2));
      expect(detail.nextStop?.key, schoolStop.key);

      // Every home is done, so directions now lead to the school.
      directions = await trips().directions(
        morning.id,
        from: secondHome.point,
      );
      expectDirectionsTo(
        directions,
        target: schoolStop,
        from: secondHome.point!,
      );
      expect(directions.summary, 'Drop off at ${school.name}');

      // Drive to the school and drop both children off.
      ack = await trips().postLocation(
        morning.id,
        LocationUpdate(point: schoolPoint, speed: 3),
      );
      expect(ack.prompts.single.stopType, StopType.school);
      expect(
        ack.prompts.single.studentIds,
        unorderedEquals([firstId, secondId]),
      );

      detail = await trips().dropOff(morning.id, firstId);
      expect(detail.entry(firstId)!.status, AttendanceStatus.droppedOff);
      expect(
        detail.nextStop?.key,
        schoolStop.key,
        reason: 'one child is still on board',
      );
      detail = await trips().dropOff(morning.id, secondId);
      recorder.save('live_trip_morning_dropped');
      expect(detail.roster.every((entry) => entry.isDroppedOff), isTrue);
      expect(detail.entry(secondId)!.droppedAt, isNotNull);
      // A drop-off at school names no receiving adult.
      expect(detail.roster.every((e) => e.receivedBy == null), isTrue);
      expect(detail.stops.every((stop) => stop.done), isTrue);
      expect(detail.nextStop, isNull);

      // With every stop done there is nowhere left to guide to.
      directions = await trips().directions(morning.id, from: schoolPoint);
      recorder.save('live_directions_all_done');
      recorder.expectNothingLost(
        'GET /api/driver/trips/{id}/directions (all done)',
        (json) => Directions.fromJson(json).toJson(),
      );
      expect(directions.target, isNull);
      expect(directions.summary, isNotEmpty);
      expect(directions.steps, isEmpty);
      expect(directions.road, isEmpty);

      // Complete.
      detail = await trips().complete(morning.id);
      recorder.save('live_trip_morning_completed');
      recorder.expectNothingLost(
        'POST /api/driver/trips/{id}/complete',
        (json) => TripDetail.fromJson(json).toJson(),
      );
      expect(detail.trip.status, TripStatus.completed);
      expect(detail.trip.completedAt, isNotNull);
      expect(detail.trip.droppedOff, 2);

      // Nothing more can be recorded on a finished trip, and there are
      // no directions for it.
      final late = await refusalOf(() => trips().undo(morning.id, firstId));
      expect(late.statusCode, inInclusiveRange(400, 409));
      final ended = await refusalOf(() => trips().directions(morning.id));
      expect(ended.statusCode, 409);

      subscription.cancel();
      realtime.dispose();
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('the afternoon trip: directions to the school, both children get '
        'on, directions to each home, nobody at home, and a safe handover '
        'of each child without a PIN', () async {
      /// The adult each child is handed to: the one the family listed,
      /// and the parent for the child whose family listed nobody.
      String receiverOf(int studentId) =>
          studentId == child.id ? 'Live Test Grandmother' : 'Live Test Parent';

      var detail = await trips().start(afternoon.id);
      recorder.save('live_trip_afternoon_started');
      expect(detail.trip.status, TripStatus.inProgress);
      expectRoadPlan(detail);

      // The school first, then the two homes in the server's order.
      final order = [for (final stop in detail.stops) stop.key];
      final schoolStop = detail.stops[0];
      final firstHome = detail.stops[1];
      final secondHome = detail.stops[2];
      final firstId = firstHome.studentIds.single;
      final secondId = secondHome.studentIds.single;
      expect(schoolStop.stopType, StopType.school);
      expect({firstId, secondId}, {child.id, sibling.id});
      expect(detail.nextStop?.key, schoolStop.key);

      // Directions lead to the school, where the children get on.
      var directions = await trips().directions(
        afternoon.id,
        from: startPoint,
      );
      expectDirectionsTo(directions, target: schoolStop, from: startPoint);
      expect(directions.summary, 'Collect students at ${school.name}');

      var ack = await trips().postLocation(
        afternoon.id,
        LocationUpdate(point: schoolPoint, speed: 0),
      );
      expect(ack.prompts.single.stopType, StopType.school);
      expect(
        ack.prompts.single.studentIds,
        unorderedEquals([firstId, secondId]),
      );

      detail = await trips().board(afternoon.id, firstId);
      expect(
        detail.nextStop?.key,
        schoolStop.key,
        reason: 'one child has still to get on',
      );
      detail = await trips().board(afternoon.id, secondId);
      recorder.save('live_trip_afternoon_boarded');
      expect(detail.onBoard, hasLength(2));
      expect(detail.stops.first.done, isTrue);
      expect(detail.nextStop?.key, firstHome.key);
      expect([for (final stop in detail.stops) stop.key], order);

      // After boarding, directions lead to the first home.
      directions = await trips().directions(afternoon.id, from: schoolPoint);
      recorder.save('live_directions_home');
      expectDirectionsTo(directions, target: firstHome, from: schoolPoint);
      expect(directions.summary, 'Drop off at ${firstHome.name}');

      ack = await trips().postLocation(
        afternoon.id,
        LocationUpdate(point: firstHome.point!, speed: 0),
      );
      expect(ack.prompts.single.stopType, StopType.dropoff);
      expect(ack.prompts.single.studentIds, [firstId]);

      // Nobody holds a PIN: the parent's copy of the child has none.
      final asTheParentSees = asMap(
        await parent.get('/api/parent/students/$firstId'),
      );
      expect(asTheParentSees['id'], firstId);
      expect(asTheParentSees.containsKey('handoverPin'), isFalse);

      // Nobody at home: the child stays on board and it is recorded.
      detail = await trips().handoverIssue(afternoon.id, firstId);
      recorder.save('live_trip_afternoon_handover_issue');
      recorder.expectNothingLost(
        'POST .../handover-issue',
        (json) => TripDetail.fromJson(json).toJson(),
      );
      expect(detail.entry(firstId)!.status, AttendanceStatus.boarded);
      expect(detail.entry(firstId)!.handoverIssue, isTrue);
      expect(
        detail.nextStop?.key,
        firstHome.key,
        reason: 'that home has still to be done',
      );

      // The trip cannot end with children still on board.
      final early = await refusalOf(() => trips().complete(afternoon.id));
      expect(early.message, isNotEmpty);

      // The driver goes on to the other home and hands that child over.
      // The name of the adult is all that is sent: there is no PIN.
      detail = await trips().dropOff(
        afternoon.id,
        secondId,
        DropOffInput(receivedBy: receiverOf(secondId)),
      );
      expect(detail.entry(secondId)!.status, AttendanceStatus.droppedOff);
      expect(detail.entry(secondId)!.receivedBy, receiverOf(secondId));
      expect(detail.stops.last.done, isTrue);

      // Directions lead back to the home where nobody was in.
      directions = await trips().directions(
        afternoon.id,
        from: secondHome.point,
      );
      expectDirectionsTo(
        directions,
        target: firstHome,
        from: secondHome.point!,
      );

      // This time an adult is there.
      detail = await trips().dropOff(
        afternoon.id,
        firstId,
        DropOffInput(receivedBy: receiverOf(firstId)),
      );
      recorder.save('live_trip_afternoon_dropped');
      recorder.expectNothingLost(
        'POST .../drop-off',
        (json) => TripDetail.fromJson(json).toJson(),
      );
      final entry = detail.entry(firstId)!;
      expect(entry.status, AttendanceStatus.droppedOff);
      expect(entry.receivedBy, receiverOf(firstId));
      expect(entry.droppedAt, isNotNull);
      expect(entry.handoverIssue, isFalse);
      expect(detail.nextStop, isNull);

      detail = await trips().complete(afternoon.id);
      recorder.save('live_trip_afternoon_completed');
      expect(detail.trip.status, TripStatus.completed);

      final today = await trips().today();
      expect(
        [for (final t in today) t.status],
        [TripStatus.completed, TripStatus.completed],
      );
      // The parent sees the day as finished, and who received each child.
      final day = ColomboTime.today();
      for (final id in [firstId, secondId]) {
        expect(
          (await TrackingApi(parent).tracking(id)).attendanceStatus,
          AttendanceStatus.droppedOff,
        );
        final month = await TrackingApi(parent).attendance(
          id,
          Month(day.year, day.month),
        );
        final wayHome = month.entries.firstWhere(
          (e) => e.date == day && e.tripType == TripType.afternoon,
        );
        expect(wayHome.receivedBy, receiverOf(id));
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('earnings and ratings of the new driver parse', () async {
      final today = ColomboTime.today();
      final earnings = await DriverEarningsApi(driver).earnings(
        Month(today.year, today.month),
      );
      recorder.save('live_driver_earnings');
      expect(earnings.month, Month(today.year, today.month).toIso());
      expect(
        earnings.lines.length,
        earnings.paidCount + earnings.dueCount + earnings.overdueCount,
      );
      expect(earnings.payoutOfMonth, isNull);
      expect(await DriverProfileApi(driver).ratings(), isEmpty);
    });

    test("I can't drive: the request is a DRIVER_LEAVE ticket, and its "
        'confirmation alert opens that ticket', () async {
      final from = ColomboTime.today().addDays(3);
      final to = from.addDays(1);
      final input = LeaveRequestInput(
        reason: LeaveReason.plannedLeave,
        from: from,
        to: to,
        trips: TripPlan.morning,
        note: 'Sent by the mobile app contract test. Please ignore.',
      );
      final ticket = await SupportApi(driver).createTicket(
        input.toTicketInput(),
      );
      recorder.save('live_leave_ticket');
      recorder.expectNothingLost(
        'POST /api/support/tickets',
        (json) => Ticket.fromJson(json).toJson(),
      );
      expect(ticket.ref, matches(RegExp(r'^S-\d+$')));
      expect(ticket.ref, 'S-${ticket.id}');
      expect(ticket.kind, TicketKind.serviceRequest);
      expect(ticket.requestType, ServiceRequestType.driverLeave);
      expect(ticket.status, TicketStatus.open);
      expect(ticket.dateFrom, from);
      expect(ticket.dateTo, to);

      // The status screen reads the reason and the trips back.
      final details = LeaveDetails.fromTicket(ticket);
      expect(details.reason, LeaveReason.plannedLeave);
      expect(details.trips, TripPlan.morning);
      expect(details.note, contains('contract test'));

      final listed = await SupportApi(driver).tickets();
      expect([for (final t in listed) t.ref], contains(ticket.ref));

      // Creating a ticket sends a confirmation that links back to it.
      final notifications = await NotificationsApi(driver).list();
      recorder.save('live_driver_notifications');
      final confirmation = notifications.firstWhere(
        (n) => n.refType == 'SERVICE_REQUEST' && n.refId == ticket.id,
        orElse: () => fail(
          'No notification with refType SERVICE_REQUEST and refId '
          '${ticket.id}: ${[for (final n in notifications) '${n.refType}:'
              '${n.refId}']}',
        ),
      );
      final target = alertTarget(confirmation, UserRole.driver);
      expect(target.destination, AlertDestination.ticket);
      expect(target.ticketRef, ticket.ref);

      // Every other alert of this day leads to a driver screen too.
      for (final notification in notifications) {
        expect(notification.type, isNotNull, reason: notification.title);
        final destination = alertTarget(
          notification,
          UserRole.driver,
        ).destination;
        expect(
          destination.name,
          isNot(startsWith('parent')),
          reason: '${notification.refType} for a driver',
        );
      }
      await expectNothingLost(
        driver,
        '/api/notifications',
        (json) => AppNotification.fromJson(json).toJson(),
      );
    });

    test('the parent side of the same day: alerts about the request, the '
        'trip and the SOS parse and lead to parent screens', () async {
      final notifications = await NotificationsApi(parent).list();
      expect(notifications, isNotEmpty);
      for (final notification in notifications) {
        expect(notification.type, isNotNull, reason: notification.title);
        final destination = alertTarget(
          notification,
          UserRole.parent,
        ).destination;
        expect(
          destination.name,
          isNot(startsWith('driver')),
          reason: '${notification.refType} for a parent',
        );
      }
    });
  });
}
