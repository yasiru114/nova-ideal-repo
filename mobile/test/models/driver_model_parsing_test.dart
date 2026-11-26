import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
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
import 'package:novasys_mobile/models/route_plan.dart';
import 'package:novasys_mobile/models/sos.dart';
import 'package:novasys_mobile/models/support.dart';
import 'package:novasys_mobile/models/tracking.dart';
import 'package:novasys_mobile/models/transport_request.dart';
import 'package:novasys_mobile/models/trip_detail.dart';
import 'package:novasys_mobile/models/trip_phase.dart';
import 'package:novasys_mobile/models/user.dart';

import '../support/contract.dart';
import '../support/fixtures.dart';

typedef RoundTrip = JsonMap Function(JsonMap json);

/// Every test here parses a JSON file captured from the running backend.
///
/// `driver_*.json` are the demo drivers' answers (read only, captured with
/// `tool/capture_fixtures.ps1 -Set driver`). `live_*.json` are answers to
/// requests that change something, recorded by the live contract test for
/// an account it registered itself (`NOVASYS_CAPTURE=1`).
void main() {
  group('nothing the server sends is lost', () {
    // The model that reads each captured answer. A field goes missing
    // when the model has no property for it or did not understand its
    // value, for example a status the backend added later.
    RoundTrip model(RoundTrip roundTrip) => roundTrip;
    final profile = model((j) => DriverProfile.fromJson(j).toJson());
    final slot = model((j) => DocumentSlot.fromJson(j).toJson());
    final requests = model((j) => DriverRequests.fromJson(j).toJson());
    final request = model((j) => TransportRequest.fromJson(j).toJson());
    final assignment = model((j) => Assignment.fromJson(j).toJson());
    final route = model((j) => DriverRoute.fromJson(j).toJson());
    final summary = model((j) => TripSummary.fromJson(j).toJson());
    final trip = model((j) => TripDetail.fromJson(j).toJson());
    final directions = model((j) => Directions.fromJson(j).toJson());
    final ack = model((j) => LocationAck.fromJson(j).toJson());
    final sos = model((j) => Sos.fromJson(j).toJson());
    final earnings = model((j) => Earnings.fromJson(j).toJson());
    final review = model((j) => Review.fromJson(j).toJson());
    final notification = model((j) => AppNotification.fromJson(j).toJson());
    final session = model((j) {
      final parsed = AuthSession.fromJson(j);
      return {
        'token': parsed.token,
        'expiresInMinutes': parsed.expiresInMinutes,
        'user': parsed.user.toJson(),
      };
    });
    final vehicle = model((j) => Vehicle.fromJson(j).toJson());
    final ticket = model((j) => Ticket.fromJson(j).toJson());

    final answers = <String, RoundTrip>{
      // The demo drivers.
      'driver_login': session,
      'driver_profile': profile,
      'driver_profile_under_review': profile,
      'driver_profile_suspended': profile,
      'driver_profile_no_documents': profile,
      'driver_documents': slot,
      'driver_documents_under_review': slot,
      'driver_documents_incomplete': slot,
      'driver_requests': requests,
      'driver_students': assignment,
      'driver_routes': route,
      'driver_trips_today': summary,
      'driver_trip_morning': trip,
      'driver_trip_afternoon': trip,
      'driver_earnings': earnings,
      'driver_ratings': review,
      'driver_notifications': notification,
      // A driver the live test registered, from documents to two trips.
      'live_driver_register': session,
      'live_driver_profile_new': profile,
      'live_document_uploaded': slot,
      'live_documents_uploaded': slot,
      'live_driver_profile_submitted': profile,
      'live_driver_profile_approved': profile,
      'live_vehicle_saved': vehicle,
      'live_driver_profile_complete': profile,
      'live_driver_notifications_approved': notification,
      'live_driver_requests_pending': requests,
      'live_request_approved': request,
      'live_request_rejected': request,
      'live_driver_students': assignment,
      'live_driver_routes': route,
      'live_trips_today': summary,
      'live_trip_morning_scheduled': trip,
      'live_trip_morning_started': trip,
      'live_directions_first_stop': directions,
      'live_location_ack': ack,
      'live_location_ack_prompt': ack,
      'live_trip_morning_boarded': trip,
      'live_trip_morning_undone': trip,
      'live_trip_morning_no_show': trip,
      'live_directions_next_stop': directions,
      'live_sos_raised': sos,
      'live_sos_active': sos,
      'live_trip_morning_with_sos': trip,
      'live_sos_cancelled': sos,
      'live_trip_morning_dropped': trip,
      'live_directions_all_done': directions,
      'live_trip_morning_completed': trip,
      'live_trip_afternoon_scheduled': trip,
      'live_trip_afternoon_started': trip,
      'live_trip_afternoon_boarded': trip,
      'live_directions_home': directions,
      'live_trip_afternoon_handover_issue': trip,
      'live_trip_afternoon_dropped': trip,
      'live_trip_afternoon_completed': trip,
      'live_driver_earnings': earnings,
      'live_leave_ticket': ticket,
      'live_driver_notifications': notification,
    };

    for (final entry in answers.entries) {
      test(entry.key, () {
        expect(lostInAnswer(fixture(entry.key), entry.value, entry.key), isEmpty);
      });
    }
  });

  group('the driver\'s account', () {
    test('sign-in answer of a driver', () {
      final user = AuthSession.fromJson(fixtureMap('driver_login')).user;
      expect(user.role, UserRole.driver);
      expect(user.driverId, 1);
      expect(user.parentId, isNull);
      expect(user.verificationStatus, VerificationStatus.approved);
      expect(user.suspended, isFalse);
    });

    test('a verified driver with everything set up', () {
      final profile = DriverProfile.fromJson(fixtureMap('driver_profile'));
      expect(profile.fullName, 'Ruwan Jayasinghe');
      expect(profile.verificationStatus, VerificationStatus.approved);
      expect(profile.isApproved, isTrue);
      expect(profile.suspended, isFalse);
      expect(profile.profileComplete, isTrue);
      expect(profile.pricePerKm, 1200);
      expect(profile.homePoint, const GeoPoint(6.9106, 79.8948));
      expect(profile.pickupAreaList, ['Rajagiriya', 'Nawala', 'Kotte']);
      expect(profile.bankName, 'Bank of Ceylon');
      expect(profile.bankAccountNo, '0074154417');
      expect(profile.ratingAverage, 4.7);
      expect(profile.ratingCount, 3);
      // The server sends the schools in no particular order.
      expect(
        profile.schools.map((school) => school.name),
        unorderedEquals([
          'Royal College',
          "St. Bridget's Convent",
          'Visakha Vidyalaya',
        ]),
      );
      expect(profile.morningSeatsUsed, 4);
      expect(profile.afternoonSeatsUsed, 3);

      final vehicle = profile.vehicle!;
      expect(vehicle.registrationNo, 'WP PH-4521');
      expect(vehicle.model, 'Toyota HiAce');
      expect(vehicle.modelYear, 2019);
      expect(vehicle.capacity, 14);
      expect(vehicle.airConditioned, isTrue);
      expect(vehicle.femaleAttendant, isTrue);
      expect(vehicle.status, VehicleStatus.active);
    });

    test('a driver whose documents are with an admin', () {
      final profile = DriverProfile.fromJson(
        fixtureMap('driver_profile_under_review'),
      );
      expect(profile.verificationStatus, VerificationStatus.underReview);
      expect(profile.isApproved, isFalse);
      expect(profile.reviewedAt, isNull);
    });

    test('a suspended driver carries the reason and the time', () {
      final profile = DriverProfile.fromJson(
        fixtureMap('driver_profile_suspended'),
      );
      expect(profile.suspended, isTrue);
      expect(
        profile.suspensionReason,
        'Vehicle insurance expired. Students cannot travel in an uninsured '
        'vehicle.',
      );
      expect(profile.suspendedAt, isNotNull);
      // Still "approved": suspension is a separate switch.
      expect(profile.verificationStatus, VerificationStatus.approved);
    });

    test('a new driver has no vehicle, schools or home point', () {
      final profile = DriverProfile.fromJson(
        fixtureMap('live_driver_profile_new'),
      );
      expect(profile.verificationStatus, VerificationStatus.pendingDocuments);
      expect(profile.vehicle, isNull);
      expect(profile.schools, isEmpty);
      expect(profile.homePoint, isNull);
      expect(profile.profileComplete, isFalse);
    });

    test('approved by an admin, but the account is not complete yet', () {
      final profile = DriverProfile.fromJson(
        fixtureMap('live_driver_profile_approved'),
      );
      expect(profile.isApproved, isTrue);
      expect(profile.reviewedAt, isNotNull);
      expect(profile.profileComplete, isFalse);
      expect(profile.vehicle, isNull);
    });

    test('the profile form sends only the fields that were filled in', () {
      expect(const DriverProfileInput(pricePerKm: 1250).toJson(), {
        'pricePerKm': 1250,
      });
      expect(
        const DriverProfileInput(
          homeAddress: ' 18 Obeysekara Road ',
          homePoint: GeoPoint(6.9106, 79.8948),
        ).toJson(),
        {
          'homeAddress': '18 Obeysekara Road',
          'homeLatitude': 6.9106,
          'homeLongitude': 79.8948,
        },
      );
      expect(
        const DriverProfileInput(schoolIds: [2, 1], pickupAreas: 'Nawala').toJson(),
        {'pickupAreas': 'Nawala', 'schoolIds': [2, 1]},
      );
    });

    test('the vehicle form trims the plate and leaves out empty fields', () {
      const input = VehicleInput(
        registrationNo: ' WP PH-4521 ',
        capacity: 14,
        model: '  ',
      );
      expect(input.toJson(), {
        'registrationNo': 'WP PH-4521',
        'capacity': 14,
        'airConditioned': false,
        'femaleAttendant': false,
      });
    });

    test('the saved vehicle', () {
      final vehicle = Vehicle.fromJson(fixtureMap('live_vehicle_saved'));
      expect(vehicle.registrationNo, startsWith('WP LT-'));
      expect(vehicle.capacity, 2);
    });

    test('ratings from parents', () {
      final reviews = asList(fixture('driver_ratings'), Review.fromJson);
      expect(reviews, hasLength(3));
      expect(reviews.first.stars, 5);
      expect(reviews.first.parentName, 'Nadeesha');
      expect(
        reviews.first.feedback,
        'Always on time and very caring with the kids.',
      );
    });
  });

  group('verification documents', () {
    test('every document approved', () {
      final slots = asList(fixture('driver_documents'), DocumentSlot.fromJson);
      expect(slots.map((slot) => slot.docType), DocumentType.values);
      expect(slots.where((slot) => slot.required), hasLength(4));
      expect(slots.last.docType, DocumentType.vehicleInsurance);
      expect(slots.last.required, isFalse);

      final licence = slots.first.document!;
      expect(licence.fileName, 'driving-licence.pdf');
      expect(licence.contentType, 'application/pdf');
      expect(licence.sizeBytes, 656);
      expect(licence.status, DocumentStatus.approved);
      expect(licence.isApproved, isTrue);
      expect(licence.uploadedAt, isNotNull);
      expect(slots.first.needsNewFile, isFalse);
    });

    test('a slot without a file', () {
      final slots = asList(
        fixture('driver_documents_incomplete'),
        DocumentSlot.fromJson,
      );
      final added = slots.where((slot) => slot.isAdded);
      expect(added.map((slot) => slot.docType), [
        DocumentType.drivingLicence,
        DocumentType.nationalId,
      ]);
      final police = slots.firstWhere(
        (slot) => slot.docType == DocumentType.policeClearance,
      );
      expect(police.label, 'Police clearance report');
      expect(police.document, isNull);
      expect(police.needsNewFile, isTrue);
    });

    test('the answer to an upload is every slot, the new file included', () {
      final slots = asList(
        fixture('live_document_uploaded'),
        DocumentSlot.fromJson,
      );
      expect(slots, hasLength(5));
      final licence = slots.first.document!;
      expect(licence.docType, DocumentType.drivingLicence);
      expect(licence.status, DocumentStatus.pending);
      expect(slots.skip(1).every((slot) => !slot.isAdded), isTrue);
    });

    test('a rejected file carries the admin\'s note (hand-written sample)', () {
      // No demo driver has a rejected document and the live test may not
      // reject one, so this follows `DocumentDto` in docs/API.md.
      final slot = DocumentSlot.fromJson({
        'docType': 'DRIVING_LICENCE',
        'label': 'Driving licence',
        'required': true,
        'document': {
          'id': 9,
          'docType': 'DRIVING_LICENCE',
          'status': 'REJECTED',
          'reviewNote': 'The photo is too dark to read.',
        },
      });
      expect(slot.document!.isRejected, isTrue);
      expect(slot.document!.reviewNote, 'The photo is too dark to read.');
      expect(slot.needsNewFile, isTrue);
    });
  });

  group('seat requests, students and routes', () {
    test('the Requests tab: seats and one waiting request', () {
      final result = DriverRequests.fromJson(fixtureMap('driver_requests'));
      expect(result.seats.capacity, 14);
      expect(result.seats.left(TripType.morning), 10);
      expect(result.seats.left(TripType.afternoon), 11);
      expect(result.seats.hasRoomFor(TripPlan.both), isTrue);

      final request = result.requests.single;
      expect(request.isPending, isTrue);
      expect(request.studentName, 'Amaya Silva');
      expect(request.schoolName, "St. Bridget's Convent");
      expect(request.plan, TripPlan.both);
      expect(request.monthlyFee, 7080);
      expect(request.distanceKm, 5.9);
      expect(request.parentName, 'Priyanka Silva');
      expect(request.parentPhone, '+94771234570');
      expect(request.message, contains('car sick'));
    });

    test('a full vehicle has no room, on the trips the plan needs', () {
      final seats = DriverRequests.fromJson(
        fixtureWith('live_driver_requests_pending', {
          'seats': {'capacity': 1, 'morningUsed': 1, 'afternoonUsed': 0},
        }),
      ).seats;
      expect(seats.left(TripType.morning), 0);
      expect(seats.hasRoomFor(TripPlan.both), isFalse);
      expect(seats.hasRoomFor(TripPlan.morning), isFalse);
      expect(seats.hasRoomFor(TripPlan.afternoon), isTrue);
    });

    test('an approved and a declined request keep the driver\'s note', () {
      final approved = TransportRequest.fromJson(
        fixtureMap('live_request_approved'),
      );
      expect(approved.status, RequestStatus.approved);
      expect(approved.decisionNote, 'Welcome aboard');
      expect(approved.decidedAt, isNotNull);

      final declined = TransportRequest.fromJson(
        fixtureMap('live_request_rejected'),
      );
      expect(declined.status, RequestStatus.rejected);
      expect(declined.decisionNote, 'The van is full this term.');
    });

    test('my students', () {
      final students = asList(fixture('driver_students'), Assignment.fromJson);
      expect(students, hasLength(4));
      final hiruni = students.last;
      expect(hiruni.studentName, 'Hiruni Bandara');
      expect(hiruni.isActive, isTrue);
      expect(hiruni.plan, TripPlan.morning);
      expect(hiruni.monthlyFee, 3672);
      expect(hiruni.distanceKm, 5.1);
      expect(hiruni.startDate, const Day(2026, 9, 25));
      expect(hiruni.parentPhone, '+94771234569');
    });

    test('my route: the start, a stop for each student, then the schools, '
        'with the road to every stop', () {
      final routes = asList(fixture('driver_routes'), DriverRoute.fromJson);
      expect(routes.map((route) => route.tripType), [
        TripType.morning,
        TripType.afternoon,
      ]);
      final morning = routes.first;
      expect(morning.totalDistanceKm, 16.0);
      expect(morning.estimatedMinutes, 50);
      expect(morning.manualOrder, isFalse);
      expect(morning.roadBased, isTrue);
      expect(morning.stops.map((stop) => stop.stopType), [
        StopType.start,
        StopType.pickup,
        StopType.pickup,
        StopType.pickup,
        StopType.pickup,
        StopType.school,
        StopType.school,
      ]);

      // Where the driver sets off: no road leads to it.
      final start = morning.stops.first;
      expect(start.isStart, isTrue);
      expect(start.stopOrder, 0);
      expect(start.point, const GeoPoint(6.9106, 79.8948));
      expect(start.road, isEmpty);
      expect(morning.legTo(start), isEmpty);
      expect(morning.phaseOf(start), isNull);

      final first = morning.stops[1];
      expect(first.studentId, 4);
      expect(first.distanceFromPreviousKm, 3.44);
      expect(first.minutesFromPrevious, 8);
      expect(first.road.length, greaterThan(100));
      expect(RoadPath.lengthOf(first.road) / 1000, closeTo(3.44, 0.1));
      expect(morning.legTo(first), same(first.road));
      expect(morning.phaseOf(first), TripPhase.collecting);

      // Sanuli waits at the same gate as Kavin: no drive in between.
      final kavin = morning.stops[2];
      final sanuli = morning.stops[3];
      expect(kavin.studentId, 2);
      expect(sanuli.studentId, 1);
      expect(sanuli.point, kavin.point);
      expect(sanuli.distanceFromPreviousKm, 0);

      final school = morning.stops.last;
      expect(school.isSchool, isTrue);
      expect(school.schoolId, 2);
      expect(morning.phaseOf(school), TripPhase.delivering);

      // In the afternoon the schools come first.
      final afternoon = routes.last;
      expect(afternoon.totalDistanceKm, 14.77);
      expect(afternoon.estimatedMinutes, 45);
      expect(afternoon.stops[1].isSchool, isTrue);
      expect(afternoon.phaseOf(afternoon.stops[1]), TripPhase.collecting);
      expect(afternoon.stops.last.stopType, StopType.dropoff);
      expect(afternoon.phaseOf(afternoon.stops.last), TripPhase.delivering);
    });

    test('a stop without a road gets a straight line from the stop before', () {
      final route = DriverRoute.fromJson({
        'tripType': 'MORNING',
        'stops': [
          {'stopType': 'START', 'latitude': 6.91, 'longitude': 79.89},
          {'stopType': 'PICKUP', 'latitude': 6.9, 'longitude': 79.9},
        ],
      });
      expect(route.legTo(route.stops.last), const [
        GeoPoint(6.91, 79.89),
        GeoPoint(6.9, 79.9),
      ]);
      // A server from before the road data says nothing about roads.
      expect(route.roadBased, isTrue);
    });

    test('the route as the screens draw it: students at one gate share a '
        'stop, like on a trip', () {
      final routes = asList(fixture('driver_routes'), DriverRoute.fromJson);
      final students = asList(fixture('driver_students'), Assignment.fromJson);

      final plan = RoutePlan.ofRoute(routes.first, students: students);

      expect(plan.tripType, TripType.morning);
      expect(plan.start, const GeoPoint(6.9106, 79.8948));
      expect(plan.totalKm, 16.0);
      expect(plan.minutes, 50);
      expect(plan.roadBased, isTrue);
      // Four students and two schools are five places to stop at.
      expect(plan.stops.map((stop) => stop.number), [1, 2, 3, 4, 5]);
      expect(plan.stops.map((stop) => stop.name), [
        '3 Station Road, Kotte',
        '42 Lake Drive, Rajagiriya',
        '15 Nawala Road, Nawala',
        'Visakha Vidyalaya',
        'Royal College',
      ]);
      // A stored school stop does not say who gets off there: the school
      // in each student's record does.
      expect(plan.stops.map((stop) => stop.people), [
        ['Hiruni'],
        ['Kavin', 'Sanuli'],
        ['Thisal'],
        ['Hiruni', 'Sanuli'],
        ['Kavin', 'Thisal'],
      ]);
      expect(plan.stops.map((stop) => stop.km), [3.44, 2.9, 1.98, 5.26, 2.42]);
      expect(plan.stops.map((stop) => stop.minutes), [8, 7, 5, 13, 6]);
      expect(plan.stops.map((stop) => stop.atSchool), [
        false,
        false,
        false,
        true,
        true,
      ]);
      expect(plan.stops.every((stop) => stop.road.length > 20), isTrue);
      expect(plan.stopsOf(TripPhase.collecting), hasLength(3));
      expect(plan.stopsOf(TripPhase.delivering), hasLength(2));
      // A stored route has nothing "done": it begins at its first stop.
      expect(plan.next?.number, 1);
      expect(plan.phase, TripPhase.collecting);
      // Every point of it, for the map: far more than the six places.
      expect(plan.points.length, greaterThan(300));
      expect(plan.points.first, plan.start);

      // The afternoon: schools first, and no stop for Hiruni, who only
      // travels in the morning.
      final afternoon = RoutePlan.ofRoute(routes.last, students: students);
      expect(afternoon.stops.map((stop) => stop.name), [
        'Visakha Vidyalaya',
        'Royal College',
        '15 Nawala Road, Nawala',
        '42 Lake Drive, Rajagiriya',
      ]);
      expect(afternoon.stops.map((stop) => stop.people), [
        ['Sanuli'],
        ['Thisal', 'Kavin'],
        ['Thisal'],
        ['Kavin', 'Sanuli'],
      ]);
      expect(
        afternoon.stopsOf(TripPhase.collecting).map((stop) => stop.atSchool),
        [true, true],
      );
      expect(afternoon.phase, TripPhase.collecting);
    });

    test('without the list of students a stored stop keeps its own name', () {
      final routes = asList(fixture('driver_routes'), DriverRoute.fromJson);

      final plan = RoutePlan.ofRoute(routes.first);

      expect(plan.stops.first.name, 'Hiruni Bandara - 3 Station Road, Kotte');
      expect(plan.stops.first.people, isEmpty);
      // The two students of Lake Drive are still one stop.
      expect(plan.stops, hasLength(5));
    });
  });

  group('trips', () {
    test('today: the morning trip comes before the afternoon trip', () {
      final trips = asList(fixture('driver_trips_today'), TripSummary.fromJson);
      expect(trips.map((trip) => trip.tripType), [
        TripType.morning,
        TripType.afternoon,
      ]);
      final morning = trips.first;
      expect(morning.tripDate, const Day(2026, 11, 25));
      expect(morning.scheduledStart, const ClockTime(6, 15));
      expect(morning.isScheduled, isTrue);
      expect(morning.totalStudents, 4);
      expect(morning.expected, 4);
      expect(morning.schools, 2);
      expect(morning.lastPoint, isNull);
    });

    test('a morning trip that has not started: every home, then every '
        'school, with the road to each', () {
      final trip = TripDetail.fromJson(fixtureMap('driver_trip_morning'));
      expect(trip.id, 1);
      expect(trip.isMorning, isTrue);
      expect(trip.roster, hasLength(4));
      expect(trip.totalDistanceKm, 16.0);
      expect(trip.estimatedMinutes, 48);
      expect(trip.roadBased, isTrue);
      expect(trip.startPoint, const GeoPoint(6.9106, 79.8948));
      expect(trip.activeSos, isNull);
      expect(trip.stops.map((stop) => stop.stopType), [
        StopType.pickup,
        StopType.pickup,
        StopType.pickup,
        StopType.school,
        StopType.school,
      ]);
      expect(trip.stops.map((stop) => stop.order), [1, 2, 3, 4, 5]);
      expect(trip.stops.map(trip.phaseOf), [
        TripPhase.collecting,
        TripPhase.collecting,
        TripPhase.collecting,
        TripPhase.delivering,
        TripPhase.delivering,
      ]);
      expect(trip.phase, TripPhase.collecting);

      // The first leg: from where the driver sets off to the first home.
      final first = trip.stops.first;
      expect(first.key, 'P:6.8905,79.9022');
      expect(first.name, '3 Station Road, Kotte');
      expect(first.studentIds, [4]);
      expect(first.distanceFromPreviousKm, 3.44);
      expect(first.minutesFromPrevious, 8);
      expect(first.road.length, greaterThan(100));
      expect(RoadPath.lengthOf(first.road) / 1000, closeTo(3.44, 0.1));
      expect(first.road.first.distanceTo(trip.startPoint!), lessThan(300));
      expect(first.road.last.distanceTo(first.point!), lessThan(300));
      expect(trip.legTo(first), same(first.road));
      // The legs add up to the total.
      final legs = [for (final stop in trip.stops) stop.distanceFromPreviousKm!];
      expect(legs, [3.44, 2.9, 1.98, 5.26, 2.42]);
      expect(legs.reduce((a, b) => a + b), closeTo(16.0, 0.001));

      // Brother and sister wait at the same gate: one stop, two students.
      final gate = trip.stops[1];
      expect(gate.key, 'P:6.908,79.8975');
      expect(gate.stopType, StopType.pickup);
      expect(gate.studentIds, [1, 2]);
      expect(trip.isBoardingStop(gate), isTrue);
      expect(trip.studentsAt(gate).map((entry) => entry.firstName), [
        'Sanuli',
        'Kavin',
      ]);

      final school = trip.stops.last;
      expect(school.isSchool, isTrue);
      expect(school.name, 'Royal College');
      expect(school.schoolId, 2);
      expect(trip.isBoardingStop(school), isFalse);
      expect(trip.nextStop?.key, first.key);
      expect(trip.doneStops, 0);

      final sanuli = trip.entry(1)!;
      expect(sanuli.isExpected, isTrue);
      expect(sanuli.hasHealthNote, isTrue);
      expect(
        sanuli.healthNote,
        'Peanuts (severe) · Mild asthma - inhaler in bag',
      );
      expect(sanuli.parentPhone, '+94771234567');
      expect(sanuli.pickupPeople, hasLength(3));
      expect(sanuli.pickupPoint, const GeoPoint(6.908, 79.8975));
      expect(trip.entry(3)!.hasHealthNote, isFalse);
      expect(trip.entry(99), isNull);
    });

    test('an afternoon trip starts at the schools and ends at the homes', () {
      final trip = TripDetail.fromJson(fixtureMap('driver_trip_afternoon'));
      expect(trip.isMorning, isFalse);
      expect(trip.stops.map((stop) => stop.stopType), [
        StopType.school,
        StopType.school,
        StopType.dropoff,
        StopType.dropoff,
      ]);
      // In the afternoon the students get ON at the school.
      expect(trip.isBoardingStop(trip.stops.first), isTrue);
      expect(trip.isBoardingStop(trip.stops.last), isFalse);
      expect(trip.phaseOf(trip.stops.first), TripPhase.collecting);
      expect(trip.phaseOf(trip.stops.last), TripPhase.delivering);
      expect(trip.stops.map((stop) => stop.name), [
        'Visakha Vidyalaya',
        'Royal College',
        '15 Nawala Road, Nawala',
        '42 Lake Drive, Rajagiriya',
      ]);
      expect(trip.totalDistanceKm, 14.77);
      expect(trip.estimatedMinutes, 43);
      expect(trip.stops.every((stop) => stop.road.length > 20), isTrue);
    });

    test('the route of a trip as the screens draw it', () {
      final trip = TripDetail.fromJson(fixtureMap('driver_trip_morning'));

      final plan = RoutePlan.ofTrip(trip);

      expect(plan.tripType, TripType.morning);
      expect(plan.start, trip.startPoint);
      expect(plan.totalKm, 16.0);
      expect(plan.minutes, 48);
      expect(plan.stops.map((stop) => stop.number), [1, 2, 3, 4, 5]);
      expect(plan.stops.map((stop) => stop.key), [
        for (final stop in trip.stops) stop.key,
      ]);
      expect(plan.stops[1].people, ['Sanuli', 'Kavin']);
      expect(plan.stops[1].km, 2.9);
      expect(plan.stops[1].minutes, 7);
      expect(plan.stops[1].road, same(trip.stops[1].road));
      // What the driver should know before a child gets on, at the stop
      // where she gets on and not again at her school.
      expect(plan.stops[1].healthNotes, [
        'Sanuli: Peanuts (severe) · Mild asthma - inhaler in bag',
      ]);
      expect(plan.stops[3].people, ['Sanuli', 'Hiruni']);
      expect(plan.stops[3].healthNotes, isEmpty);
      expect(plan.stops[3].atSchool, isTrue);
      expect(plan.next?.number, 1);
      expect(plan.phase, TripPhase.collecting);
    });

    test('a trip from a server without road data still reads', () {
      // What an older server sends: no paths, no start point, no word
      // about roads.
      final json = fixtureMap('driver_trip_morning')
        ..remove('roadBased')
        ..remove('startLatitude')
        ..remove('startLongitude');
      for (final stop in json['stops'] as List) {
        (stop as Map).remove('path');
      }

      final trip = TripDetail.fromJson(json);

      expect(trip.roadBased, isTrue);
      expect(trip.startPoint, isNull);
      expect(trip.stops.first.road, isEmpty);
      // The first leg has nowhere to start from; the others are straight.
      expect(trip.legTo(trip.stops.first), [trip.stops.first.point]);
      expect(trip.legTo(trip.stops[1]), [
        trip.stops.first.point,
        trip.stops[1].point,
      ]);
    });

    test('straight lines only (the routing service was unreachable)', () {
      final trip = TripDetail.fromJson(
        fixtureWith('driver_trip_morning', {'roadBased': false}),
      );
      expect(trip.roadBased, isFalse);
      expect(RoutePlan.ofTrip(trip).roadBased, isFalse);
    });

    test('started: in progress, with the start time, the order and the '
        'roads as planned', () {
      final planned = TripDetail.fromJson(
        fixtureMap('live_trip_morning_scheduled'),
      );
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_started'),
      );
      expect(trip.trip.isRunning, isTrue);
      expect(trip.trip.startedAt, isNotNull);
      expect(trip.trip.completedAt, isNull);
      expect(trip.stops.map((stop) => stop.key), [
        for (final stop in planned.stops) stop.key,
      ]);
      expect(trip.stops.map((stop) => stop.stopType), [
        StopType.pickup,
        StopType.pickup,
        StopType.school,
      ]);
      expect(trip.stops.every((stop) => stop.road.length > 10), isTrue);
      expect(trip.roadBased, isTrue);
    });

    test('boarded: the student, the counters and the stop change', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_boarded'),
      );
      final entry = trip.studentsAt(trip.stops.first).single;
      expect(entry.isBoarded, isTrue);
      expect(entry.boardedAt, isNotNull);
      expect(trip.trip.boarded, 1);
      expect(trip.trip.expected, 1);
      expect(trip.onBoard, [entry]);
      expect(trip.stops.first.done, isTrue);
      // The other child is still waiting: the next stop is her home.
      expect(trip.nextStop?.key, trip.stops[1].key);
      expect(trip.phase, TripPhase.collecting);
      // The position the phone sent is kept on the trip.
      expect(trip.trip.lastPoint, isNotNull);
      expect(trip.trip.lastLocationAt, isNotNull);
    });

    test('not at the stop: the stop leaves the list, and the road to the '
        'next one starts from further back', () {
      final before = TripDetail.fromJson(
        fixtureMap('live_trip_morning_started'),
      );
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_no_show'),
      );
      final missing = trip.notTravelling.single;
      expect(missing.isNoShow, isTrue);
      expect(trip.trip.noShow, 1);
      // Her home is gone, and she is no longer on the school's list.
      expect(trip.stops.map((stop) => stop.key), [
        before.stops[1].key,
        before.stops[2].key,
      ]);
      expect(trip.stops.map((stop) => stop.order), [1, 2]);
      expect(trip.stops.last.studentIds, isNot(contains(missing.studentId)));
      expect(trip.notTravellingTo(trip.stops.last), [missing]);
      expect(trip.nextStop?.key, trip.stops.first.key);
      // The leg to the other home now begins where the driver set off.
      expect(
        trip.stops.first.distanceFromPreviousKm,
        greaterThan(before.stops[1].distanceFromPreviousKm!),
      );
      expect(
        trip.stops.first.road.first.distanceTo(trip.startPoint!),
        lessThan(300),
      );
    });

    test('dropped off at school, then the trip is completed', () {
      final dropped = TripDetail.fromJson(
        fixtureMap('live_trip_morning_dropped'),
      );
      expect(dropped.roster, hasLength(2));
      for (final entry in dropped.roster) {
        expect(entry.isDroppedOff, isTrue);
        expect(entry.droppedAt, isNotNull);
        // Nobody "receives" a child at school.
        expect(entry.receivedBy, isNull);
      }
      expect(dropped.nextStop, isNull);
      expect(dropped.phase, isNull);
      expect(dropped.trip.isRunning, isTrue);

      final completed = TripDetail.fromJson(
        fixtureMap('live_trip_morning_completed'),
      );
      expect(completed.trip.isCompleted, isTrue);
      expect(completed.trip.completedAt, isNotNull);
      expect(completed.trip.droppedOff, 2);
    });

    test('"No one at home" keeps the child on board with a flag', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_afternoon_handover_issue'),
      );
      final entry = trip.roster.singleWhere((entry) => entry.handoverIssue);
      expect(entry.isBoarded, isTrue);
      expect(trip.onBoard, hasLength(2));
      // That home is still the next stop.
      expect(trip.nextStop?.stopType, StopType.dropoff);
      expect(trip.nextStop?.studentIds, [entry.studentId]);
      expect(trip.phase, TripPhase.delivering);
    });

    test('a safe handover records who received each child', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_afternoon_dropped'),
      );
      expect(trip.roster.map((entry) => entry.isDroppedOff), [true, true]);
      expect(trip.roster.map((entry) => entry.handoverIssue), [false, false]);
      // One was received by a person on her list, the other by the parent.
      final listed = trip.roster.firstWhere((e) => e.pickupPeople.isNotEmpty);
      expect(listed.receivedBy, 'Live Test Grandmother');
      expect(listed.pickupPeople.single.name, 'Live Test Grandmother');
      final other = trip.roster.firstWhere((e) => e.pickupPeople.isEmpty);
      expect(other.receivedBy, 'Live Test Parent');
      expect(other.receivedBy, other.parentName);
      expect(trip.nextStop, isNull);
    });

    test('the handover request sends the name of the adult, or nothing', () {
      expect(const DropOffInput().toJson(), isEmpty);
      expect(const DropOffInput(receivedBy: '  ').toJson(), isEmpty);
      expect(const DropOffInput(receivedBy: ' Kamala ').toJson(), {
        'receivedBy': 'Kamala',
      });
    });

    test('there is no handover PIN anywhere in a trip', () {
      for (final name in [
        'driver_trip_afternoon',
        'live_trip_afternoon_boarded',
        'live_trip_afternoon_dropped',
      ]) {
        final text = jsonEncode(fixture(name));
        expect(text, isNot(contains('handoverPin')), reason: name);
        expect(text, isNot(contains('"pin"')), reason: name);
      }
    });

    test('the answer to a posted position, without and with a prompt', () {
      final quiet = LocationAck.fromJson(fixtureMap('live_location_ack'));
      expect(quiet.recordedAt, isNotNull);
      expect(quiet.prompts, isEmpty);

      final arrived = LocationAck.fromJson(
        fixtureMap('live_location_ack_prompt'),
      );
      final prompt = arrived.prompts.single;
      expect(prompt.stopType, StopType.pickup);
      expect(prompt.stopName, '14 Test Road, Colombo 05');
      expect(prompt.studentIds, hasLength(1));

      // The prompt names no stop key; it is matched to the trip's stop.
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_started'),
      );
      expect(prompt.stopIn(trip)?.key, trip.stops.first.key);
    });

    test('a posted position carries speed, heading and accuracy when known', () {
      expect(
        const LocationUpdate(point: GeoPoint(6.9, 79.86)).toJson(),
        {'latitude': 6.9, 'longitude': 79.86},
      );
      expect(
        const LocationUpdate(
          point: GeoPoint(6.9, 79.86),
          speed: 8.3,
          heading: 270,
          accuracy: 12,
        ).toJson(),
        {
          'latitude': 6.9,
          'longitude': 79.86,
          'speed': 8.3,
          'heading': 270,
          'accuracy': 12,
        },
      );
    });

    test('an ARRIVAL_PROMPT event carries the same prompts', () {
      final event = TripEvent.fromJson({
        'type': 'ARRIVAL_PROMPT',
        'tripId': 33,
        'payload': fixtureMap('live_location_ack_prompt')['prompts'],
      });
      expect(ArrivalPrompt.fromEvent(event).single.stopType, StopType.pickup);
      // Any other event carries none.
      expect(
        ArrivalPrompt.fromEvent(
          TripEvent.fromJson({'type': 'ROSTER_CHANGED', 'tripId': 33}),
        ),
        isEmpty,
      );
    });
  });

  group('directions to the next stop', () {
    /// Metres of all steps together.
    double stepsOf(Directions directions) => directions.steps.fold(
      0,
      (total, step) => total + (step.distanceMeters ?? 0),
    );

    test('from where the driver sets off to the first home, turn by turn', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_started'),
      );
      final directions = Directions.fromJson(
        fixtureMap('live_directions_first_stop'),
      );
      expect(directions.roadBased, isTrue);
      // The stop itself, without the leg the trip planned to it.
      final target = directions.target!;
      expect(target.key, trip.stops.first.key);
      expect(target.stopType, StopType.pickup);
      expect(target.studentIds, trip.stops.first.studentIds);
      expect(target.road, isEmpty);
      expect(directions.summary, 'Pick up at 14 Test Road, Colombo 05');
      expect(directions.distanceMeters, 2441);
      expect(directions.minutes, 6);

      // The road starts beside the driver and ends at the stop.
      final road = directions.road;
      expect(road.length, greaterThan(50));
      expect(RoadPath.lengthOf(road), closeTo(2441, 75));
      expect(road.first.distanceTo(trip.startPoint!), lessThan(300));
      expect(road.last.distanceTo(target.point!), lessThan(300));

      // Setting off: the road to take and how long to stay on it.
      final first = directions.steps.first;
      expect(first.isDeparture, isTrue);
      expect(first.isArrival, isFalse);
      expect(first.instruction, 'Head east on 36th Lane');
      expect(first.road, '36th Lane');
      expect(first.distanceMeters, 136);
      expect(first.point, const GeoPoint(6.869123, 79.861056));
      // A turn: what to do, which way, and onto which road.
      final turn = directions.steps[1];
      expect(turn.instruction, 'Turn left onto Galle Road');
      expect(turn.maneuver, 'turn');
      expect(turn.modifier, 'left');
      expect(turn.road, 'Galle Road');
      expect(turn.distanceMeters, 1830);
      // Arriving: the last step, with nothing left to drive.
      final last = directions.steps.last;
      expect(last.isArrival, isTrue);
      expect(last.instruction, 'Arrive: the stop is on your left');
      expect(last.distanceMeters, 0);
      expect(last.point!.distanceTo(target.point!), lessThan(300));
      // The steps add up to the whole way.
      expect(stepsOf(directions), closeTo(2441, directions.steps.length));
    });

    test('after the first child got on: to the next home', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_boarded'),
      );
      final directions = Directions.fromJson(
        fixtureMap('live_directions_next_stop'),
      );
      expect(directions.target?.key, trip.nextStop?.key);
      expect(directions.target?.key, trip.stops[1].key);
      expect(directions.summary, 'Pick up at 9 Test Gardens, Colombo 05');
      expect(directions.distanceMeters, 549);
      expect(directions.minutes, 1);
      expect(directions.steps.first.instruction, startsWith('Head north on '));
      expect(directions.steps.last.isArrival, isTrue);
      // Asked from the first home, so the road begins there.
      expect(
        directions.road.first.distanceTo(trip.stops.first.point!),
        lessThan(300),
      );
    });

    test('in the afternoon, from the school to a home; some steps name '
        'no road', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_afternoon_boarded'),
      );
      final directions = Directions.fromJson(
        fixtureMap('live_directions_home'),
      );
      expect(directions.target?.key, trip.nextStop?.key);
      expect(directions.target?.stopType, StopType.dropoff);
      expect(directions.summary, 'Drop off at 14 Test Road, Colombo 05');
      // Out of the school grounds: a way without a name.
      final first = directions.steps.first;
      expect(first.isDeparture, isTrue);
      expect(first.instruction, 'Head north-east');
      expect(first.road, isNull);
      expect(first.modifier, isNull);
      final roundabout = directions.steps.firstWhere(
        (step) => step.maneuver == 'roundabout',
      );
      expect(roundabout.instruction, 'At the roundabout take the 1st exit');
      expect(roundabout.modifier, 'slight left');
      expect(directions.steps.last.instruction, startsWith('Arrive'));
      expect(stepsOf(directions), closeTo(2687, directions.steps.length));
    });

    test('every stop is done: no target, no road, no steps', () {
      final directions = Directions.fromJson(
        fixtureMap('live_directions_all_done'),
      );
      expect(directions.target, isNull);
      expect(directions.summary, 'Every stop is done. You can end the trip.');
      expect(directions.distanceMeters, 0);
      expect(directions.minutes, 0);
      expect(directions.path, isNull);
      expect(directions.road, isEmpty);
      expect(directions.steps, isEmpty);
    });

    test('straight lines only (hand-written sample)', () {
      // The routing service was reachable for every capture, so this
      // follows the server's fallback in docs/CLIENT_GUIDE.md 5a: a line
      // of two points and the two steps "head there" and "arrive".
      final directions = Directions.fromJson({
        ...fixtureMap('live_directions_first_stop'),
        'roadBased': false,
        'path': 'sq|h@{zlfNooB?',
        'steps': [
          {
            'instruction':
                'Head towards the stop (straight line: road directions are '
                'unavailable)',
            'distanceMeters': 2001.0,
            'maneuver': 'depart',
            'latitude': 6.8689,
            'longitude': 79.8611,
          },
          {
            'instruction': 'Arrive at the stop',
            'distanceMeters': 0.0,
            'maneuver': 'arrive',
            'latitude': 6.8869,
            'longitude': 79.8611,
          },
        ],
      });
      expect(directions.roadBased, isFalse);
      expect(directions.road, const [
        GeoPoint(6.8689, 79.8611),
        GeoPoint(6.8869, 79.8611),
      ]);
      expect(directions.steps, hasLength(2));
      expect(directions.steps.first.isDeparture, isTrue);
      expect(directions.steps.first.road, isNull);
      expect(directions.steps.last.isArrival, isTrue);
    });

    test('an answer that says nothing about roads counts as road based', () {
      final json = fixtureMap('live_directions_first_stop')
        ..remove('roadBased');
      expect(Directions.fromJson(json).roadBased, isTrue);
    });
  });

  group('SOS', () {
    test('a raised alert', () {
      final sos = Sos.fromJson(fixtureMap('live_sos_raised'));
      expect(sos.status, SosStatus.active);
      expect(sos.isOpen, isTrue);
      expect(sos.isAcknowledged, isFalse);
      expect(sos.sosType, SosType.breakdown);
      expect(sos.tripType, TripType.morning);
      expect(sos.studentsOnBoard, 1);
      expect(sos.parentsNotified, isFalse);
      expect(sos.point, const GeoPoint(6.8869, 79.8611));
      expect(sos.createdAt, isNotNull);
    });

    test('the trip carries its open alert', () {
      final trip = TripDetail.fromJson(
        fixtureMap('live_trip_morning_with_sos'),
      );
      expect(trip.activeSos?.isOpen, isTrue);
      expect(trip.activeSos?.tripId, trip.id);
    });

    test('a cancelled alert says how it ended', () {
      final sos = Sos.fromJson(fixtureMap('live_sos_cancelled'));
      expect(sos.status, SosStatus.cancelled);
      expect(sos.isOpen, isFalse);
      expect(sos.resolution, 'Cancelled by the driver');
      expect(sos.resolvedAt, isNotNull);
    });

    test('an SOS_UPDATED event carries the alert; other events do not', () {
      final updated = Sos.fromEvent(
        TripEvent.fromJson({
          'type': 'SOS_UPDATED',
          'tripId': 33,
          'payload': {
            ...fixtureMap('live_sos_raised'),
            'status': 'ACKNOWLEDGED',
            'acknowledgedByName': 'Admin Nimal',
          },
        }),
      );
      expect(updated?.status, SosStatus.acknowledged);
      expect(updated?.isOpen, isTrue);
      expect(updated?.isAcknowledged, isTrue);
      expect(updated?.acknowledgedByName, 'Admin Nimal');
      expect(
        Sos.fromEvent(TripEvent.fromJson({'type': 'LOCATION', 'tripId': 33})),
        isNull,
      );
    });

    test('the request sends the type, and the position only when known', () {
      expect(const SosInput(sosType: SosType.childUnwell).toJson(), {
        'sosType': 'CHILD_UNWELL',
      });
      expect(
        const SosInput(
          sosType: SosType.accident,
          point: GeoPoint(6.9, 79.86),
        ).toJson(),
        {'sosType': 'ACCIDENT', 'latitude': 6.9, 'longitude': 79.86},
      );
    });
  });

  group('earnings', () {
    test('the month\'s fees and the payouts so far', () {
      final earnings = Earnings.fromJson(fixtureMap('driver_earnings'));
      expect(earnings.month, '2026-11');
      expect(earnings.lines, hasLength(4));
      expect(earnings.paidCount, 0);
      expect(earnings.dueCount, 4);
      expect(earnings.overdueCount, 0);
      expect(earnings.unpaidCount, 4);
      expect(earnings.outstanding, 18192);
      expect(earnings.commissionRate, 0.05);
      expect(earnings.netPayout, 0);
      // October's payout is listed, November's does not exist yet.
      expect(earnings.payoutOfMonth, isNull);

      final line = earnings.lines.first;
      expect(line.studentName, 'Sanuli Perera');
      expect(line.parentName, 'Nadeesha Perera');
      expect(line.amount, 5760);
      expect(line.status, InvoiceStatus.unpaid);
      expect(line.dueDate, const Day(2026, 12, 2));
      expect(line.isPaid, isFalse);

      final payout = earnings.payouts.single;
      expect(payout.payoutMonth, '2026-10');
      expect(payout.grossAmount, 14232);
      expect(payout.commission, 711.6);
      expect(payout.netAmount, 13520.4);
      expect(payout.isPaid, isTrue);
      expect(payout.reference, 'PO-202610-0001');
      // The server masks the account number.
      expect(payout.bankAccountNo, '******4417');
    });
  });

  group('"I can\'t drive"', () {
    test('the request becomes a ticket with labelled lines', () {
      const input = LeaveRequestInput(
        reason: LeaveReason.breakdown,
        from: Day(2026, 11, 28),
        to: Day(2026, 11, 29),
        trips: TripPlan.morning,
        note: '  The gearbox is being repaired.  ',
      );
      expect(input.toTicketInput().toJson(), {
        'kind': 'SERVICE_REQUEST',
        'requestType': 'DRIVER_LEAVE',
        'subject': 'Van breakdown',
        'message':
            'Reason: Van breakdown\n'
            'Trips: Morning only\n'
            'Note: The gearbox is being repaired.',
        'dateFrom': '2026-11-28',
        'dateTo': '2026-11-29',
      });
    });

    test('the ticket the server made of it is read back', () {
      final ticket = Ticket.fromJson(fixtureMap('live_leave_ticket'));
      expect(ticket.ref, 'S-${ticket.id}');
      expect(ticket.kind, TicketKind.serviceRequest);
      expect(ticket.requestType, ServiceRequestType.driverLeave);
      expect(ticket.status, TicketStatus.open);
      // The server writes its own subject.
      expect(ticket.subject, 'Driver cannot drive');
      // Two days, as the live test asked for.
      expect(ticket.dateFrom, isNotNull);
      expect(ticket.dateTo, ticket.dateFrom!.addDays(1));

      final details = LeaveDetails.fromTicket(ticket);
      expect(details.reason, LeaveReason.plannedLeave);
      expect(details.trips, TripPlan.morning);
      expect(details.note, contains('contract test'));
    });

    test('a request written elsewhere keeps its whole text as the note', () {
      final details = LeaveDetails.fromTicket(
        Ticket.fromJson({
          ...fixtureMap('live_leave_ticket'),
          'message': 'My van is at the garage until Friday.',
        }),
      );
      expect(details.reason, isNull);
      expect(details.trips, isNull);
      expect(details.note, 'My van is at the garage until Friday.');
    });
  });

  group('notifications and refusals', () {
    test('a support notification points at its ticket', () {
      final items = asList(
        fixture('live_driver_notifications'),
        AppNotification.fromJson,
      );
      final support = items.first;
      expect(support.type, NotificationType.support);
      expect(support.refType, 'SERVICE_REQUEST');
      expect(support.refId, Ticket.fromJson(fixtureMap('live_leave_ticket')).id);
      expect(support.title, 'We received your service request');

      final approved = items.last;
      expect(approved.type, NotificationType.verification);
      expect(approved.refType, 'Driver');
    });

    // The server's refusals, as the app's typed error.
    ApiException refusal(String name) {
      final json = fixtureMap(name);
      return ApiException.fromResponse(json['status'] as int, json);
    }

    test('the bus is full', () {
      final error = refusal('live_error_bus_full');
      expect(error.kind, ApiErrorKind.conflict);
      expect(error.message, startsWith('No seats are left on the morning trip'));
    });

    test('the trip cannot end or start yet', () {
      expect(
        refusal('live_error_trip_students_waiting').message,
        '2 students have not been picked up. Mark them as boarded or not '
        'present before ending the trip.',
      );
      expect(
        refusal('live_error_trip_not_finished').message,
        '1 student is still on board. Record every drop-off before ending '
        'the trip.',
      );
      expect(
        refusal('live_error_trip_already_running').message,
        'Finish your current trip before starting another one.',
      );
    });

    test('a trip that is not in progress shares no location and gives no '
        'directions', () {
      final location = refusal('live_error_location_not_running');
      expect(location.kind, ApiErrorKind.conflict);
      expect(
        location.message,
        'Location is only shared while a trip is in progress.',
      );
      final directions = refusal('live_error_directions_not_running');
      expect(directions.kind, ApiErrorKind.conflict);
      expect(
        directions.message,
        'Directions are available while the trip is in progress.',
      );
    });

    test('an upload that is too large or of the wrong type', () {
      final tooLarge = refusal('live_error_upload_too_large');
      expect(tooLarge.statusCode, 413);
      expect(tooLarge.message, 'The file is too large. The limit is 5 MB.');
      expect(
        refusal('live_error_upload_wrong_type').message,
        'Only PDF, JPG and PNG files are accepted',
      );
    });

    test('an invalid vehicle names the fields', () {
      final error = refusal('live_error_vehicle_invalid');
      expect(error.fieldErrors, {
        'registrationNo': 'Enter the number plate',
        'capacity': 'Enter the number of student seats',
      });
    });

    test('documents sent for review too early', () {
      expect(
        refusal('live_error_submit_incomplete').message,
        startsWith('Upload these documents first:'),
      );
    });
  });
}
