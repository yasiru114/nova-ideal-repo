import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/core/formatters/formatters.dart';
import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/auth/welcome_screen.dart';
import 'package:novasys_mobile/views/common/support/help_screen.dart';
import 'package:novasys_mobile/views/driver/alerts/driver_alerts_screen.dart';
import 'package:novasys_mobile/views/driver/driver_home.dart';
import 'package:novasys_mobile/views/driver/driver_shell.dart';
import 'package:novasys_mobile/views/driver/payments/driver_payments_view.dart';
import 'package:novasys_mobile/views/driver/setup/setup_screen.dart';
import 'package:novasys_mobile/views/driver/sos/sos_status_screen.dart';
import 'package:novasys_mobile/views/driver/suspended/suspended_screen.dart';
import 'package:novasys_mobile/views/driver/trip/trip_screen.dart';
import 'package:novasys_mobile/views/driver/verification/approved_screen.dart';
import 'package:novasys_mobile/views/driver/verification/verification_screen.dart';
import 'package:novasys_mobile/views/parent/parent_shell.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

/// The whole app for a driver, started the way `main()` starts it, against
/// a fake server that answers like the demo driver accounts.
///
/// What a driver sees first depends on the state of the account. Each
/// state has its own captured account (see [demoDriverServer]); these
/// tests open the app as each of them.
void main() {
  late MemoryTokenStorage tokens;
  late FakeRealtime realtime;
  late FakeLocation location;

  setUpAll(loadAppFont);

  setUp(() {
    // A saved session: the app opens signed in.
    tokens = MemoryTokenStorage()..token = 'saved.token';
    realtime = FakeRealtime();
    location = FakeLocation();
  });

  Future<void> startApp(WidgetTester tester, FakeApi api) async {
    usePhone(tester);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: tokens,
          realtime: realtime,
          location: location,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  /// Requests the tabs make. A driver who may not use the tabs yet must
  /// not send any of them.
  Iterable<RecordedCall> workCalls(FakeApi api) => api.calls.where(
    (call) =>
        call.path.startsWith('/api/driver/trips') ||
        call.path.startsWith('/api/driver/requests') ||
        call.path.startsWith('/api/driver/sos'),
  );

  group('a verified driver', () {
    testWidgets('signing in opens the driver side with its four tabs', (
      tester,
    ) async {
      tokens.token = null;
      final api = demoDriverServer();
      await startApp(tester, api);

      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Sign in'));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).at(0), '+94712345001');
      await tester.enterText(find.byType(TextFormField).at(1), 'Driver@123');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Sign in'));
      await settle(tester);

      expect(find.byType(DriverShell), findsOneWidget);
      expect(find.byType(DriverHome), findsOneWidget);
      expect(find.byType(ParentShell), findsNothing);
      expect(find.text('Hi Ruwan'), findsOneWidget);
      final bar = find.byType(NavigationBar);
      for (final label in ['Today', 'Requests', 'Payments', 'Account']) {
        expect(find.descendant(of: bar, matching: find.text(label)), findsOne);
      }
      // The bell counts the unread notification.
      expect(find.bySemanticsLabel('Notifications, 1 unread'), findsOneWidget);

      // Both trips of today, the morning one first and highlighted, each
      // with the size of its route and a way to look at it beforehand.
      expect(find.text('Morning trip'), findsOneWidget);
      expect(find.text('4 students · 2 schools'), findsOneWidget);
      expect(find.text('5 stops · 16.0 km · About 48 min'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('4 stops · 14.8 km · About 43 min'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Afternoon trip'), findsOneWidget);
      expect(find.text('3 students · 2 schools'), findsOneWidget);
      expect(find.text('Start trip'), findsNWidgets(2));
      expect(find.text('View route'), findsNWidgets(2));

      // No parent request is made for a driver, and the fake server knew
      // an answer to everything the driver side asked.
      expect(
        api.calls.where((call) => call.path.startsWith('/api/parent')),
        isEmpty,
      );
      expect(api.unhandled, isEmpty);
      expect(realtime.connectedToken, 'FIXTURE.TOKEN');
      expect(realtime.hasNotificationListener, isTrue);
    });

    testWidgets('each tab shows the account\'s own data', (tester) async {
      final api = demoDriverServer();
      await startApp(tester, api);

      // Today: the counters, under the two trips, come from the requests
      // and the earnings.
      await tester.scrollUntilVisible(
        find.bySemanticsLabel('New requests: 1'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.bySemanticsLabel('Unpaid fees: 4'), findsOneWidget);

      await openTab(tester, 'Requests');
      expect(find.text('Transport requests'), findsOneWidget);
      expect(find.text('Waiting for your answer (1)'), findsOneWidget);
      expect(find.text('Amaya Silva'), findsOneWidget);
      expect(find.text('Approve seat'), findsOneWidget);

      await openTab(tester, 'Payments');
      // The tab opens on the month it is now, by the phone's own clock
      // (a widget test cannot move that clock, so the name is worked out
      // here instead of being written down).
      final today = ColomboTime.today(DateTime.now());
      expect(
        find.text(Fmt.month(Month(today.year, today.month))),
        findsOneWidget,
      );
      expect(find.text('Students (4)'), findsOneWidget);
      expect(find.text('Sanuli Perera'), findsOneWidget);

      await openTab(tester, 'Account');
      expect(find.text('Ruwan Jayasinghe'), findsOneWidget);
      expect(find.text('+94712345001 · Verified driver'), findsOneWidget);
      expect(find.text('WP PH-4521'), findsOneWidget);

      expect(api.unhandled, isEmpty);
    });

    testWidgets('the bell opens the notifications', (tester) async {
      await startApp(tester, demoDriverServer());

      await tester.tap(find.bySemanticsLabel('Notifications, 1 unread'));
      await settle(tester);

      expect(find.byType(DriverAlertsScreen), findsOneWidget);
      expect(find.text('New seat request'), findsOneWidget);
    });

    testWidgets('starting a trip asks first, then opens the trip and '
        'shares the location', (tester) async {
      final trips = FakeTrips();
      final api = demoDriverServer(trips: trips);
      await startApp(tester, api);
      expect(location.isListening, isFalse);

      await tester.tap(find.text('Start trip').first);
      await settle(tester);
      expect(find.text('Start the trip?'), findsOneWidget);
      // Nothing is sent before the driver confirms.
      expect(api.callsTo('POST', '/api/driver/trips/1/start'), isEmpty);

      await tester.tap(find.widgetWithText(TextButton, 'Start trip'));
      await settle(tester);

      expect(api.callsTo('POST', '/api/driver/trips/1/start'), hasLength(1));
      // The trip opens on the way to its first stop.
      expect(find.byType(TripScreen), findsOneWidget);
      expect(find.text('Pick up at 3 Station Road, Kotte'), findsOneWidget);
      expect(
        api.callsTo('GET', '/api/driver/trips/1/directions'),
        isNotEmpty,
      );
      expect(location.isListening, isTrue);
      expect(realtime.subscribedTrips, {1});
      expect(api.unhandled, isEmpty);
    });

    testWidgets('a trip that was running when the app was closed is taken '
        'up again: its location is shared without opening it', (tester) async {
      final trips = FakeTrips()..start(1);
      final api = demoDriverServer(trips: trips);

      await startApp(tester, api);

      // Still on the Today tab ...
      expect(find.byType(TripScreen), findsNothing);
      expect(find.text('In progress'), findsOneWidget);
      expect(find.text('Continue trip'), findsOneWidget);
      // ... the other trip cannot be started meanwhile, and says why.
      expect(
        find.text('Finish the trip in progress before starting this one.'),
        findsOneWidget,
      );
      // ... and the trip is live again.
      expect(location.isListening, isTrue);
      expect(realtime.subscribedTrips, {1});
    });

    testWidgets('reopening the app during an open SOS returns to its '
        'status screen', (tester) async {
      final trips = FakeTrips()
        ..start(1)
        ..raiseSos(1, 'BREAKDOWN');

      await startApp(tester, demoDriverServer(trips: trips));

      expect(find.byType(SosStatusScreen), findsOneWidget);
      expect(find.text('SOS sent'), findsOneWidget);
      expect(find.text('Waiting for an admin'), findsOneWidget);
      expect(find.text('Cancel · it was a mistake'), findsOneWidget);
    });

    testWidgets('the account cannot be loaded: the reason, Retry and Sign '
        'out', (tester) async {
      final api = demoDriverServer()
        ..fail('GET', '/api/driver/profile', 500, 'Internal Server Error');

      await startApp(tester, api);

      expect(find.byType(DriverHome), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(workCalls(api), isEmpty);

      // The server is back.
      api.fixture('GET', '/api/driver/profile', 'driver_profile');
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.byType(DriverHome), findsOneWidget);
      expect(find.text('Hi Ruwan'), findsOneWidget);
    });
  });

  group('documents still missing', () {
    FakeApi server() => demoDriverServer(
      profile: 'driver_profile_no_documents',
      documents: 'driver_documents_incomplete',
    );

    testWidgets('the verification screen, and nothing else', (tester) async {
      final api = server();
      await startApp(tester, api);

      expect(find.byType(VerificationScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Verify your documents'), findsOneWidget);
      expect(find.text('Required documents · 2 of 4'), findsOneWidget);
      expect(find.text('Police clearance report'), findsOneWidget);
      expect(find.text('Vehicle insurance (optional)'), findsOneWidget);

      // Two required documents are missing: it cannot be sent yet.
      expect(
        find.text('Add every required document to continue.'),
        findsOneWidget,
      );
      final submit = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Submit for review'),
      );
      expect(submit.onPressed, isNull);

      // Trips, requests and SOS are not asked for.
      expect(workCalls(api), isEmpty);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('help and sign out stay in reach', (tester) async {
      await startApp(tester, server());

      // The link is under the list of documents.
      await tester.scrollUntilVisible(
        find.text('Help & support'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, find.text('Help & support'));
      await settle(tester);
      expect(find.byType(HelpScreen), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester);

      await tester.tap(find.text('Sign out'));
      await settle(tester);
      expect(find.text('Sign out?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Sign out').last);
      await settle(tester);

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(tokens.token, isNull);
      expect(realtime.connectedToken, isNull);
    });
  });

  testWidgets('documents rejected: the admin\'s reason, and "Send again"', (
    tester,
  ) async {
    // HAND-WRITTEN: no demo driver is rejected and the live test may not
    // reject one, so the two changed fields follow docs/API.md.
    final api =
        demoDriverServer(
          profile: 'driver_profile_no_documents',
          documents: 'driver_documents',
        )..reply(
          'GET',
          '/api/driver/profile',
          fixtureWith('driver_profile_no_documents', {
            'verificationStatus': 'REJECTED',
            'reviewNote': 'The licence photo is too dark to read.',
          }),
        );

    await startApp(tester, api);

    expect(find.byType(VerificationScreen), findsOneWidget);
    expect(find.text('Your documents were not accepted'), findsOneWidget);
    expect(
      find.textContaining('The licence photo is too dark to read.'),
      findsOneWidget,
    );
    expect(find.text('Send again for review'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(workCalls(api), isEmpty);
  });

  group('under review', () {
    FakeApi server() => demoDriverServer(
      profile: 'driver_profile_under_review',
      documents: 'driver_documents_under_review',
    );

    /// The same account after an administrator approved it.
    Map<String, dynamic> approved() => fixtureWith(
      'driver_profile_under_review',
      {'verificationStatus': 'APPROVED'},
    );

    testWidgets('the waiting screen with "Check again"', (tester) async {
      final api = server();
      await startApp(tester, api);

      expect(find.byType(VerificationScreen), findsOneWidget);
      expect(find.text('Under review'), findsWidgets);
      expect(find.text('Check again'), findsOneWidget);
      expect(find.text('Submit for review'), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(workCalls(api), isEmpty);
    });

    testWidgets('"Check again" after the approval opens the tabs', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);

      api.reply('GET', '/api/driver/profile', approved());
      await tester.tap(find.text('Check again'));
      await settle(tester);

      expect(find.byType(DriverHome), findsOneWidget);
      expect(find.text('Hi Kumari'), findsOneWidget);
      // Only now are the trips asked for.
      expect(api.callsTo('GET', '/api/driver/trips/today'), hasLength(1));
    });

    testWidgets('the approval notification opens the tabs by itself', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);

      api.reply('GET', '/api/driver/profile', approved());
      realtime.emitNotification(
        AppNotification.fromJson(
          (fixtureList('live_driver_notifications_approved').first as Map)
              .cast<String, dynamic>(),
        ),
      );
      await settle(tester);

      expect(find.byType(DriverHome), findsOneWidget);
    });
  });

  group('approved, account not set up', () {
    FakeApi server() => demoDriverServer(
      profile: 'live_driver_profile_approved',
      documents: 'live_documents_uploaded',
    );

    testWidgets('"You\'re approved" with the steps that are left', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);

      expect(find.byType(ApprovedScreen), findsOneWidget);
      expect(find.text("You're approved"), findsOneWidget);
      expect(find.text('Next: finish your account'), findsOneWidget);
      // The price per km has a default; the other three steps are open.
      expect(find.text('1 of 4 steps done'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(workCalls(api), isEmpty);

      await tester.tap(find.text('Complete account'));
      await settle(tester);
      expect(find.byType(SetupScreen), findsOneWidget);
    });

    testWidgets('"Finish later" opens the tabs with a reminder', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);

      await tester.tap(find.text('Finish later'));
      await settle(tester);

      expect(find.byType(DriverHome), findsOneWidget);
      expect(find.text('Complete your account'), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
      expect(api.callsTo('GET', '/api/driver/trips/today'), hasLength(1));

      // The reminder leads to the setup steps.
      await tester.tap(find.text('Complete your account'));
      await settle(tester);
      expect(find.byType(SetupScreen), findsOneWidget);
    });
  });

  group('suspended', () {
    FakeApi server() => demoDriverServer(profile: 'driver_profile_suspended');

    testWidgets('the suspended screen with the reason, and no tabs', (
      tester,
    ) async {
      final api = server();
      await startApp(tester, api);

      expect(find.byType(SuspendedScreen), findsOneWidget);
      expect(find.text('Your account is suspended'), findsOneWidget);
      expect(
        find.text(
          'Vehicle insurance expired. Students cannot travel in an '
          'uninsured vehicle.',
        ),
        findsOneWidget,
      );
      expect(find.text("You can't start trips or accept requests"), findsOne);
      expect(find.byType(NavigationBar), findsNothing);
      expect(workCalls(api), isEmpty);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('support and the payments can still be opened', (tester) async {
      await startApp(tester, server());

      await tapVisible(tester, find.text('Contact support'));
      await settle(tester);
      expect(find.byType(HelpScreen), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester);

      await tapVisible(tester, find.text('View my payments'));
      await settle(tester);
      expect(find.byType(DriverPaymentsScreen), findsOneWidget);
      expect(find.text('Students (4)'), findsOneWidget);
    });

    testWidgets('a driver who is suspended while the app is open loses the '
        'tabs at once', (tester) async {
      final api = demoDriverServer();
      await startApp(tester, api);
      expect(find.byType(DriverHome), findsOneWidget);

      api.reply(
        'GET',
        '/api/driver/profile',
        fixtureWith('driver_profile', {
          'suspended': true,
          'suspensionReason': 'A complaint is being investigated.',
        }),
      );
      // The server tells the driver with a notification.
      realtime.emitNotification(
        AppNotification.fromJson({
          'id': 90,
          'type': 'SYSTEM',
          'title': 'Your account has been suspended',
          'message': 'A complaint is being investigated.',
          'read': false,
          'createdAt': '2026-11-25T02:00:00Z',
        }),
      );
      await settle(tester);

      expect(find.byType(SuspendedScreen), findsOneWidget);
      expect(find.text('A complaint is being investigated.'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });
  });
}
