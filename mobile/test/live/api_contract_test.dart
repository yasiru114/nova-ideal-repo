// A contract test against the REAL backend: the app's own ApiClient and
// API classes call a running server, and every answer is parsed into the
// app's models.
//
// It is skipped unless the environment variable NOVASYS_LIVE is 1:
//
//   $env:NOVASYS_LIVE = '1'; flutter test test/live      (PowerShell)
//   NOVASYS_LIVE=1 flutter test test/live                (bash)
//
// The server address is http://localhost:8085 unless NOVASYS_API_BASE_URL
// says otherwise.
//
// Rules this file follows, because the backend is shared:
//  * the demo parent is only read from, never written to;
//  * everything that writes is done by accounts registered a moment ago
//    with random phone numbers: parents and, for the payments, one driver
//    who gives their children a seat;
//  * the administrator signs in for one thing only: approving that driver.
//
// With NOVASYS_CAPTURE=1 the answers to the payment requests are also
// saved into test/fixtures (names starting with `live_`).
//
// This file must NOT call TestWidgetsFlutterBinding.ensureInitialized():
// the widget-test binding blocks real HTTP. That is also why it uses
// plain test() and never testWidgets().
import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/alert_links.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/core/utils/card_rules.dart';
import 'package:novasys_mobile/models/absence.dart';
import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/models/attendance.dart';
import 'package:novasys_mobile/models/billing.dart';
import 'package:novasys_mobile/models/driver.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/models/payment_options.dart';
import 'package:novasys_mobile/models/school.dart';
import 'package:novasys_mobile/models/student.dart';
import 'package:novasys_mobile/models/support.dart';
import 'package:novasys_mobile/models/tracking.dart';
import 'package:novasys_mobile/models/transport_request.dart';
import 'package:novasys_mobile/models/user.dart';
import 'package:novasys_mobile/services/absences_api.dart';
import 'package:novasys_mobile/services/api_client.dart';
import 'package:novasys_mobile/services/auth_api.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/driver_earnings_api.dart';
import 'package:novasys_mobile/services/driver_requests_api.dart';
import 'package:novasys_mobile/services/drivers_api.dart';
import 'package:novasys_mobile/services/notifications_api.dart';
import 'package:novasys_mobile/services/payments_api.dart';
import 'package:novasys_mobile/services/realtime_service.dart';
import 'package:novasys_mobile/services/requests_api.dart';
import 'package:novasys_mobile/services/students_api.dart';
import 'package:novasys_mobile/services/support_api.dart';
import 'package:novasys_mobile/services/tracking_api.dart';

import '../support/live.dart';

const String demoParentPhone = '+94771234567';
const String demoParentPassword = 'Parent@123';

void main() {
  final skip = skipUnlessLive;

  group('demo parent (read only)', skip: skip, () {
    late ApiClient client;
    late AuthSession session;
    late List<Student> children;

    setUpAll(() async {
      client = newClient();
      session = await AuthApi(client)
          .login(demoParentPhone, demoParentPassword);
      client.setToken(session.token);
      children = await StudentsApi(client).list();
    });

    tearDownAll(() => client.close());

    test('GET /api/health: the server is up', () async {
      expect(await CommonApi(newClient()).isHealthy(), isTrue);
    });

    test('POST /api/auth/login: a token and the parent account', () {
      expect(session.token, isNotEmpty);
      expect(session.expiresInMinutes, greaterThan(0));
      expect(session.user.role, UserRole.parent);
      expect(session.user.phone, demoParentPhone);
      expect(session.user.fullName, isNotEmpty);
      expect(session.user.status, AccountStatus.active);
    });

    test('GET /api/auth/me', () async {
      final me = await AuthApi(client).me();
      expect(me.id, session.user.id);
      expect(me.role, UserRole.parent);
      expect(me.phone, demoParentPhone);
      expect(me.parentId, isNotNull);
      await expectNothingLost(
        client,
        '/api/auth/me',
        (json) => User.fromJson(json).toJson(),
      );
      // The app is English only: an account has no language.
      final sent = asMap(await client.get('/api/auth/me'));
      expect(sent.containsKey('language'), isFalse);
    });

    test('GET /api/settings: the business rules', () async {
      final rules = await CommonApi(client).settings();
      expect(rules.timezone, 'Asia/Colombo');
      expect(rules.morningAbsenceCutoff.hour, inInclusiveRange(0, 23));
      expect(rules.afternoonAbsenceCutoff.hour, inInclusiveRange(0, 23));
      expect(rules.staleLocationSeconds, greaterThan(0));
      expect(rules.oneWayFactor, inExclusiveRange(0, 1.0001));
      expect(rules.paymentDueDay, inInclusiveRange(1, 28));
      // The model falls back to defaults when a setting is missing, so
      // check that the server really sends each one the app reads.
      final sent = asMap(await client.get('/api/settings'));
      expect(
        sent.keys,
        containsAll(<String>[
          'timezone',
          'morningAbsenceCutoff',
          'afternoonAbsenceCutoff',
          'staleLocationSeconds',
          'oneWayFactor',
          'paymentDueDay',
          'weekendTrips',
        ]),
      );
      expect(
        ServerSettings.fromJson(sent).morningAbsenceCutoff,
        ClockTime.tryParse(sent['morningAbsenceCutoff']),
      );
    });

    test('GET /api/schools', () async {
      final schools = await CommonApi(client).schools();
      expect(schools, isNotEmpty);
      for (final school in schools) {
        expect(school.id, greaterThan(0));
        expect(school.name, isNotEmpty);
        expect(school.location, isNotNull, reason: school.name);
        expect(school.morningBell, isNotNull, reason: school.name);
        expect(school.afternoonClose, isNotNull, reason: school.name);
      }
      await expectNothingLost(
        client,
        '/api/schools',
        (json) => School.fromJson(json).toJson(),
      );
    });

    test('GET /api/parent/students and /{id}', () async {
      expect(children, isNotEmpty);
      for (final listed in children) {
        final child = await StudentsApi(client).get(listed.id);
        expect(child.id, listed.id);
        expect(child.fullName, listed.fullName);
        expect(child.school, isNotNull, reason: child.fullName);
        expect(child.pickupPoint, isNotNull, reason: child.fullName);
        final seat = child.assignment;
        if (seat != null) {
          expect(seat.driverId, isNotNull);
          expect(seat.driverName, isNotEmpty);
          expect(seat.plan, isNotNull, reason: 'a plan the app knows');
          expect(seat.monthlyFee, greaterThan(0));
        }
        await expectNothingLost(
          client,
          '/api/parent/students/${child.id}',
          (json) => Student.fromJson(json).toJson(),
        );
      }
      await expectNothingLost(
        client,
        '/api/parent/students',
        (json) => Student.fromJson(json).toJson(),
      );
      // The handover PIN was removed: no child carries one.
      for (final sent in asList(
        await client.get('/api/parent/students'),
        (json) => json,
      )) {
        expect(sent.containsKey('handoverPin'), isFalse);
      }
    });

    test('GET /api/parent/students/{id}/tracking', () async {
      for (final child in children) {
        final tracking = await TrackingApi(client).tracking(child.id);
        expect(tracking.studentId, child.id);
        expect(tracking.hasDriver, child.hasDriver);
        final trip = tracking.trip;
        if (trip != null) {
          expect(trip.id, greaterThan(0));
          expect(trip.tripType, isNotNull, reason: 'a trip type the app knows');
          expect(trip.status, isNotNull, reason: 'a status the app knows');
          expect(trip.tripDate, isNotNull);
          expect(tracking.attendanceStatus, isNotNull);
        }
        for (final stop in tracking.stops) {
          expect(stop.stopType, isNotNull, reason: 'a stop type the app knows');
          expect(stop.point, isNotNull);
        }
        if (tracking.live) {
          expect(tracking.lastLocation, isNotNull);
          expect(tracking.secondsSinceUpdate, isNotNull);
        }
        await expectNothingLost(
          client,
          '/api/parent/students/${child.id}/tracking',
          (json) => Tracking.fromJson(json).toJson(),
        );
      }
    });

    test('GET /api/parent/students/{id}/attendance, two months', () async {
      final today = ColomboTime.today();
      final thisMonth = Month(today.year, today.month);
      for (final child in children) {
        for (final month in [thisMonth, thisMonth.previous]) {
          final result = await TrackingApi(client).attendance(child.id, month);
          expect(result.month, month.toIso());
          expect(result.daysTravelled, greaterThanOrEqualTo(0));
          expect(result.daysAbsent, greaterThanOrEqualTo(0));
          for (final entry in result.entries) {
            expect(entry.date, isNotNull);
            expect(month.contains(entry.date!), isTrue);
            expect(entry.tripType, isNotNull);
            expect(entry.status, isNotNull, reason: 'a status the app knows');
          }
          await expectNothingLost(
            client,
            '/api/parent/students/${child.id}/attendance',
            (json) => AttendanceMonth.fromJson(json).toJson(),
            query: {'month': month.toIso()},
          );
        }
      }
    });

    test(
      'GET /api/parent/drivers in every sort order, and one profile',
      () async {
        final child = children.first;
        final drivers = DriversApi(client);
        for (final sort in DriverSort.values) {
          final found = await drivers.search(studentId: child.id, sort: sort);
          expect(found, isNotEmpty, reason: sort.wire);
          for (final driver in found) {
            expect(driver.id, greaterThan(0));
            expect(driver.fullName, isNotEmpty);
            expect(driver.vehicle, isNotNull, reason: driver.fullName);
            expect(driver.seatsLeft, isNotNull, reason: driver.fullName);
            expect(driver.distanceKm, isNotNull, reason: driver.fullName);
            expect(driver.estimatedMonthlyFee, greaterThan(0));
          }
          final expected = [...found];
          switch (sort) {
            case DriverSort.nearest:
              expected.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
            case DriverSort.lowestPrice:
              expected.sort(
                (a, b) =>
                    a.estimatedMonthlyFee!.compareTo(b.estimatedMonthlyFee!),
              );
            case DriverSort.topRated:
              expected.sort(
                (a, b) =>
                    (b.ratingAverage ?? 0).compareTo(a.ratingAverage ?? 0),
              );
          }
          expect(
            [for (final driver in found) driver.id],
            [for (final driver in expected) driver.id],
            reason: 'the server sorts by ${sort.wire}',
          );
          await expectNothingLost(
            client,
            '/api/parent/drivers',
            (json) => DriverCard.fromJson(json).toJson(),
            query: {'studentId': child.id, 'sort': sort.wire},
          );
        }

        final first = (await drivers.search(studentId: child.id)).first;
        final profile = await drivers.profile(first.id, studentId: child.id);
        expect(profile.driver.id, first.id);
        expect(profile.driver.fullName, first.fullName);
        for (final review in profile.reviews) {
          expect(review.stars, inInclusiveRange(1, 5));
        }
        await expectNothingLost(
          client,
          '/api/parent/drivers/${first.id}',
          (json) => DriverPublic.fromJson(json).toJson(),
          query: {'studentId': child.id},
        );
      },
    );

    test('GET /api/parent/requests and /api/parent/absences', () async {
      for (final request in await RequestsApi(client).list()) {
        expect(request.id, greaterThan(0));
        expect(request.status, isNotNull, reason: 'a status the app knows');
        expect(request.plan, isNotNull);
        expect(request.studentId, isNotNull);
        expect(request.driverId, isNotNull);
      }
      await expectNothingLost(
        client,
        '/api/parent/requests',
        (json) => TransportRequest.fromJson(json).toJson(),
      );

      for (final absence in await AbsencesApi(client).list()) {
        expect(absence.id, greaterThan(0));
        expect(absence.date, isNotNull);
        expect(absence.scope, isNotNull);
        expect(absence.status, isNotNull, reason: 'a status the app knows');
      }
      await expectNothingLost(
        client,
        '/api/parent/absences',
        (json) => Absence.fromJson(json).toJson(),
      );
    });

    test(
      'GET /api/parent/invoices, /payments and /payments/{id}/receipt',
      () async {
        final payments = PaymentsApi(client);
        final invoices = await payments.invoices();
        expect(invoices, isNotEmpty);
        for (final invoice in invoices) {
          expect(invoice.invoiceNo, isNotEmpty);
          expect(Month.tryParse(invoice.billingMonth), isNotNull);
          expect(invoice.amount, greaterThan(0));
          expect(invoice.dueDate, isNotNull);
          expect(invoice.status, isNotNull, reason: 'a status the app knows');
          expect(invoice.lines, isNotEmpty);
          if (invoice.status == InvoiceStatus.paid) {
            expect(invoice.paidAt, isNotNull);
          }
        }
        await expectNothingLost(
          client,
          '/api/parent/invoices',
          (json) => Invoice.fromJson(json).toJson(),
        );

        final history = await payments.payments();
        for (final payment in history) {
          expect(payment.id, greaterThan(0));
          expect(payment.status, isNotNull, reason: 'a status the app knows');
          expect(payment.method, isNotNull, reason: 'a method the app knows');
          expect(payment.methodDetail, isNotEmpty, reason: 'paid with what');
          expect(payment.amount, greaterThan(0));
          expect(payment.createdAt, isNotNull);
        }
        await expectNothingLost(
          client,
          '/api/parent/payments',
          (json) => Payment.fromJson(json).toJson(),
        );

        for (final payment in history.where((p) => p.succeeded).take(3)) {
          final receipt = await payments.receipt(payment.id);
          expect(receipt.receiptNo, payment.receiptNo);
          expect(receipt.amount, payment.amount);
          expect(receipt.method, payment.method);
          expect(receipt.methodDetail, payment.methodDetail);
          expect(receipt.paidAt, isNotNull);
          expect(receipt.lines, isNotEmpty);
          await expectNothingLost(
            client,
            '/api/parent/payments/${payment.id}/receipt',
            (json) => Receipt.fromJson(json).toJson(),
          );
        }
      },
    );

    test('GET /api/parent/payment-options: the ways of paying, their banks '
        'and wallets, and the demo test cards', () async {
      final options = await PaymentsApi(client).paymentOptions();
      expect(options.demo, isTrue);
      expect(options.notice, isNotEmpty);
      // Every way of paying the server offers has a form in the app.
      expect(options.usable, hasLength(options.methods.length));
      expect(
        {for (final option in options.methods) option.method},
        PaymentMethod.values.toSet(),
      );
      for (final option in options.methods) {
        expect(option.label, isNotEmpty);
        expect(
          option.providers,
          option.method == PaymentMethod.card ? isEmpty : isNotEmpty,
          reason: '${option.method}: the banks or wallets to choose from',
        );
      }
      // One card that pays and one that is declined, each a valid number.
      expect(options.testCards.where((card) => card.approves), hasLength(1));
      expect(options.testCards.where((card) => !card.approves), hasLength(1));
      for (final card in options.testCards) {
        expect(card.outcome, isNotNull, reason: 'an outcome the app knows');
        expect(card.label, isNotEmpty);
        expect(CardRules.number(card.number), isNull, reason: card.number);
      }
      await expectNothingLost(
        client,
        '/api/parent/payment-options',
        (json) => PaymentOptions.fromJson(json).toJson(),
      );
    });

    test('GET /api/notifications and /unread-count', () async {
      final api = NotificationsApi(client);
      final all = await api.list();
      for (final notification in all) {
        expect(notification.id, greaterThan(0));
        expect(notification.type, isNotNull, reason: 'a type the app knows');
        expect(notification.title, isNotEmpty);
        expect(notification.createdAt, isNotNull);
      }
      expect(await api.unreadCount(), greaterThanOrEqualTo(0));
      await expectNothingLost(
        client,
        '/api/notifications',
        (json) => AppNotification.fromJson(json).toJson(),
      );
    });

    test('GET /api/support/tickets', () async {
      for (final ticket in await SupportApi(client).tickets()) {
        expect(ticket.ref, matches(RegExp(r'^[CS]-\d+$')));
        expect(ticket.kind, isNotNull, reason: 'a kind the app knows');
        expect(ticket.status, isNotNull, reason: 'a status the app knows');
        expect(ticket.message, isNotEmpty);
        expect(ticket.createdAt, isNotNull);
      }
      await expectNothingLost(
        client,
        '/api/support/tickets',
        (json) => Ticket.fromJson(json).toJson(),
      );
    });

    test('the other demo parents (a child waiting for a seat, an overdue '
        'invoice) parse as well', () async {
      for (final phone in ['+94771234570', '+94771234568']) {
        final other = newClient();
        final signedIn = await AuthApi(other).login(phone, demoParentPassword);
        other.setToken(signedIn.token);

        for (final request in await RequestsApi(other).list()) {
          expect(request.status, isNotNull, reason: 'a status the app knows');
          expect(request.plan, isNotNull);
          expect(request.driverName, isNotEmpty);
        }
        await expectNothingLost(
          other,
          '/api/parent/requests',
          (json) => TransportRequest.fromJson(json).toJson(),
        );

        for (final invoice in await PaymentsApi(other).invoices()) {
          expect(invoice.status, isNotNull, reason: 'a status the app knows');
          expect(invoice.dueDate, isNotNull);
        }
        await expectNothingLost(
          other,
          '/api/parent/invoices',
          (json) => Invoice.fromJson(json).toJson(),
        );

        for (final child in await StudentsApi(other).list()) {
          final tracking = await TrackingApi(other).tracking(child.id);
          expect(tracking.hasDriver, child.hasDriver);
          await expectNothingLost(
            other,
            '/api/parent/students/${child.id}/tracking',
            (json) => Tracking.fromJson(json).toJson(),
          );
        }
        other.close();
      }
    });

    test('a record that does not exist is a typed "not found"', () async {
      await expectLater(
        StudentsApi(client).get(99999999),
        throwsA(
          apiError(
            ApiErrorKind.notFound,
            status: 404,
          ).having((e) => e.message, 'message', isNotEmpty),
        ),
      );
    });

    test('without a token the server answers 401, and that is not '
        'reported as an expired session', () async {
      final anonymous = newClient();
      var expired = 0;
      anonymous.onSessionExpired = () => expired++;
      await expectLater(
        AuthApi(anonymous).me(),
        throwsA(apiError(ApiErrorKind.unauthorized, status: 401)),
      );
      expect(expired, 0);
      anonymous.close();
    });

    test('a token the server rejects is reported as an expired session, '
        'once', () async {
      final stale = newClient()..setToken('not.a.real.token');
      var expired = 0;
      stale.onSessionExpired = () => expired++;
      await expectLater(
        AuthApi(stale).me(),
        throwsA(apiError(ApiErrorKind.unauthorized, status: 401)),
      );
      await expectLater(
        StudentsApi(stale).list(),
        throwsA(apiError(ApiErrorKind.unauthorized, status: 401)),
      );
      expect(expired, 1);
      stale.close();
    });

    test('an address where nothing answers is "no connection"', () async {
      final nowhere = ApiClient(
        baseUrl: () => 'http://localhost:1',
        timeout: const Duration(seconds: 8),
      );
      final reachable = <bool>[];
      nowhere.onReachabilityChanged = reachable.add;
      await expectLater(
        CommonApi(nowhere).isHealthy(),
        throwsA(
          isA<ApiException>().having((e) => e.isConnectivity, 'is', true),
        ),
      );
      expect(reachable, isNot(contains(true)));
      nowhere.close();
    });
  });

  group('a newly registered parent (writes)', skip: skip, () {
    final phone = randomPhone('76');
    final email = 'live.test.${phone.substring(5)}@example.com';
    const firstPassword = 'LiveTest123';
    const secondPassword = 'LiveTest456';

    late ApiClient client;
    late AuthSession session;
    late Student child;

    setUpAll(() async {
      client = newClient();
      session = await AuthApi(client).register(
        RegisterInput(
          role: UserRole.parent,
          fullName: 'Live Test Parent',
          phone: phone,
          password: firstPassword,
        ),
      );
      client.setToken(session.token);
    });

    tearDownAll(() => client.close());

    test('POST /api/auth/register signs the new parent in', () async {
      expect(session.token, isNotEmpty);
      expect(session.user.role, UserRole.parent);
      expect(session.user.phone, phone);
      expect(session.user.fullName, 'Live Test Parent');

      final me = await AuthApi(client).me();
      expect(me.id, session.user.id);
      expect(me.parentId, isNotNull);
    });

    test('registration refusals are typed: a number already in use (409) '
        'and invalid fields (400 with fieldErrors)', () async {
      final anonymous = newClient();
      await expectLater(
        AuthApi(anonymous).register(
          RegisterInput(
            role: UserRole.parent,
            fullName: 'Someone Else',
            phone: phone,
            password: firstPassword,
          ),
        ),
        throwsA(
          apiError(
            ApiErrorKind.conflict,
            status: 409,
          ).having((e) => e.message, 'message', isNotEmpty),
        ),
      );
      await expectLater(
        AuthApi(anonymous).register(
          const RegisterInput(
            role: UserRole.parent,
            fullName: '',
            phone: '12',
            password: 'short',
          ),
        ),
        throwsA(
          apiError(ApiErrorKind.badRequest, status: 400).having(
            (e) => e.fieldErrors.keys,
            'fieldErrors',
            containsAll(<String>['fullName', 'phone', 'password']),
          ),
        ),
      );
      anonymous.close();
    });

    test('a wrong password at sign-in is "unauthorized" with the server\'s '
        'message, not an expired session', () async {
      final other = newClient();
      var expired = 0;
      other.onSessionExpired = () => expired++;
      await expectLater(
        AuthApi(other).login(phone, 'WrongPassword1'),
        throwsA(
          apiError(
            ApiErrorKind.unauthorized,
            status: 401,
          ).having((e) => e.message, 'message', isNotEmpty),
        ),
      );
      expect(expired, 0);

      final again = await AuthApi(other).login(phone, firstPassword);
      expect(again.user.id, session.user.id);
      other.close();
    });

    test(
      'PUT /api/auth/me saves the name, email and address',
      () async {
        final saved = await AuthApi(client).updateProfile(
          ProfileInput(
            fullName: 'Live Test Parent Edited',
            email: email,
            address: '12 Test Road, Colombo 05',
          ),
        );
        expect(saved.fullName, 'Live Test Parent Edited');
        expect(saved.email, email);
        expect(saved.address, '12 Test Road, Colombo 05');

        final me = await AuthApi(client).me();
        expect(me.fullName, 'Live Test Parent Edited');
        expect(me.email, email);

        // A change that leaves the email out keeps the saved one.
        final renamed = await AuthApi(client).updateProfile(
          const ProfileInput(fullName: 'Live Test Parent Renamed'),
        );
        expect(renamed.fullName, 'Live Test Parent Renamed');
        expect(renamed.email, email, reason: 'an omitted email is kept');
        expect(renamed.address, '12 Test Road, Colombo 05');

        // The email is now a second way to sign in.
        final other = newClient();
        final byEmail = await AuthApi(other).login(email, firstPassword);
        expect(byEmail.user.id, session.user.id);
        other.close();
      },
    );

    test('PUT /api/auth/password: a wrong current password is refused, the '
        'right one changes it', () async {
      await expectLater(
        AuthApi(client).changePassword(
          currentPassword: 'NotMyPassword1',
          newPassword: secondPassword,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'status', inInclusiveRange(400, 499))
              .having((e) => e.message, 'message', isNotEmpty),
        ),
      );
      // A second device signed in before the change.
      final otherDevice = newClient();
      final before = await AuthApi(otherDevice).login(phone, firstPassword);
      otherDevice.setToken(before.token);
      expect((await AuthApi(otherDevice).me()).id, session.user.id);

      final oldToken = session.token;
      final renewed = await AuthApi(client).changePassword(
        currentPassword: firstPassword,
        newPassword: secondPassword,
      );
      // The answer is a sign-in: a NEW token and the account.
      expect(renewed.token, isNotEmpty);
      expect(renewed.token, isNot(oldToken));
      expect(renewed.user.id, session.user.id);
      expect(renewed.expiresInMinutes, greaterThan(0));

      // The token that made the request no longer works ...
      await expectLater(
        AuthApi(client).me(),
        throwsA(apiError(ApiErrorKind.unauthorized, status: 401)),
      );
      // ... and neither does the other device's.
      await expectLater(
        AuthApi(otherDevice).me(),
        throwsA(apiError(ApiErrorKind.unauthorized, status: 401)),
      );
      otherDevice.close();

      // With the new token this device carries on (the rest of this
      // group depends on it).
      client.setToken(renewed.token);
      session = renewed;
      expect((await AuthApi(client).me()).id, session.user.id);

      final other = newClient();
      final again = await AuthApi(other).login(phone, secondPassword);
      expect(again.user.id, session.user.id);
      await expectLater(
        AuthApi(other).login(phone, firstPassword),
        throwsA(apiError(ApiErrorKind.unauthorized, status: 401)),
      );
      other.close();
    });

    test('a new account starts with empty lists', () async {
      expect(await StudentsApi(client).list(), isEmpty);
      expect(await RequestsApi(client).list(), isEmpty);
      expect(await AbsencesApi(client).list(), isEmpty);
      expect(await PaymentsApi(client).invoices(), isEmpty);
      expect(await PaymentsApi(client).payments(), isEmpty);
      expect(await SupportApi(client).tickets(), isEmpty);
      expect(await NotificationsApi(client).list(), isEmpty);
      expect(await NotificationsApi(client).unreadCount(), 0);
    });

    test('POST /api/parent/students adds a child', () async {
      final school = demoSchool(await CommonApi(client).schools());
      child = await StudentsApi(client).create(
        StudentInput(
          fullName: 'Live Test Child',
          schoolId: school.id,
          pickupAddress: '12 Test Road, Colombo 05',
          pickupLatitude: 6.8905,
          pickupLongitude: 79.8772,
          dateOfBirth: const Day(2016, 5, 17),
          grade: 'Grade 5',
          allergies: 'Peanuts',
          medicalNotes: 'Carries an inhaler',
          emergencyContactName: 'Live Test Aunt',
          emergencyContactPhone: '+94771112233',
        ),
      );
      expect(child.id, greaterThan(0));
      expect(child.fullName, 'Live Test Child');
      expect(child.school?.id, school.id);
      expect(child.school?.name, school.name);
      expect(child.dateOfBirth, const Day(2016, 5, 17));
      expect(child.grade, 'Grade 5');
      expect(child.pickupPoint?.latitude, closeTo(6.8905, 0.00001));
      expect(child.pickupPoint?.longitude, closeTo(79.8772, 0.00001));
      expect(child.allergies, 'Peanuts');
      expect(child.medicalNotes, 'Carries an inhaler');
      expect(child.emergencyContactName, 'Live Test Aunt');
      expect(child.emergencyContactPhone, '+94771112233');
      expect(child.pickupPeople, isEmpty);
      expect(child.assignment, isNull);

      final listed = await StudentsApi(client).list();
      expect([for (final student in listed) student.id], [child.id]);
    });

    test('PUT /api/parent/students/{id} edits the child and can clear a '
        'field', () async {
      final input = StudentInput.fromStudent(child);
      final edited = await StudentsApi(client).update(
        child.id,
        StudentInput(
          fullName: 'Live Test Child Edited',
          schoolId: input.schoolId,
          pickupAddress: '14 Test Road, Colombo 05',
          pickupLatitude: 6.8911,
          pickupLongitude: 79.8780,
          dateOfBirth: input.dateOfBirth,
          grade: 'Grade 6',
          allergies: '',
          medicalNotes: input.medicalNotes,
          emergencyContactName: input.emergencyContactName,
          emergencyContactPhone: input.emergencyContactPhone,
        ),
      );
      expect(edited.id, child.id);
      expect(edited.fullName, 'Live Test Child Edited');
      expect(edited.grade, 'Grade 6');
      expect(edited.pickupAddress, '14 Test Road, Colombo 05');
      expect(edited.pickupPoint?.latitude, closeTo(6.8911, 0.00001));
      expect(edited.allergies, isNull, reason: 'cleared by sending ""');
      expect(edited.medicalNotes, 'Carries an inhaler');

      final fetched = await StudentsApi(client).get(child.id);
      expect(fetched.fullName, 'Live Test Child Edited');
      child = fetched;
    });

    test('an invalid child is refused with the field that is wrong', () async {
      await expectLater(
        StudentsApi(client).create(
          const StudentInput(
            fullName: '',
            schoolId: null,
            pickupAddress: '',
            pickupLatitude: null,
            pickupLongitude: null,
          ),
        ),
        throwsA(
          apiError(ApiErrorKind.badRequest, status: 400).having(
            (e) => e.fieldErrors.keys,
            'fieldErrors',
            contains('fullName'),
          ),
        ),
      );
      expect(await StudentsApi(client).list(), hasLength(1));
    });

    test('pickup people: add one, then remove it', () async {
      final withPerson = await StudentsApi(client).addPickupPerson(
        child.id,
        const PickupPersonInput(
          name: 'Live Test Grandmother',
          relation: 'Grandmother',
          phone: '+94771112244',
        ),
      );
      expect(withPerson.pickupPeople, hasLength(1));
      final person = withPerson.pickupPeople.single;
      expect(person.id, greaterThan(0));
      expect(person.name, 'Live Test Grandmother');
      expect(person.relation, 'Grandmother');
      expect(person.phone, '+94771112244');

      final without = await StudentsApi(client)
          .removePickupPerson(child.id, person.id);
      expect(without.pickupPeople, isEmpty);
      expect((await StudentsApi(client).get(child.id)).pickupPeople, isEmpty);
    });

    test('there is no handover PIN: a child carries none, and the request '
        'that used to renew it is gone', () async {
      final path = '/api/parent/students/${child.id}';
      final sent = asMap(await client.get(path));
      expect(sent['id'], child.id);
      expect(sent.containsKey('handoverPin'), isFalse);
      await expectLater(
        client.post('$path/handover-pin'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.statusCode,
            'status',
            anyOf(404, 405),
          ),
        ),
      );
    });

    test('tracking and attendance for a child without a driver', () async {
      final tracking = await TrackingApi(client).tracking(child.id);
      expect(tracking.studentId, child.id);
      expect(tracking.hasDriver, isFalse);
      expect(tracking.trip, isNull);
      expect(tracking.live, isFalse);

      final today = ColomboTime.today();
      final month = await TrackingApi(client)
          .attendance(child.id, Month(today.year, today.month));
      expect(month.entries, isEmpty);
      expect(month.daysTravelled, 0);
    });

    test('the driver search works for the new child (read only)', () async {
      final found = await DriversApi(client).search(studentId: child.id);
      expect(found, isNotEmpty);
      for (final driver in found) {
        expect(driver.distanceKm, isNotNull);
        expect(driver.estimatedMonthlyFee, greaterThan(0));
      }
      final profile = await DriversApi(client)
          .profile(found.first.id, studentId: child.id);
      expect(profile.driver.id, found.first.id);
    });

    test(
      'reporting an absence without a driver is refused, and the '
      'refusal arrives as a typed error with the server\'s message',
      () async {
        ApiException? refusal;
        try {
          await AbsencesApi(client).report(
            AbsenceInput(
              studentId: child.id,
              date: ColomboTime.today().addDays(1),
              scope: TripPlan.both,
              reason: 'Sick',
            ),
          );
        } on ApiException catch (error) {
          refusal = error;
        }
        expect(refusal, isNotNull, reason: 'the server must refuse');
        printOnFailure('absence refusal: $refusal');
        expect(refusal!.kind, ApiErrorKind.badRequest);
        expect(refusal.statusCode, 400);
        expect(refusal.message, isNotEmpty);
        expect(await AbsencesApi(client).list(), isEmpty);

        // Someone else's child (or one that does not exist) is "not found".
        await expectLater(
          AbsencesApi(client).report(
            AbsenceInput(
              studentId: 99999999,
              date: ColomboTime.today().addDays(1),
              scope: TripPlan.both,
            ),
          ),
          throwsA(apiError(ApiErrorKind.notFound, status: 404)),
        );
      },
    );

    test('POST /api/support/tickets opens a complaint and a service '
        'request', () async {
      final support = SupportApi(client);
      final complaint = await support.createTicket(
        const TicketInput(
          kind: TicketKind.complaint,
          category: 'App',
          subject: 'Live contract test',
          message: 'Opened by the mobile app contract test. Please ignore.',
        ),
      );
      expect(complaint.ref, matches(RegExp(r'^C-\d+$')));
      expect(complaint.kind, TicketKind.complaint);
      expect(complaint.status, TicketStatus.open);
      expect(complaint.category, 'App');
      expect(complaint.subject, 'Live contract test');
      expect(complaint.createdAt, isNotNull);

      final request = await support.createTicket(
        TicketInput(
          kind: TicketKind.serviceRequest,
          requestType: ServiceRequestType.pickupChange,
          studentId: child.id,
          message: 'Opened by the mobile app contract test. Please ignore.',
          dateFrom: ColomboTime.today().addDays(7),
        ),
      );
      expect(request.ref, matches(RegExp(r'^S-\d+$')));
      expect(request.kind, TicketKind.serviceRequest);
      expect(request.requestType, ServiceRequestType.pickupChange);
      expect(request.status, isNotNull);
      expect(request.studentName, child.fullName);
      expect(request.dateFrom, ColomboTime.today().addDays(7));

      final mine = await support.tickets();
      expect(
        {for (final ticket in mine) ticket.ref},
        {complaint.ref, request.ref},
      );
      await expectNothingLost(
        client,
        '/api/support/tickets',
        (json) => Ticket.fromJson(json).toJson(),
      );

      // Each new ticket is confirmed by a notification that names it, so
      // a tap on the alert opens that ticket.
      final notifications = await NotificationsApi(client).list();
      for (final (ticket, refType) in [
        (complaint, 'COMPLAINT'),
        (request, 'SERVICE_REQUEST'),
      ]) {
        final confirmation = notifications.firstWhere(
          (n) => n.refType == refType && n.refId == ticket.id,
          orElse: () => fail(
            'No notification with refType $refType and refId ${ticket.id}: '
            '${[for (final n in notifications) '${n.refType}:${n.refId}']}',
          ),
        );
        expect(confirmation.type, NotificationType.support);
        final target = alertTarget(confirmation, UserRole.parent);
        expect(target.destination, AlertDestination.ticket);
        expect(target.ticketRef, ticket.ref);
      }

      // A ticket without a message is refused with the field named.
      await expectLater(
        support.createTicket(
          const TicketInput(kind: TicketKind.complaint, message: ''),
        ),
        throwsA(
          apiError(ApiErrorKind.badRequest, status: 400).having(
            (e) => e.fieldErrors.keys,
            'fieldErrors',
            contains('message'),
          ),
        ),
      );
    });

    test('POST /api/support/chat: the assistant answers', () async {
      final reply = await SupportApi(client).chat('How do I pay my invoice?');
      expect(reply.reply, isNotEmpty);
      final other = await SupportApi(client).chat('I want to change driver');
      expect(other.reply, isNotEmpty);
      expect(other.suggestions, isA<List<String>>());
    });

    test('notifications: mark all read', () async {
      final api = NotificationsApi(client);
      expect(await api.markAllRead(), greaterThanOrEqualTo(0));
      expect(await api.unreadCount(), 0);
    });

    test(
      'realtime: the socket accepts this token and a subscription',
      () async {
        final realtime = StompRealtimeService(baseUrl: () => baseUrl);
        final connected = realtime.statusChanges
            .firstWhere((status) => status == RealtimeStatus.connected)
            .timeout(const Duration(seconds: 15));
        realtime.connect(session.token);
        await connected;
        expect(realtime.status, RealtimeStatus.connected);

        final subscription = realtime.subscribeNotifications((_) {});
        // The server closes the socket when it refuses a frame; staying
        // connected for a moment shows the subscription was accepted.
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(realtime.status, RealtimeStatus.connected);
        subscription.cancel();
        realtime.dispose();
      },
    );

    test('realtime: a made-up token does not get a connection', () async {
      final realtime = StompRealtimeService(baseUrl: () => baseUrl);
      realtime.connect('not.a.real.token');
      await Future<void>.delayed(const Duration(seconds: 4));
      expect(realtime.status, isNot(RealtimeStatus.connected));
      realtime.dispose();
    });

    test('DELETE /api/parent/students/{id} removes a child that has no '
        'driver', () async {
      await StudentsApi(client).delete(child.id);
      expect(await StudentsApi(client).list(), isEmpty);
      await expectLater(
        StudentsApi(client).get(child.id),
        throwsA(apiError(ApiErrorKind.notFound, status: 404)),
      );
    });
  });

  group('three new parents pay their first invoice, each in a different '
      'way (writes)', skip: skip, () {
    // What the server answered to the first parent's newest request, for
    // the checks on the raw JSON and for saving fixtures.
    final recorder = RecordingClient();
    final parents = <ApiClient>[];
    final invoices = <Invoice>[];
    late ApiClient driver;
    late PaymentOptions options;

    PaymentsApi payments(int who) => PaymentsApi(parents[who]);

    /// The banks or wallets the server lists for [method].
    List<String> providersOf(PaymentMethod method) =>
        options.option(method)!.providers;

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
      for (var who = 0; who < 3; who++) {
        final parent = who == 0
            ? ApiClient(baseUrl: () => baseUrl, httpClient: recorder)
            : newClient();
        final session = await AuthApi(parent).register(
          RegisterInput(
            role: UserRole.parent,
            fullName: 'Live Test Payer',
            phone: randomPhone('76'),
            password: 'LiveTest123',
          ),
        );
        parent.setToken(session.token);
        parents.add(parent);
      }

      // An invoice exists once a driver has given a child a seat, so this
      // group brings its own driver, with a seat for each family.
      final school = demoSchool(await CommonApi(parents.first).schools());
      final (client, profile) = await newVerifiedDriver(
        school: school,
        seats: parents.length,
      );
      driver = client;
      final near = school.location!;
      for (final parent in parents) {
        final child = await StudentsApi(parent).create(
          StudentInput(
            fullName: 'Live Test Child',
            schoolId: school.id,
            pickupAddress: '14 Test Road, Colombo 05',
            pickupLatitude: near.latitude - 0.018,
            pickupLongitude: near.longitude,
          ),
        );
        final request = await RequestsApi(parent).create(
          SeatRequestInput(
            studentId: child.id,
            driverId: profile.id,
            plan: TripPlan.both,
          ),
        );
        await DriverRequestsApi(driver).approve(request.id);
      }
      options = await payments(0).paymentOptions();
    });

    tearDownAll(() {
      driver.close();
      for (final parent in parents) {
        parent.close();
      }
    });

    test('a seat brings the first invoice: unpaid, with one line', () async {
      for (var who = 0; who < parents.length; who++) {
        final invoice = (await payments(who).invoices()).single;
        expect(invoice.status, InvoiceStatus.unpaid);
        expect(invoice.isPayable, isTrue);
        expect(invoice.amount, greaterThan(0));
        expect(invoice.dueDate, isNotNull);
        expect(invoice.lines.single.studentName, 'Live Test Child');
        invoices.add(invoice);
      }
      expect(await payments(0).payments(), isEmpty);
    });

    test('the server checks the form too: a card without its last four '
        'digits, and a bank or wallet that is not on its list, are refused '
        '(400) and nothing is recorded', () async {
      final api = payments(0);
      final id = invoices[0].id;

      final noCard = await refusalOf(
        () => api.pay(id, const PayInput(method: PaymentMethod.card)),
      );
      recorder.save('live_error_payment_card_missing');
      expect(noCard.statusCode, 400);
      expect(noCard.kind, ApiErrorKind.badRequest);
      expect(noCard.message, isNotEmpty);

      final badDigits = await refusalOf(
        () => api.pay(
          id,
          const PayInput(method: PaymentMethod.card, cardLast4: '42'),
        ),
      );
      recorder.save('live_error_payment_card_digits');
      expect(badDigits.statusCode, 400);
      expect(badDigits.fieldErrors.keys, contains('cardLast4'));
      expect(badDigits.fieldErrors['cardLast4'], isNotEmpty);

      final noBank = await refusalOf(
        () => api.pay(id, const PayInput(method: PaymentMethod.onlineBanking)),
      );
      recorder.save('live_error_payment_bank_missing');
      expect(noBank.statusCode, 400);
      expect(noBank.message, isNotEmpty);

      // A wallet is not a bank, a bank is not a wallet, and a wallet has
      // to be named.
      final bank = providersOf(PaymentMethod.onlineBanking).first;
      final wallet = providersOf(PaymentMethod.mobileWallet).first;
      for (final input in [
        PayInput(method: PaymentMethod.onlineBanking, provider: wallet),
        PayInput(method: PaymentMethod.mobileWallet, provider: bank),
        const PayInput(method: PaymentMethod.mobileWallet),
      ]) {
        final refusal = await refusalOf(() => api.pay(id, input));
        expect(refusal.statusCode, 400, reason: '${input.toJson()}');
        expect(refusal.message, isNotEmpty);
      }

      expect(await api.payments(), isEmpty);
      expect((await api.invoices()).single.isPayable, isTrue);
    });

    test('by card: the declined test card answers FAILED and takes '
        'nothing; the approved one pays the invoice and gives a receipt',
        () async {
      final api = payments(0);
      final invoice = invoices[0];
      // All of a card that is ever sent: its last four digits.
      final declinedDigits = CardRules.last4(
        options.testCards.firstWhere((card) => !card.approves).number,
      );
      final approvedDigits = CardRules.last4(
        options.testCards.firstWhere((card) => card.approves).number,
      );

      final declined = await api.pay(
        invoice.id,
        PayInput(method: PaymentMethod.card, cardLast4: declinedDigits),
      );
      recorder.save('live_payment_declined');
      recorder.expectNothingLost(
        'POST /api/parent/invoices/{id}/pay (declined)',
        (json) => Payment.fromJson(json).toJson(),
      );
      expect(recorder.lastStatus, 200, reason: 'declined is a normal answer');
      expect(declined.status, PaymentStatus.failed);
      expect(declined.succeeded, isFalse);
      expect(declined.failureReason, isNotEmpty);
      expect(declined.receiptNo, isNull);
      expect(declined.method, PaymentMethod.card);
      expect(declined.methodDetail, 'Card ending $declinedDigits');
      expect(declined.amount, invoice.amount);
      expect((await api.invoices()).single.isPayable, isTrue);

      final approved = await api.pay(
        invoice.id,
        PayInput(method: PaymentMethod.card, cardLast4: approvedDigits),
      );
      recorder.save('live_payment_approved');
      recorder.expectNothingLost(
        'POST /api/parent/invoices/{id}/pay (approved)',
        (json) => Payment.fromJson(json).toJson(),
      );
      expect(approved.status, PaymentStatus.success);
      expect(approved.succeeded, isTrue);
      expect(approved.receiptNo, matches(RegExp(r'^RCP-\d+$')));
      expect(approved.failureReason, isNull);
      expect(approved.invoiceId, invoice.id);
      expect(approved.methodDetail, 'Card ending $approvedDigits');

      final paid = (await api.invoices()).single;
      expect(paid.status, InvoiceStatus.paid);
      expect(paid.paidAt, isNotNull);

      // The history keeps both attempts, the newest first.
      final history = await api.payments();
      recorder.save('live_payments');
      expect([for (final p in history) p.id], [approved.id, declined.id]);
      expect(
        [for (final p in history) p.methodDetail],
        ['Card ending $approvedDigits', 'Card ending $declinedDigits'],
      );

      final receipt = await api.receipt(approved.id);
      recorder.save('live_receipt');
      recorder.expectNothingLost(
        'GET /api/parent/payments/{id}/receipt',
        (json) => Receipt.fromJson(json).toJson(),
      );
      expect(receipt.receiptNo, approved.receiptNo);
      expect(receipt.amount, approved.amount);
      expect(receipt.method, PaymentMethod.card);
      expect(receipt.methodDetail, approved.methodDetail);
      expect(receipt.lines.single.studentName, 'Live Test Child');

      // A declined payment has no receipt, and a paid invoice cannot be
      // paid a second time.
      await expectLater(
        api.receipt(declined.id),
        throwsA(apiError(ApiErrorKind.notFound, status: 404)),
      );
      final again = await refusalOf(
        () => api.pay(
          invoice.id,
          PayInput(method: PaymentMethod.card, cardLast4: approvedDigits),
        ),
      );
      recorder.save('live_error_invoice_already_paid');
      expect(again.statusCode, 409);
      expect(again.kind, ApiErrorKind.conflict);
      expect(again.message, isNotEmpty);
    });

    test('by online banking: "simulate a failed payment" declines it, then '
        'the chosen bank pays', () async {
      final api = payments(1);
      final invoice = invoices[1];
      final bank = providersOf(PaymentMethod.onlineBanking).last;

      final failed = await api.pay(
        invoice.id,
        PayInput(
          method: PaymentMethod.onlineBanking,
          provider: bank,
          simulateFailure: true,
        ),
      );
      expect(failed.status, PaymentStatus.failed);
      expect(failed.failureReason, isNotEmpty);
      expect(failed.methodDetail, bank);
      expect((await api.invoices()).single.isPayable, isTrue);

      final paid = await api.pay(
        invoice.id,
        PayInput(method: PaymentMethod.onlineBanking, provider: bank),
      );
      expect(paid.status, PaymentStatus.success);
      expect(paid.method, PaymentMethod.onlineBanking);
      expect(paid.methodDetail, bank);
      expect(paid.receiptNo, isNotEmpty);

      final receipt = await api.receipt(paid.id);
      expect(receipt.method, PaymentMethod.onlineBanking);
      expect(receipt.methodDetail, bank);
      expect((await api.invoices()).single.status, InvoiceStatus.paid);
    });

    test('by mobile wallet: the chosen wallet pays', () async {
      final api = payments(2);
      final invoice = invoices[2];
      final wallet = providersOf(PaymentMethod.mobileWallet).first;

      final paid = await api.pay(
        invoice.id,
        PayInput(method: PaymentMethod.mobileWallet, provider: wallet),
      );
      expect(paid.status, PaymentStatus.success);
      expect(paid.method, PaymentMethod.mobileWallet);
      expect(paid.methodDetail, wallet);
      expect(paid.amount, invoice.amount);

      final receipt = await api.receipt(paid.id);
      expect(receipt.method, PaymentMethod.mobileWallet);
      expect(receipt.methodDetail, wallet);
      expect((await api.invoices()).single.status, InvoiceStatus.paid);
      expect(
        [for (final p in await api.payments()) p.methodDetail],
        [wallet],
      );
    });

    test('the driver sees the three fees as paid', () async {
      final today = ColomboTime.today();
      final earnings = await DriverEarningsApi(driver).earnings(
        Month(today.year, today.month),
      );
      expect(earnings.lines, hasLength(3));
      expect(earnings.paidCount, 3);
      expect(earnings.dueCount + earnings.overdueCount, 0);
    });
  });
}
