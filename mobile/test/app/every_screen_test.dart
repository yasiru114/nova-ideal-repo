import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/core/routing/routes.dart';
import 'package:novasys_mobile/models/billing.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/services/preferences_store.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/common/fallback_screens.dart';
import 'package:novasys_mobile/views/driver/driver_home.dart';
import 'package:novasys_mobile/views/parent/parent_shell.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

/// One screen to open: its route name, the arguments it needs, and words
/// that must be on it (in English).
typedef ScreenCase = ({String route, Object? arguments, String shows});

/// Every named screen with arguments that exist in the demo data: the
/// parent's screens here, the driver's in [driverScreens] and
/// [afternoonScreens]. When a screen is added to `Routes`, add it to one
/// of the lists too; the first test below fails until that is done.
List<ScreenCase> parentScreens() {
  final payment = Payment.fromJson(asMap(fixtureList('payments').first));
  const driver = DriverArgs(driverId: 1, studentId: 1);
  return [
    // Signing in and registering.
    (route: Routes.role, arguments: null, shows: 'I am a'),
    (
      route: Routes.register,
      arguments: UserRole.parent,
      shows: 'Register as a parent',
    ),
    (
      route: Routes.register,
      arguments: UserRole.driver,
      shows: 'Register as a driver',
    ),
    (route: Routes.signIn, arguments: null, shows: 'Welcome back'),

    // Children.
    (route: Routes.children, arguments: null, shows: 'My children'),
    (route: Routes.childAdd, arguments: null, shows: 'Add a child'),
    (route: Routes.childEdit, arguments: 1, shows: 'Edit child'),
    (route: Routes.childProfile, arguments: 1, shows: 'Sanuli Perera'),
    (
      route: Routes.pickLocation,
      arguments: const PickLocationArgs(),
      shows: 'Pickup point',
    ),

    // Finding a driver.
    (route: Routes.findDriver, arguments: 1, shows: 'Ruwan Jayasinghe'),
    (route: Routes.driverProfile, arguments: driver, shows: 'Driver profile'),
    (route: Routes.requestSeat, arguments: driver, shows: 'Request a seat'),
    (route: Routes.requests, arguments: null, shows: 'My seat requests'),
    (route: Routes.requestStatus, arguments: 1, shows: 'Seat request'),

    // Absences. The list comes first: it loads what the next one shows.
    (route: Routes.absences, arguments: null, shows: 'Absences'),
    (route: Routes.absenceRecorded, arguments: 7, shows: 'Absence recorded'),
    (route: Routes.markAbsent, arguments: 1, shows: 'Confirm absence'),

    // Payments.
    (route: Routes.checkout, arguments: 1, shows: 'Checkout'),
    (
      route: Routes.paymentResult,
      arguments: PaymentResultArgs(payment: payment, invoiceId: 6),
      shows: 'Payment confirmed',
    ),
    (route: Routes.receipt, arguments: payment.id, shows: 'RCP-000002'),

    // Trip history.
    (route: Routes.attendance, arguments: 1, shows: 'Trip & attendance'),

    // Help, account and legal pages.
    (route: Routes.help, arguments: null, shows: 'Help & support'),
    (
      route: Routes.ticketNew,
      arguments: const TicketFormArgs(kind: TicketKind.complaint),
      shows: 'New complaint',
    ),
    (
      route: Routes.ticketNew,
      arguments: const TicketFormArgs(kind: TicketKind.serviceRequest),
      shows: 'New service request',
    ),
    (
      route: Routes.ticketDetail,
      arguments: 'C-1',
      shows: 'Van arrived 20 minutes late twice this week',
    ),
    (route: Routes.assistant, arguments: null, shows: 'NovaSys assistant'),
    (route: Routes.editProfile, arguments: null, shows: 'Account settings'),
    (route: Routes.changePassword, arguments: null, shows: 'Current password'),
    (route: Routes.notificationSettings, arguments: null, shows: 'In the app'),
    (route: Routes.terms, arguments: null, shows: 'Terms & conditions'),
    (route: Routes.privacy, arguments: null, shows: 'Privacy policy'),
  ];
}

/// The driver's screens while the MORNING trip (trip 1) is in progress:
/// three students are on board and Thisal, at the last home, is still
/// waiting. The afternoon trip (trip 2) has not started.
List<ScreenCase> driverScreens() {
  // The "I can't drive" request the live test sent; its number changes
  // with every capture.
  final leave = fixtureMap('live_leave_ticket')['ref'] as String;
  return [
    (route: Routes.driverAlerts, arguments: null, shows: 'New seat request'),

    // Account: documents, the setup steps and what they save.
    (route: Routes.driverDocuments, arguments: null, shows: 'Documents'),
    (route: Routes.driverSetup, arguments: null, shows: 'Your vehicle'),
    (route: Routes.driverVehicle, arguments: null, shows: 'My vehicle'),
    (route: Routes.driverPriceRoute, arguments: null, shows: 'Price & route'),
    (route: Routes.driverBank, arguments: null, shows: 'Payout bank'),
    (
      route: Routes.pickLocation,
      arguments: const PickLocationArgs(
        purpose: PickLocationPurpose.driverHome,
      ),
      shows: 'Your home point',
    ),
    (route: Routes.driverRatings, arguments: null, shows: 'My ratings'),

    // Students and the planned route of each trip.
    (route: Routes.driverStudents, arguments: null, shows: 'My students'),
    (route: Routes.driverRoute, arguments: null, shows: 'Pick up at homes'),
    (
      route: Routes.driverRoute,
      arguments: TripType.afternoon,
      shows: 'Collect at schools',
    ),

    // The trip in progress, a trip that has not started with the preview
    // of its route, and SOS.
    (route: Routes.driverTrip, arguments: 1, shows: 'Thisal Gunawardena'),
    (route: Routes.driverTrip, arguments: 2, shows: 'Start trip'),
    (route: Routes.driverTripRoute, arguments: 2, shows: 'Route preview'),
    (
      route: Routes.driverTripRoute,
      arguments: 999,
      shows: 'No route to show',
    ),
    (
      route: Routes.driverSchoolDropOff,
      arguments: const TripStopArgs(tripId: 1, stopKey: 'S:2'),
      shows: 'Royal College',
    ),
    (
      route: Routes.driverSchoolDropOff,
      arguments: const TripStopArgs(tripId: 1, stopKey: 'no-such-stop'),
      shows: 'This stop is no longer on the trip',
    ),
    (
      route: Routes.driverHandover,
      arguments: const HandoverArgs(tripId: 1, studentId: 999),
      shows: 'This student is not on the trip',
    ),
    (route: Routes.driverSos, arguments: 1, shows: "What's happening?"),
    (route: Routes.driverSosStatus, arguments: null, shows: 'Emergency'),

    // Payments and "I can't drive".
    (route: Routes.driverPayments, arguments: null, shows: 'My payouts'),
    (route: Routes.driverLeave, arguments: null, shows: "Can't drive"),
    (route: Routes.driverLeaveStatus, arguments: leave, shows: 'Request sent'),

    // The screens shared with parents, as a driver sees them.
    (route: Routes.help, arguments: null, shows: 'Help & support'),
    (
      route: Routes.ticketNew,
      arguments: const TicketFormArgs(kind: TicketKind.complaint),
      shows: 'New complaint',
    ),
    (
      route: Routes.ticketDetail,
      arguments: leave,
      shows: 'Driver cannot drive',
    ),
    (route: Routes.assistant, arguments: null, shows: 'NovaSys assistant'),
    (route: Routes.editProfile, arguments: null, shows: 'Account settings'),
    (route: Routes.changePassword, arguments: null, shows: 'Current password'),
    (route: Routes.notificationSettings, arguments: null, shows: 'In the app'),
    (route: Routes.terms, arguments: null, shows: 'Terms & conditions'),
    (route: Routes.privacy, arguments: null, shows: 'Privacy policy'),
  ];
}

/// The driver's screens once the morning trip has ended and the
/// AFTERNOON trip (trip 2) is in progress with every student on board,
/// and an SOS alert is open.
List<ScreenCase> afternoonScreens() => [
  (route: Routes.driverTrip, arguments: 1, shows: 'Trip summary'),
  (route: Routes.driverTrip, arguments: 2, shows: 'Hand over Thisal'),
  (
    route: Routes.driverHandover,
    arguments: const HandoverArgs(tripId: 2, studentId: 1),
    shows: 'Who is receiving Sanuli?',
  ),
  (
    route: Routes.driverHandover,
    arguments: const HandoverArgs(tripId: 2, studentId: 3),
    shows: 'Who is receiving Thisal?',
  ),
  (route: Routes.driverSosStatus, arguments: null, shows: 'SOS sent'),
];

void main() {
  setUpAll(loadAppFont);

  /// Starts the app already signed in as the demo driver, in the middle
  /// of the morning trip.
  Future<({FakeApi api, FakeTrips trips})> startAsDriver(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
    Map<String, String> saved = const {},
  }) async {
    usePhone(tester, size: size, textScale: textScale);
    final trips = FakeTrips()
      ..start(1)
      ..mark(1, 4, 'BOARDED')
      ..mark(1, 1, 'BOARDED')
      ..mark(1, 2, 'BOARDED');
    final api = demoDriverServer(trips: trips);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: MemoryTokenStorage('saved.token'),
          preferences: MemoryPreferencesStore(saved),
        ),
      ),
    );
    await settle(tester);
    expect(find.byType(DriverHome), findsOneWidget);
    return (api: api, trips: trips);
  }

  /// The morning trip ends, the afternoon trip is under way with everyone
  /// on board, and the driver has raised an alert.
  void moveToAfternoon(FakeTrips trips) {
    for (final studentId in [1, 2, 3, 4]) {
      trips.mark(1, studentId, 'DROPPED_OFF');
    }
    trips
      ..complete(1)
      ..start(2)
      ..mark(2, 1, 'BOARDED')
      ..mark(2, 2, 'BOARDED')
      ..mark(2, 3, 'BOARDED')
      ..raiseSos(2, 'BREAKDOWN');
  }

  /// The server goes away after the app has started.
  void goOffline(FakeApi api) {
    for (final method in ['GET', 'POST', 'PUT', 'DELETE']) {
      for (final path in [
        '/api/*',
        '/api/*/*',
        '/api/*/*/*',
        '/api/*/*/*/*',
        '/api/*/*/*/*/*',
        '/api/*/*/*/*/*/*',
        '/api/*/*/*/*/*/*/*',
      ]) {
        api.offline(method, path);
      }
    }
  }

  /// Starts the app already signed in as the demo parent.
  Future<void> startSignedIn(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
    Map<String, String> saved = const {},
  }) async {
    usePhone(tester, size: size, textScale: textScale);
    final api = demoParentServer()
      ..fixture('GET', '/api/parent/requests', 'requests_pending')
      ..reply('GET', '/api/parent/absences', [absenceSample()]);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: MemoryTokenStorage('saved.token'),
          preferences: MemoryPreferencesStore(saved),
        ),
      ),
    );
    await settle(tester);
    expect(find.byType(ParentShell), findsOneWidget);
  }

  /// Opens every tab and then each of [screens] in turn, and returns what
  /// went wrong, if anything. A layout that does not fit (an "overflow")
  /// counts as an error.
  Future<List<String>> openEveryScreen(
    WidgetTester tester,
    List<ScreenCase> screens, {
    bool checkWords = true,
    bool tabs = true,
  }) async {
    final problems = <String>[];

    void noteError(String name) {
      final error = tester.takeException();
      if (error == null) return;
      // The first lines name the problem and the widget that caused it.
      final lines = '$error'.split('\n').where((line) => line.isNotEmpty);
      problems.add('$name threw: ${lines.take(6).join('\n  ')}');
    }

    if (tabs) {
      // Every tab after the first, then back to the first.
      final destinations = find.byType(NavigationDestination);
      final count = destinations.evaluate().length;
      for (final index in [for (var i = 1; i < count; i++) i, 0]) {
        await tester.tap(destinations.at(index));
        await settle(tester);
        noteError('tab $index');
      }
    }

    final navigator = appNavigatorKey.currentState!;
    for (final screen in screens) {
      final name = '${screen.route} (${screen.arguments ?? 'no arguments'})';
      navigator.pushNamed(screen.route, arguments: screen.arguments);
      await settle(tester);

      noteError(name);
      if (find.byType(NotFoundScreen).evaluate().isNotEmpty) {
        problems.add('$name opened the not-found screen');
      } else if (checkWords && find.text(screen.shows).evaluate().isEmpty) {
        problems.add('$name does not show "${screen.shows}"');
      }

      navigator.popUntil((route) => route.isFirst);
      await settle(tester);
    }
    return problems;
  }

  /// The driver's screens during the morning trip and then during the
  /// afternoon trip.
  Future<List<String>> openEveryDriverScreen(
    WidgetTester tester,
    FakeTrips trips, {
    bool checkWords = true,
  }) async {
    final problems = await openEveryScreen(
      tester,
      driverScreens(),
      checkWords: checkWords,
    );
    moveToAfternoon(trips);
    return [
      ...problems,
      ...await openEveryScreen(
        tester,
        afternoonScreens(),
        checkWords: checkWords,
        tabs: false,
      ),
    ];
  }

  test('the lists cover every screen name in Routes', () {
    expect({
      Routes.root,
      for (final screen in parentScreens()) screen.route,
      for (final screen in driverScreens()) screen.route,
      for (final screen in afternoonScreens()) screen.route,
    }, Routes.all);
  });

  group('parent', () {
    testWidgets('every screen opens on a phone and shows its content', (
      tester,
    ) async {
      await startSignedIn(tester);
      expect(await openEveryScreen(tester, parentScreens()), isEmpty);
    });

    testWidgets('every screen fits a small phone with large text', (
      tester,
    ) async {
      await startSignedIn(tester, size: smallPhoneScreen, textScale: 1.3);
      expect(await openEveryScreen(tester, parentScreens()), isEmpty);
    });

    testWidgets('every screen opens in the dark theme', (tester) async {
      await startSignedIn(tester, saved: {'theme': 'dark'});
      expect(await openEveryScreen(tester, parentScreens()), isEmpty);
    });

    testWidgets('every screen keeps working when the server is down: an '
        'error state, never a crash', (tester) async {
      usePhone(tester);
      final api = demoParentServer();
      await tester.pumpWidget(
        NovaSysApp(
          overrides: fakeOverrides(
            api,
            tokens: MemoryTokenStorage('saved.token'),
          ),
        ),
      );
      await settle(tester);

      goOffline(api);
      final problems = await openEveryScreen(
        tester,
        parentScreens(),
        checkWords: false,
      );
      // Screens that depend on a record they cannot load may show the
      // not-found screen; what matters here is that nothing throws.
      expect(problems.where((problem) => problem.contains('threw')), isEmpty);
      // The banner above every screen says why nothing loads.
      expect(
        find.text('Cannot reach the NovaSys server. Trying again…'),
        findsOneWidget,
      );
    });
  });

  group('driver', () {
    testWidgets('every screen opens on a phone and shows its content', (
      tester,
    ) async {
      final server = await startAsDriver(tester);
      expect(await openEveryDriverScreen(tester, server.trips), isEmpty);
      // Nothing the driver side asked for was missing from the fake server.
      expect(server.api.unhandled, isEmpty);
    });

    testWidgets('every screen fits a small phone with large text', (
      tester,
    ) async {
      final server = await startAsDriver(
        tester,
        size: smallPhoneScreen,
        textScale: 1.3,
      );
      expect(await openEveryDriverScreen(tester, server.trips), isEmpty);
    });

    // A driver reads the screen at arm's length, so very large text is
    // likely.
    testWidgets('every screen fits a small phone with very large text', (
      tester,
    ) async {
      final server = await startAsDriver(
        tester,
        size: smallPhoneScreen,
        textScale: 1.6,
      );
      // Only the layout is checked: with text this large, the words a
      // screen is known by may be further down a list than is built.
      expect(
        await openEveryDriverScreen(tester, server.trips, checkWords: false),
        isEmpty,
      );
    });

    testWidgets('every screen opens in the dark theme', (tester) async {
      final server = await startAsDriver(tester, saved: {'theme': 'dark'});
      expect(await openEveryDriverScreen(tester, server.trips), isEmpty);
    });

    testWidgets('every screen keeps working when the server is down in the '
        'middle of a trip: an error state, never a crash', (tester) async {
      final server = await startAsDriver(tester);

      goOffline(server.api);
      final problems = await openEveryScreen(
        tester,
        [...driverScreens(), ...afternoonScreens()],
        checkWords: false,
      );
      expect(problems.where((problem) => problem.contains('threw')), isEmpty);
      expect(
        find.text('Cannot reach the NovaSys server. Trying again…'),
        findsOneWidget,
      );
    });
  });
}