import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/models/absence.dart';
import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/models/attendance.dart';
import 'package:novasys_mobile/models/billing.dart';
import 'package:novasys_mobile/models/driver.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/models/payment_options.dart';
import 'package:novasys_mobile/models/school.dart';
import 'package:novasys_mobile/models/student.dart';
import 'package:novasys_mobile/models/support.dart';
import 'package:novasys_mobile/models/tracking.dart';
import 'package:novasys_mobile/models/transport_request.dart';
import 'package:novasys_mobile/models/user.dart';

import '../support/contract.dart';
import '../support/fixtures.dart';

/// Every test here parses a JSON file captured from the running backend
/// (test/fixtures), unless its name says the sample was written by hand.
void main() {
  group('account', () {
    test('sign-in answer', () {
      final session = AuthSession.fromJson(fixtureMap('login'));
      expect(session.token, 'FIXTURE.TOKEN');
      expect(session.expiresInMinutes, 10080);
      expect(session.user.id, 8);
      expect(session.user.fullName, 'Nadeesha Perera');
      expect(session.user.role, UserRole.parent);
      expect(session.user.status, AccountStatus.active);
      expect(session.user.parentId, 1);
      expect(session.user.driverId, isNull);
    });

    test('profile', () {
      final user = User.fromJson(fixtureMap('me'));
      expect(user.phone, '+94771234567');
      expect(user.email, 'nadeesha.p@example.com');
      expect(user.address, '42 Lake Drive, Rajagiriya');
      expect(user.suspended, isFalse);
      // The app is in English only: the account carries no language.
      expect(fixtureMap('me').containsKey('language'), isFalse);
      expect(user.toJson().containsKey('language'), isFalse);
    });

    test('a profile change sends the name, email and address only', () {
      const input = ProfileInput(
        fullName: 'Nadeesha Perera',
        email: 'nadeesha.p@example.com',
      );
      expect(input.toJson(), {
        'fullName': 'Nadeesha Perera',
        'email': 'nadeesha.p@example.com',
      });
    });

    test('registration request leaves out what was not filled in', () {
      const input = RegisterInput(
        role: UserRole.parent,
        fullName: 'Test Parent',
        phone: '+94770000001',
        password: 'Parent@123',
      );
      expect(input.toJson(), {
        'role': 'PARENT',
        'fullName': 'Test Parent',
        'phone': '+94770000001',
        'password': 'Parent@123',
      });
    });
  });

  group('children', () {
    test('list of children', () {
      final students = asList(fixture('students'), Student.fromJson);
      expect(students, hasLength(2));

      final sanuli = students.firstWhere((s) => s.id == 1);
      expect(sanuli.fullName, 'Sanuli Perera');
      expect(sanuli.firstName, 'Sanuli');
      expect(sanuli.dateOfBirth, const Day(2016, 3, 14));
      expect(sanuli.grade, 'Grade 5 - B');
      expect(sanuli.allergies, 'Peanuts (severe)');
      // There is no handover PIN any more, in the answer or in the model.
      expect(fixture('students').toString(), isNot(contains('handoverPin')));
      expect(sanuli.toJson().containsKey('handoverPin'), isFalse);
      expect(sanuli.pickupPeople, hasLength(3));
      expect(sanuli.pickupPeople.first.relation, 'Mother');
      expect(sanuli.pickupPoint, const GeoPoint(6.908, 79.8975));
      expect(sanuli.school?.name, 'Visakha Vidyalaya');
      expect(sanuli.school?.morningBell, const ClockTime(7, 30));

      expect(sanuli.hasDriver, isTrue);
      final assignment = sanuli.assignment!;
      expect(assignment.driverName, 'Ruwan Jayasinghe');
      expect(assignment.driverPhone, '+94712345001');
      expect(assignment.plan, TripPlan.both);
      expect(assignment.monthlyFee, 5760.0);
      expect(assignment.startDate, const Day(2026, 9, 25));
      expect(assignment.driverRating, 4.7);
    });

    test('one child', () {
      final student = Student.fromJson(fixtureMap('student_detail'));
      expect(student.emergencyContactName, 'Sunil Perera');
      expect(student.medicalNotes, 'Mild asthma - inhaler in bag');
    });

    test('the edit form sends back what the child has', () {
      final student = Student.fromJson(fixtureMap('student_detail'));
      final json = StudentInput.fromStudent(student).toJson();
      expect(json['fullName'], 'Sanuli Perera');
      expect(json['schoolId'], 1);
      expect(json['dateOfBirth'], '2016-03-14');
      expect(json['pickupLatitude'], 6.908);
    });

    test('schools', () {
      final schools = asList(fixture('schools'), School.fromJson);
      expect(schools.map((s) => s.name), contains("St. Bridget's Convent"));
      final bridgets = schools.firstWhere((s) => s.id == 3);
      expect(bridgets.afternoonClose, const ClockTime(13, 45));
      expect(bridgets.location, const GeoPoint(6.9087, 79.864));
    });

    test('business rules', () {
      final rules = ServerSettings.fromJson(fixtureMap('settings'));
      expect(rules.timezone, 'Asia/Colombo');
      expect(rules.morningAbsenceCutoff, const ClockTime(6, 0));
      expect(rules.afternoonAbsenceCutoff, const ClockTime(11, 0));
      expect(rules.staleLocationSeconds, 60);
      expect(rules.oneWayFactor, 0.6);
      expect(rules.paymentDueDay, 10);
      expect(rules.weekendTrips, isTrue);
    });

    test('business rules fall back to the documented defaults', () {
      final rules = ServerSettings.fromJson(const {});
      expect(rules.morningAbsenceCutoff, const ClockTime(6, 0));
      expect(rules.afternoonAbsenceCutoff, const ClockTime(11, 0));
      expect(rules.staleLocationSeconds, 60);
    });
  });

  group('drivers and requests', () {
    test('driver search results', () {
      final drivers = asList(fixture('drivers_nearest'), DriverCard.fromJson);
      expect(drivers, hasLength(2));
      final ruwan = drivers.first;
      expect(ruwan.fullName, 'Ruwan Jayasinghe');
      expect(ruwan.ratingAverage, 4.7);
      expect(ruwan.ratingCount, 3);
      expect(ruwan.hasReviews, isTrue);
      expect(ruwan.seatsLeft, 10);
      expect(ruwan.isFull, isFalse);
      expect(ruwan.distanceKm, 0.4);
      expect(ruwan.estimatedMonthlyFee, 5760.0);
      expect(ruwan.vehicle?.registrationNo, 'WP PH-4521');
      expect(ruwan.vehicle?.airConditioned, isTrue);
      expect(ruwan.vehicle?.status, VehicleStatus.active);
      expect(ruwan.schools.map((s) => s.name), contains('Royal College'));
      // One-way plans cost the full fee times the factor from /api/settings.
      expect(ruwan.feeFor(TripPlan.both, 0.6), 5760.0);
      expect(ruwan.feeFor(TripPlan.morning, 0.6), closeTo(3456.0, 0.001));
    });

    test('driver profile with reviews', () {
      final profile = DriverPublic.fromJson(fixtureMap('driver_public'));
      expect(profile.driver.id, 1);
      expect(profile.reviews, hasLength(3));
      expect(profile.reviews.first.stars, 5);
      expect(profile.reviews.first.parentName, 'Nadeesha');
      expect(profile.reviews.first.ratingPeriod, '2026-10');
    });

    test('seat requests', () {
      final requests = asList(
        fixture('requests_pending'),
        TransportRequest.fromJson,
      );
      final request = requests.single;
      expect(request.status, RequestStatus.pending);
      expect(request.isPending, isTrue);
      expect(request.plan, TripPlan.both);
      expect(request.monthlyFee, 7080.0);
      expect(request.distanceKm, 5.9);
      expect(request.studentName, 'Amaya Silva');
      expect(request.driverName, 'Ruwan Jayasinghe');
      expect(request.decidedAt, isNull);
      expect(request.createdAt?.isUtc, isTrue);
    });

    test('a new seat request as JSON', () {
      const input = SeatRequestInput(
        studentId: 5,
        driverId: 1,
        plan: TripPlan.morning,
      );
      expect(input.toJson(), {
        'studentId': 5,
        'driverId': 1,
        'plan': 'MORNING',
      });
    });
  });

  group('tracking', () {
    test('a trip that has not started', () {
      final tracking = Tracking.fromJson(fixtureMap('tracking_scheduled'));
      expect(tracking.studentId, 1);
      expect(tracking.hasDriver, isTrue);
      expect(tracking.trip?.status, TripStatus.scheduled);
      expect(tracking.trip?.tripType, TripType.morning);
      expect(tracking.trip?.scheduledStart, const ClockTime(6, 15));
      expect(tracking.trip?.tripDate, const Day(2026, 11, 25));
      expect(tracking.tripRunning, isFalse);
      expect(tracking.attendanceStatus, AttendanceStatus.expected);
      expect(tracking.lastLocation, isNull);
      expect(tracking.live, isFalse);
      // Only the child's own two stops, and never a road: the path would
      // show where the other families live.
      expect(tracking.stops, hasLength(2));
      expect(tracking.homeStop?.stopType, StopType.pickup);
      expect(tracking.homeStop?.name, '42 Lake Drive, Rajagiriya');
      expect(tracking.schoolStop?.name, 'Visakha Vidyalaya');
      expect(tracking.stops.every((stop) => stop.road.isEmpty), isTrue);
      // In the morning the van comes to the child's home first.
      expect(tracking.childStop?.isSchool, isFalse);
      expect(tracking.statusText, 'The morning trip starts at 06:15.');
    });

    test('a child without a driver', () {
      final tracking = Tracking.fromJson(fixtureMap('tracking_no_driver'));
      expect(tracking.hasDriver, isFalse);
      expect(tracking.trip, isNull);
      expect(tracking.stops, isEmpty);
      expect(tracking.statusText, contains('does not have a driver yet'));
    });

    test('a running trip (hand-written from docs/API.md: the demo data '
        'had no trip in progress when the fixtures were captured)', () {
      final tracking = Tracking.fromJson(
        fixtureWith('tracking_scheduled', {
          'trip': {
            'status': 'IN_PROGRESS',
            'startedAt': '2026-11-25T00:46:00Z',
          },
          'attendanceStatus': 'BOARDED',
          'boardedAt': '2026-11-25T01:05:00Z',
          'lastLocation': {
            'latitude': 6.9001,
            'longitude': 79.8702,
            'speed': 8.4,
            'heading': 92.0,
            'recordedAt': '2026-11-25T01:09:52Z',
          },
          'live': true,
          'secondsSinceUpdate': 8,
          'etaMinutes': 12,
        }),
      );
      expect(tracking.tripRunning, isTrue);
      expect(tracking.attendanceStatus, AttendanceStatus.boarded);
      expect(tracking.lastLocation?.point, const GeoPoint(6.9001, 79.8702));
      expect(tracking.lastLocation?.speed, 8.4);
      expect(tracking.secondsSinceUpdate, 8);
      expect(tracking.etaMinutes, 12);
    });

    test('live events (hand-written from docs/API.md)', () {
      final location = TripEvent.fromJson(const {
        'type': 'LOCATION',
        'tripId': 2,
        'payload': {
          'latitude': 6.9,
          'longitude': 79.87,
          'recordedAt': '2026-11-25T08:10:00Z',
        },
        'at': '2026-11-25T08:10:00Z',
      });
      expect(location.type, TripEventType.location);
      expect(location.tripId, 2);
      expect(location.location?.latitude, 6.9);
      expect(location.trip, isNull);

      final status = TripEvent.fromJson(const {
        'type': 'TRIP_STATUS',
        'tripId': 2,
        'payload': {'id': 2, 'status': 'COMPLETED'},
      });
      expect(status.trip?.status, TripStatus.completed);
      expect(status.location, isNull);
    });

    test('attendance month', () {
      final month = AttendanceMonth.fromJson(fixtureMap('attendance_month'));
      expect(month.month, '2026-11');
      expect(month.daysTravelled, 5);
      expect(month.daysAbsent, 0);
      expect(month.entries, hasLength(12));
      // Day by day, the morning trip before the afternoon one.
      final [morning, afternoon, ...] = month.entries;
      expect(morning.date, const Day(2026, 11, 18));
      expect(morning.tripType, TripType.morning);
      expect(morning.status, AttendanceStatus.droppedOff);
      expect(morning.travelled, isTrue);
      expect(morning.receivedBy, isNull, reason: 'dropped at school');
      expect(afternoon.date, const Day(2026, 11, 18));
      expect(afternoon.tripType, TripType.afternoon);
      // Who received the child at home.
      expect(afternoon.receivedBy, 'Parent');
      expect(month.entries.last.status, AttendanceStatus.expected);
      expect(month.entries.last.travelled, isFalse);
    });

    test('absence (hand-written from docs/API.md: reporting one needs a '
        'driver, so it cannot be captured read-only)', () {
      final absence = Absence.fromJson(const {
        'id': 7,
        'studentId': 1,
        'studentName': 'Sanuli Perera',
        'date': '2026-11-26',
        'scope': 'MORNING',
        'reason': 'Sick',
        'status': 'ACTIVE',
        'canCancel': true,
        'createdAt': '2026-11-25T02:00:00Z',
      });
      expect(absence.date, const Day(2026, 11, 26));
      expect(absence.scope, TripPlan.morning);
      expect(absence.isActive, isTrue);
      expect(absence.canCancel, isTrue);

      const input = AbsenceInput(
        studentId: 1,
        date: Day(2026, 11, 26),
        scope: TripPlan.both,
      );
      expect(input.toJson(), {
        'studentId': 1,
        'date': '2026-11-26',
        'scope': 'BOTH',
      });
    });
  });

  group('payments', () {
    test('invoices', () {
      final invoices = asList(fixture('invoices'), Invoice.fromJson);
      expect(invoices, hasLength(3));
      final current = invoices.first;
      expect(current.invoiceNo, 'INV-202611-00001');
      expect(current.billingMonth, '2026-11');
      expect(current.amount, 10560.0);
      expect(current.dueDate, const Day(2026, 12, 2));
      expect(current.status, InvoiceStatus.unpaid);
      expect(current.isPayable, isTrue);
      expect(current.lines, hasLength(2));
      expect(
        current.lines.first.description,
        'Sanuli Perera - both trips with Ruwan Jayasinghe',
      );
      expect(current.lines.first.amount, 5760.0);

      final paid = invoices[1];
      expect(paid.status, InvoiceStatus.paid);
      expect(paid.isPayable, isFalse);
      expect(paid.paidAt, DateTime.utc(2026, 10, 8, 5, 12));
    });

    test('an overdue invoice can still be paid', () {
      final invoices = asList(fixture('invoices_overdue'), Invoice.fromJson);
      final overdue = invoices.firstWhere((i) => i.isOverdue);
      expect(overdue.invoiceNo, 'INV-202610-00002');
      expect(overdue.isPayable, isTrue);
    });

    test('payment history: each payment says what it was paid with', () {
      final payments = asList(fixture('payments'), Payment.fromJson);
      expect(payments, hasLength(2));
      expect(payments.first.succeeded, isTrue);
      expect(payments.first.method, PaymentMethod.card);
      expect(payments.first.methodDetail, 'Card ending 4242');
      expect(payments.first.receiptNo, 'RCP-000002');
      expect(payments.first.invoiceId, 6);
    });

    test('receipt', () {
      final receipt = Receipt.fromJson(fixtureMap('receipt'));
      expect(receipt.receiptNo, 'RCP-000002');
      expect(receipt.amount, 10560.0);
      expect(receipt.method, PaymentMethod.card);
      expect(receipt.methodDetail, 'Card ending 4242');
      expect(receipt.parentName, 'Nadeesha Perera');
      expect(receipt.lines, hasLength(2));
      expect(receipt.paidAt, DateTime.utc(2026, 10, 8, 5, 12));
    });

    test('the ways of paying: card, online banking and mobile wallet, '
        'with the banks, the wallets and the test cards of the server', () {
      final options = PaymentOptions.fromJson(fixtureMap('payment_options'));
      expect(options.demo, isTrue);
      expect(
        options.notice,
        'Demo mode: no real payment is taken. Use the test cards below, '
        'never a real card.',
      );
      expect(options.methods.map((o) => o.method), [
        PaymentMethod.card,
        PaymentMethod.onlineBanking,
        PaymentMethod.mobileWallet,
      ]);
      expect(options.usable, hasLength(3));

      final card = options.option(PaymentMethod.card)!;
      expect(card.label, 'Debit / credit card');
      expect(card.description, 'Visa or Mastercard');
      expect(card.providers, isEmpty);

      final banks = options.option(PaymentMethod.onlineBanking)!.providers;
      expect(banks, hasLength(8));
      expect(banks.first, 'Bank of Ceylon');
      expect(banks, contains("People's Bank"));
      expect(options.option(PaymentMethod.mobileWallet)!.providers, [
        'eZ Cash',
        'mCash',
        'FriMi',
        'Genie',
      ]);

      final [approved, declined] = options.testCards;
      expect(approved.number, '4242 4242 4242 4242');
      expect(approved.outcome, PaymentStatus.success);
      expect(approved.approves, isTrue);
      expect(approved.label, 'Payment approved');
      expect(declined.number, '4000 0000 0000 0002');
      expect(declined.outcome, PaymentStatus.failed);
      expect(declined.approves, isFalse);
      expect(declined.label, 'Payment declined');
    });

    test('a way of paying this version does not know is left out of the '
        'checkout (hand-written)', () {
      final options = PaymentOptions.fromJson(const {
        'methods': [
          {'method': 'CRYPTO', 'label': 'Crypto', 'providers': <String>[]},
          {'method': 'CARD', 'label': 'Debit / credit card'},
        ],
      });
      expect(options.methods, hasLength(2));
      expect(options.usable.single.method, PaymentMethod.card);
      expect(options.option(PaymentMethod.mobileWallet), isNull);
      expect(options.demo, isFalse);
      expect(options.testCards, isEmpty);
    });

    test('a declined payment is an ordinary answer: FAILED, with the '
        'reason and no receipt', () {
      final declined = Payment.fromJson(fixtureMap('live_payment_declined'));
      expect(declined.status, PaymentStatus.failed);
      expect(declined.succeeded, isFalse);
      expect(declined.method, PaymentMethod.card);
      expect(declined.methodDetail, 'Card ending 0002');
      expect(
        declined.failureReason,
        'Your bank declined the payment. No money was taken.',
      );
      expect(declined.receiptNo, isNull);
      expect(declined.amount, greaterThan(0));
    });

    test('an approved payment has a receipt number; the history then lists '
        'both attempts, the newest first', () {
      final approved = Payment.fromJson(fixtureMap('live_payment_approved'));
      expect(approved.succeeded, isTrue);
      expect(approved.methodDetail, 'Card ending 4242');
      expect(approved.receiptNo, matches(RegExp(r'^RCP-\d{6}$')));
      expect(approved.failureReason, isNull);
      expect(approved.parentName, 'Live Test Payer');

      final declined = Payment.fromJson(fixtureMap('live_payment_declined'));
      final history = asList(fixture('live_payments'), Payment.fromJson);
      expect(history.map((p) => p.id), [approved.id, declined.id]);
      expect(history.map((p) => p.status), [
        PaymentStatus.success,
        PaymentStatus.failed,
      ]);

      final receipt = Receipt.fromJson(fixtureMap('live_receipt'));
      expect(receipt.receiptNo, approved.receiptNo);
      expect(receipt.amount, approved.amount);
      expect(receipt.methodDetail, approved.methodDetail);
      expect(receipt.invoiceNo, approved.invoiceNo);
      expect(
        receipt.lines.single.description,
        'Live Test Child - both trips with Live Test Driver',
      );
    });

    test('what the server refuses: a card payment without its digits, wrong '
        'digits, no bank, and an invoice that is already paid', () {
      ApiException refusal(int status, String name) =>
          ApiException.fromResponse(status, fixture(name));

      final noCard = refusal(400, 'live_error_payment_card_missing');
      expect(noCard.kind, ApiErrorKind.badRequest);
      expect(noCard.message, 'Enter the card number.');
      expect(noCard.fieldErrors, isEmpty);

      // Anything but four digits is a field error, so it goes under the
      // card number on the form.
      final digits = refusal(400, 'live_error_payment_card_digits');
      expect(digits.message, 'Please correct the highlighted fields');
      expect(digits.fieldErrors, {'cardLast4': 'Enter a valid card number'});

      final noBank = refusal(400, 'live_error_payment_bank_missing');
      expect(noBank.message, 'Choose your bank from the list.');
      expect(noBank.fieldErrors, isEmpty);

      final paid = refusal(409, 'live_error_invoice_already_paid');
      expect(paid.kind, ApiErrorKind.conflict);
      expect(paid.message, 'This invoice has already been paid.');
    });

    test('a payment request as JSON: the last four digits of a card, or '
        'the bank or wallet, and never a card number', () {
      const card = PayInput(method: PaymentMethod.card, cardLast4: '4242');
      expect(card.toJson(), {
        'method': 'CARD',
        'cardLast4': '4242',
        'simulateFailure': false,
      });

      const bank = PayInput(
        method: PaymentMethod.onlineBanking,
        provider: 'Sampath Bank',
        simulateFailure: true,
      );
      expect(bank.toJson(), {
        'method': 'ONLINE_BANKING',
        'provider': 'Sampath Bank',
        'simulateFailure': true,
      });

      const wallet = PayInput(
        method: PaymentMethod.mobileWallet,
        provider: 'eZ Cash',
      );
      expect(wallet.toJson(), {
        'method': 'MOBILE_WALLET',
        'provider': 'eZ Cash',
        'simulateFailure': false,
      });
    });
  });

  group('alerts and support', () {
    test('notifications', () {
      final items = asList(fixture('notifications'), AppNotification.fromJson);
      final item = items.single;
      expect(item.type, NotificationType.payment);
      expect(item.title, 'Payment due in 7 days');
      expect(item.read, isFalse);
      expect(item.refType, 'Invoice');
      expect(item.refId, 1);
      expect(item.markedRead().read, isTrue);
    });

    test('unread count', () {
      expect(asInt(fixtureMap('unread_count')['count']), 1);
    });

    test('tickets', () {
      final tickets = asList(fixture('tickets'), Ticket.fromJson);
      expect(tickets, hasLength(2));

      final request = tickets.firstWhere((t) => t.ref == 'S-1');
      expect(request.kind, TicketKind.serviceRequest);
      expect(request.isComplaint, isFalse);
      expect(request.requestType, ServiceRequestType.pickupChange);
      expect(request.status, TicketStatus.resolved);
      expect(request.response, startsWith('Done.'));
      expect(request.respondedByName, 'Shehani Wijesinghe');
      expect(request.studentName, 'Kavin Perera');

      final complaint = tickets.firstWhere((t) => t.ref == 'C-1');
      expect(complaint.isComplaint, isTrue);
      expect(complaint.category, 'Driver & route');
      expect(complaint.status, TicketStatus.inProgress);
      expect(complaint.againstDriverName, 'Ruwan Jayasinghe');
    });

    test('assistant reply', () {
      final reply = ChatReply.fromJson(fixtureMap('chat_reply'));
      expect(reply.reply, contains('Driver changes'));
      expect(reply.suggestions, ['Change driver', 'Talk to an admin']);
      expect(reply.escalate, isTrue);
    });

    test('a new ticket as JSON', () {
      const input = TicketInput(
        kind: TicketKind.serviceRequest,
        message: 'Please call me',
        requestType: ServiceRequestType.adminAssistance,
        dateFrom: Day(2026, 12, 1),
      );
      expect(input.toJson(), {
        'kind': 'SERVICE_REQUEST',
        'message': 'Please call me',
        'requestType': 'ADMIN_ASSISTANCE',
        'dateFrom': '2026-12-01',
      });
    });
  });

  group('errors', () {
    test('wrong password', () {
      final error = ApiException.fromResponse(
        401,
        fixture('error_unauthorized'),
      );
      expect(error.kind, ApiErrorKind.unauthorized);
      expect(error.statusCode, 401);
      expect(error.message, 'Incorrect mobile number, email or password');
      expect(error.fieldErrors, isEmpty);
    });

    test('validation errors name the fields', () {
      final error = ApiException.fromResponse(400, fixture('error_validation'));
      expect(error.kind, ApiErrorKind.badRequest);
      expect(error.message, 'Please correct the highlighted fields');
      expect(error.fieldErrors, {
        'fullName': 'Enter your full name',
        'password': 'Password must be 8 to 72 characters',
        'phone': 'Enter a valid mobile number',
      });
    });

    test('a reply without a body still gives a typed error', () {
      final error = ApiException.fromResponse(503, null);
      expect(error.kind, ApiErrorKind.server);
      expect(error.message, isNull);
    });
  });

  group('robustness', () {
    test('a value the app does not know becomes null instead of crashing', () {
      final student = Student.fromJson(
        fixtureWith('student_detail', {
          'assignment': {'plan': 'WEEKENDS_ONLY'},
        }),
      );
      expect(student.assignment?.plan, isNull);
      expect(parseWire(TripStatus.values, 'PAUSED'), isNull);
      expect(parseWire(TripStatus.values, null), isNull);
    });

    test('missing fields never throw', () {
      expect(Student.fromJson(const {}).fullName, '');
      expect(Tracking.fromJson(const {}).stops, isEmpty);
      expect(Invoice.fromJson(const {}).lines, isEmpty);
      expect(Ticket.fromJson(const {}).ref, '');
      expect(User.fromJson(const {}).role, isNull);
    });

    test('numbers sent as text or as whole numbers are accepted', () {
      expect(asDouble(5760), 5760.0);
      expect(asDouble('10560.00'), 10560.0);
      expect(asInt(3.0), 3);
      expect(asInstant('not a date'), isNull);
    });
  });

  // For each captured answer: parse it, turn the model back into JSON and
  // check that every field the server sent is still there. This fails
  // when a model has no property for a field, or did not understand its
  // value. The live contract test repeats it against a running server.
  group('the models keep every field the server sends', () {
    final answers =
        <String, Map<String, dynamic> Function(Map<String, dynamic>)>{
          'me': (json) => User.fromJson(json).toJson(),
          'schools': (json) => School.fromJson(json).toJson(),
          'students': (json) => Student.fromJson(json).toJson(),
          'student_detail': (json) => Student.fromJson(json).toJson(),
          'tracking_scheduled': (json) => Tracking.fromJson(json).toJson(),
          'tracking_no_driver': (json) => Tracking.fromJson(json).toJson(),
          'attendance_month': (json) => AttendanceMonth.fromJson(json).toJson(),
          'drivers_nearest': (json) => DriverCard.fromJson(json).toJson(),
          'driver_public': (json) => DriverPublic.fromJson(json).toJson(),
          'requests_pending': (json) =>
              TransportRequest.fromJson(json).toJson(),
          'invoices': (json) => Invoice.fromJson(json).toJson(),
          'invoices_overdue': (json) => Invoice.fromJson(json).toJson(),
          'payment_options': (json) => PaymentOptions.fromJson(json).toJson(),
          'payments': (json) => Payment.fromJson(json).toJson(),
          'receipt': (json) => Receipt.fromJson(json).toJson(),
          'live_payment_declined': (json) => Payment.fromJson(json).toJson(),
          'live_payment_approved': (json) => Payment.fromJson(json).toJson(),
          'live_payments': (json) => Payment.fromJson(json).toJson(),
          'live_receipt': (json) => Receipt.fromJson(json).toJson(),
          'notifications': (json) => AppNotification.fromJson(json).toJson(),
          'tickets': (json) => Ticket.fromJson(json).toJson(),
          'chat_reply': (json) => ChatReply.fromJson(json).toJson(),
        };

    for (final MapEntry(key: name, value: roundTrip) in answers.entries) {
      test('$name.json', () {
        expect(lostInAnswer(fixture(name), roundTrip, name), isEmpty);
      });
    }

    test('the sign-in answer', () {
      final sent = fixtureMap('login');
      expect(
        lostFields(
          sent['user'],
          AuthSession.fromJson(sent).user.toJson(),
          'login.user',
        ),
        isEmpty,
      );
    });

    test('the check itself notices a dropped field and an unknown value', () {
      expect(
        lostInAnswer(
          fixtureWith('student_detail', {
            'bloodGroup': 'O+',
            'assignment': {'plan': 'WEEKENDS_ONLY'},
          }),
          (json) => Student.fromJson(json).toJson(),
          'student',
        ),
        {'student.bloodGroup', 'student.assignment.plan'},
      );
    });
  });
}
