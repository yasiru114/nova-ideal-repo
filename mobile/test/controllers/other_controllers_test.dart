import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/app_settings_controller.dart';
import 'package:novasys_mobile/controllers/attendance_controller.dart';
import 'package:novasys_mobile/controllers/connectivity_controller.dart';
import 'package:novasys_mobile/controllers/driver_search_controller.dart';
import 'package:novasys_mobile/controllers/location_controller.dart';
import 'package:novasys_mobile/controllers/requests_controller.dart';
import 'package:novasys_mobile/controllers/server_settings_controller.dart';
import 'package:novasys_mobile/controllers/support_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/support.dart';
import 'package:novasys_mobile/models/transport_request.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/drivers_api.dart';
import 'package:novasys_mobile/services/location_service.dart';
import 'package:novasys_mobile/services/preferences_store.dart';
import 'package:novasys_mobile/services/requests_api.dart';
import 'package:novasys_mobile/services/support_api.dart';
import 'package:novasys_mobile/services/tracking_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';

void main() {
  group('RequestsController (seat requests)', () {
    late FakeApi api;
    late RequestsController controller;

    setUp(() {
      api = FakeApi()
        ..fixture('GET', '/api/parent/requests', 'requests_pending');
      controller = RequestsController(RequestsApi(api.client));
    });

    test('loads and finds the pending request of a child', () async {
      await controller.load();
      expect(controller.requests, hasLength(1));
      expect(controller.pendingFor(5)?.id, 1);
      expect(controller.latestFor(5)?.driverName, 'Ruwan Jayasinghe');
      expect(controller.pendingFor(1), isNull);
      expect(controller.byId(1)?.status, RequestStatus.pending);
    });

    test('no requests yet', () async {
      api.reply('GET', '/api/parent/requests', []);
      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.requests, isEmpty);
      expect(controller.latestFor(5), isNull);
    });

    test('sending a request puts it first', () async {
      await controller.load();
      api.reply('POST', '/api/parent/requests', {
        ...(fixtureList('requests_pending').first as Map),
        'id': 2,
        'studentId': 6,
        'plan': 'MORNING',
      });
      final result = await controller.send(
        const SeatRequestInput(
          studentId: 6,
          driverId: 1,
          plan: TripPlan.morning,
          message: 'Front seat please',
        ),
      );
      expect(result.value?.id, 2);
      expect(controller.requests.first.id, 2);
      expect(api.callsTo('POST', '/api/parent/requests').single.json, {
        'studentId': 6,
        'driverId': 1,
        'plan': 'MORNING',
        'message': 'Front seat please',
      });
    });

    test('a full van is refused with the server message', () async {
      api.fail(
        'POST',
        '/api/parent/requests',
        409,
        'This driver has no seats left.',
      );
      final result = await controller.send(
        const SeatRequestInput(studentId: 6, driverId: 1, plan: TripPlan.both),
      );
      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(result.error?.message, 'This driver has no seats left.');
    });

    test('cancelling keeps the request in the list as cancelled', () async {
      await controller.load();
      api.reply('DELETE', '/api/parent/requests/1', {
        ...(fixtureList('requests_pending').first as Map),
        'status': 'CANCELLED',
      });
      final result = await controller.cancel(1);
      expect(result.value?.status, RequestStatus.cancelled);
      expect(controller.pendingFor(5), isNull);
      expect(controller.latestFor(5)?.status, RequestStatus.cancelled);
    });
  });

  group('DriverSearchController (find a driver)', () {
    late FakeApi api;
    late DriverSearchController controller;

    setUp(() {
      api = FakeApi()..fixture('GET', '/api/parent/drivers', 'drivers_nearest');
      controller = DriverSearchController(DriversApi(api.client));
    });

    test('searches for the child with the chosen sort order', () async {
      await controller.search(5);
      expect(controller.drivers.map((d) => d.fullName), [
        'Ruwan Jayasinghe',
        'Dilshan Fernando',
      ]);
      expect(api.calls.single.query, {'studentId': '5', 'sort': 'NEAREST'});

      await controller.changeSort(DriverSort.lowestPrice);
      expect(api.calls.last.query['sort'], 'LOWEST_PRICE');
      expect(controller.sort, DriverSort.lowestPrice);

      // The same tab again asks nothing.
      await controller.changeSort(DriverSort.lowestPrice);
      expect(api.calls, hasLength(2));
    });

    test('no drivers for that school', () async {
      api.reply('GET', '/api/parent/drivers', []);
      await controller.search(5);
      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.drivers, isEmpty);
    });

    test('a slow, older search cannot overwrite the newer one', () async {
      final reversed = fixtureList('drivers_nearest').reversed.toList();
      api.handle('GET', '/api/parent/drivers', (call) async {
        if (call.query['sort'] == 'NEAREST') {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          return FakeReply.ok(fixture('drivers_nearest'));
        }
        return FakeReply.ok(reversed);
      });
      final slow = controller.search(5);
      await controller.changeSort(DriverSort.topRated);
      await slow;
      expect(controller.sort, DriverSort.topRated);
      expect(controller.drivers.first.fullName, 'Dilshan Fernando');
    });

    test('a driver profile, and one that no longer exists', () async {
      api.fixture('GET', '/api/parent/drivers/1', 'driver_public');
      await controller.loadProfile(1, forStudentId: 5);
      expect(controller.profile?.reviews, hasLength(3));
      expect(api.calls.single.query, {'studentId': '5'});

      api.fail('GET', '/api/parent/drivers/77', 404, 'Driver not found');
      await controller.loadProfile(77);
      expect(controller.profile, isNull);
      expect(controller.profileError?.kind, ApiErrorKind.notFound);
      expect(controller.profileLoading, isFalse);
    });
  });

  group('SupportController (tickets and the assistant)', () {
    late FakeApi api;
    late SupportController controller;

    setUp(() {
      api = FakeApi()..fixture('GET', '/api/support/tickets', 'tickets');
      controller = SupportController(SupportApi(api.client));
    });

    test('loads tickets and finds one by its reference', () async {
      await controller.load();
      expect(controller.tickets.map((t) => t.ref), ['S-1', 'C-1']);
      expect(controller.byRef('C-1')?.isComplaint, isTrue);
      expect(controller.byRef('C-99'), isNull);
    });

    test('a new ticket goes first', () async {
      await controller.load();
      api.reply('POST', '/api/support/tickets', {
        'ref': 'C-2',
        'id': 2,
        'kind': 'COMPLAINT',
        'category': 'App',
        'subject': 'Map is slow',
        'message': 'The map takes long to load.',
        'status': 'OPEN',
      });
      final result = await controller.createTicket(
        const TicketInput(
          kind: TicketKind.complaint,
          category: 'App',
          subject: 'Map is slow',
          message: 'The map takes long to load.',
        ),
      );
      expect(result.value?.ref, 'C-2');
      expect(controller.tickets.first.status, TicketStatus.open);
    });

    test('a complaint without a subject is refused by the server', () async {
      api.fail(
        'POST',
        '/api/support/tickets',
        400,
        'Enter a short subject for the complaint.',
      );
      final result = await controller.createTicket(
        const TicketInput(kind: TicketKind.complaint, message: 'Hello'),
      );
      expect(result.error?.message, 'Enter a short subject for the complaint.');
    });

    test('chat: greeting once, question, answer with suggestions', () async {
      api.fixture('POST', '/api/support/chat', 'chat_reply');
      controller
        ..startChat('Hello, how can I help?', ['Payments'])
        ..startChat('A second greeting', []);
      expect(controller.chat.single.text, 'Hello, how can I help?');

      final error = await controller.sendChat('  I want another driver ');
      expect(error, isNull);
      expect(controller.chat, hasLength(3));
      expect(controller.chat[1].fromUser, isTrue);
      expect(controller.chat[1].text, 'I want another driver');
      expect(controller.chat[2].fromUser, isFalse);
      expect(controller.chat[2].escalate, isTrue);
      expect(controller.chat[2].suggestions, contains('Talk to an admin'));
      expect(api.calls.single.json, {'message': 'I want another driver'});
      expect(controller.chatBusy, isFalse);
    });

    test(
      'chat: a question that fails stays, marked, and can be retried',
      () async {
        api.offline('POST', '/api/support/chat');
        final error = await controller.sendChat('Where is my receipt?');
        expect(error?.kind, ApiErrorKind.noConnection);
        expect(controller.chat.single.failed, isTrue);

        api.fixture('POST', '/api/support/chat', 'chat_reply');
        expect(await controller.sendChat('Where is my receipt?'), isNull);
        // The failed bubble was replaced, not doubled.
        expect(controller.chat, hasLength(2));
        expect(controller.chat.first.failed, isFalse);
      },
    );

    test('chat: blank text is not sent', () async {
      expect(await controller.sendChat('   '), isNull);
      expect(api.calls, isEmpty);
      expect(controller.chat, isEmpty);
    });
  });

  group('AttendanceController (calendar)', () {
    late FakeApi api;
    late AttendanceController controller;
    const path = '/api/parent/students/1/attendance';

    setUp(() {
      api = FakeApi()..fixture('GET', path, 'attendance_month');
      controller = AttendanceController(
        api: TrackingApi(api.client),
        driversApi: DriversApi(api.client),
        // Wednesday 25 November 2026, 09:00 in Colombo.
        clock: () => DateTime.utc(2026, 11, 25, 3, 30),
      );
    });

    test('opens on the current month with today selected', () async {
      await controller.open(1);
      expect(controller.month, const Month(2026, 11));
      expect(controller.selectedDay, const Day(2026, 11, 25));
      expect(api.calls.single.query, {'month': '2026-11'});
      expect(controller.data?.daysTravelled, 5);
      expect(controller.canGoForward, isFalse);
    });

    test('marks each day of the calendar', () async {
      await controller.open(1);
      expect(controller.markFor(const Day(2026, 11, 24)), DayMark.travelled);
      // A past day without any trip (before the service started).
      expect(controller.markFor(const Day(2026, 11, 10)), DayMark.noTrip);
      // Today: trips are planned but have not run yet.
      expect(controller.markFor(const Day(2026, 11, 25)), DayMark.upcoming);
      // A later day with nothing planned yet.
      expect(controller.markFor(const Day(2026, 11, 27)), isNull);
      // 24 past days in November, 5 of them travelled.
      expect(controller.noTripDays, 19);
    });

    test('the two trips of a day', () async {
      await controller.open(1);
      const day = Day(2026, 11, 24);
      expect(controller.entriesFor(day), hasLength(2));
      final morning = controller.entryFor(day, TripType.morning);
      expect(morning?.status, AttendanceStatus.droppedOff);
      expect(morning?.boardedAt, DateTime.utc(2026, 11, 24, 1, 5));
      expect(
        controller.entryFor(day, TripType.afternoon)?.receivedBy,
        'Parent',
      );
      expect(
        controller.entryFor(const Day(2026, 11, 1), TripType.morning),
        isNull,
      );
    });

    test('an absent day is marked absent', () async {
      api.reply('GET', path, {
        'month': '2026-11',
        'daysTravelled': 0,
        'daysAbsent': 1,
        'entries': [
          {
            'date': '2026-11-23',
            'tripType': 'MORNING',
            'status': 'ABSENT',
            'absenceReason': 'Sick',
            'tripStatus': 'COMPLETED',
          },
        ],
      });
      await controller.open(1);
      expect(controller.markFor(const Day(2026, 11, 23)), DayMark.absent);
    });

    test('going back a month loads it and clears the selected day', () async {
      await controller.open(1);
      api.reply('GET', path, {
        'month': '2026-10',
        'daysTravelled': 20,
        'daysAbsent': 1,
        'entries': [],
      });
      await controller.showMonth(const Month(2026, 10));
      expect(api.calls.last.query, {'month': '2026-10'});
      expect(controller.data?.daysTravelled, 20);
      expect(controller.selectedDay, isNull);
      expect(controller.canGoForward, isTrue);
    });

    test('a month that fails to load shows the error', () async {
      api.fail('GET', path, 500, 'Broken');
      await controller.open(1);
      expect(controller.data, isNull);
      expect(controller.error?.kind, ApiErrorKind.server);
    });

    test('rating the driver', () async {
      api.reply('POST', '/api/parent/ratings', {
        'id': 4,
        'stars': 5,
        'feedback': 'Very punctual',
        'driverId': 1,
        'ratingPeriod': '2026-11',
      });
      final result = await controller.rate(
        driverId: 1,
        stars: 5,
        feedback: 'Very punctual',
      );
      expect(result.ok, isTrue);
      expect(controller.submittedReview?.stars, 5);
      expect(api.calls.single.json, {
        'driverId': 1,
        'stars': 5,
        'feedback': 'Very punctual',
      });
    });

    test('rating somebody else\'s driver is refused', () async {
      api.fail(
        'POST',
        '/api/parent/ratings',
        403,
        'You can only rate a driver who transports your child.',
      );
      final result = await controller.rate(driverId: 2, stars: 4);
      expect(result.error?.kind, ApiErrorKind.forbidden);
      expect(controller.submittedReview, isNull);
    });
  });

  group('AppSettingsController (saved on the device)', () {
    test('defaults when nothing is saved', () async {
      final settings = AppSettingsController(
        store: MemoryPreferencesStore(),
        defaultBaseUrl: 'http://localhost:8085',
      );
      await settings.load();
      expect(settings.theme, ThemeChoice.system);
      expect(settings.baseUrl, 'http://localhost:8085');
    });

    test('the theme and the server address survive a restart', () async {
      final store = MemoryPreferencesStore();
      final first = AppSettingsController(
        store: store,
        defaultBaseUrl: 'http://localhost:8085',
      );
      await first.setTheme(ThemeChoice.dark);
      expect(await first.setServerUrl('http://192.168.1.20:8085/'), isNull);

      final second = AppSettingsController(
        store: store,
        defaultBaseUrl: 'http://localhost:8085',
      );
      await second.load();
      expect(second.theme, ThemeChoice.dark);
      expect(second.baseUrl, 'http://192.168.1.20:8085');

      await second.resetServerUrl();
      expect(second.baseUrl, 'http://localhost:8085');
    });

    test('an address that is not http or https is refused', () async {
      final settings = AppSettingsController(
        store: MemoryPreferencesStore(),
        defaultBaseUrl: 'http://localhost:8085',
      );
      expect(await settings.setServerUrl('ftp://example.com'), isNotNull);
      expect(await settings.setServerUrl('not an address'), isNotNull);
      expect(settings.baseUrl, 'http://localhost:8085');
    });
  });

  group('ServerSettingsController (the Server settings sheet)', () {
    test('saving an address tests it straight away', () async {
      final api = FakeApi()..reply('GET', '/api/health', {'status': 'UP'});
      final settings = AppSettingsController(
        store: MemoryPreferencesStore(),
        defaultBaseUrl: 'http://localhost:8085',
      );
      final controller = ServerSettingsController(
        settings: settings,
        api: CommonApi(api.client),
      );
      expect(controller.usingDefault, isTrue);

      expect(await controller.save('http://10.0.0.5:8085'), isNull);
      expect(controller.currentUrl, 'http://10.0.0.5:8085');
      expect(controller.usingDefault, isFalse);
      expect(controller.serverAnswers, isTrue);

      expect(
        await controller.save('10.0.0.5'),
        'Enter a full address such as http://192.168.1.20:8085',
      );
      expect(controller.currentUrl, 'http://10.0.0.5:8085');
    });

    test('an address where nothing answers', () async {
      final api = FakeApi()..offline('GET', '/api/health');
      final controller = ServerSettingsController(
        settings: AppSettingsController(
          store: MemoryPreferencesStore(),
          defaultBaseUrl: 'http://localhost:8085',
        ),
        api: CommonApi(api.client),
      );
      await controller.test();
      expect(controller.serverAnswers, isFalse);
      expect(controller.testError?.kind, ApiErrorKind.noConnection);
    });
  });

  group('ConnectivityController (the offline banner)', () {
    test('offline when the device has no network', () async {
      final api = FakeApi();
      final device = FakeConnectivity(online: false);
      final controller = ConnectivityController(
        service: device,
        client: api.client,
      );
      await controller.start();
      expect(controller.offline, isTrue);
      expect(controller.deviceOnline, isFalse);

      device.setOnline(true);
      await pumpEventQueue();
      expect(controller.offline, isFalse);
      controller.dispose();
    });

    test(
      'offline when the server cannot be reached, back when it answers',
      () async {
        final api = FakeApi()
          ..offline('GET', '/api/down')
          ..reply('GET', '/api/up', {});
        final controller = ConnectivityController(
          service: FakeConnectivity(),
          client: api.client,
        );
        await controller.start();
        expect(controller.offline, isFalse);

        await api.client.get('/api/down').catchError((Object _) => null);
        expect(controller.offline, isTrue);
        expect(controller.deviceOnline, isTrue);

        await api.client.get('/api/up');
        expect(controller.offline, isFalse);
        controller.dispose();
      },
    );
  });

  group('LocationController', () {
    test('returns the position', () async {
      final controller = LocationController(FakeLocation());
      expect(await controller.locate(), const GeoPoint(6.9, 79.86));
      expect(controller.problem, isNull);
      expect(controller.locating, isFalse);
    });

    test(
      'permission denied: the reason is kept and settings can be opened',
      () async {
        final device = FakeLocation(
          result: const LocationResult.failed(LocationProblem.deniedForever),
        );
        final controller = LocationController(device);
        expect(await controller.locate(), isNull);
        expect(controller.problem, LocationProblem.deniedForever);

        // A blocked permission is fixed on the app's own settings page.
        await controller.openSettings();
        expect(device.appSettingsOpened, 1);
        expect(device.locationSettingsOpened, 0);

        controller.clearProblem();
        expect(controller.problem, isNull);
      },
    );

    test('location switched off: the system location page is opened', () async {
      final device = FakeLocation(
        result: const LocationResult.failed(LocationProblem.serviceOff),
      );
      final controller = LocationController(device);
      await controller.locate();
      expect(controller.problem, LocationProblem.serviceOff);

      await controller.openSettings();
      expect(device.locationSettingsOpened, 1);
      expect(device.appSettingsOpened, 0);
    });

    test('a screen whose position is read elsewhere (the driver\'s trip) '
        'says which problem it shows', () async {
      final device = FakeLocation();
      final controller = LocationController(device);
      // This controller itself has seen no problem.
      expect(controller.problem, isNull);

      await controller.openSettings(LocationProblem.serviceOff);
      expect(device.locationSettingsOpened, 1);
      expect(device.appSettingsOpened, 0);

      await controller.openSettings(LocationProblem.deniedForever);
      expect(device.appSettingsOpened, 1);
    });
  });
}
