import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/services/location_service.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/driver/driver_home.dart';
import 'package:novasys_mobile/views/driver/sos/hold_button.dart';
import 'package:novasys_mobile/views/driver/sos/sos_screen.dart';
import 'package:novasys_mobile/views/driver/sos/sos_status_screen.dart';
import 'package:novasys_mobile/views/driver/trip/sos_button.dart';
import 'package:novasys_mobile/views/driver/trip/trip_live_view.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/samples.dart';

/// The emergency screens of the driver side, in the whole app: the demo
/// driver's morning trip is in progress and the fake server keeps the
/// alert the way the real one does (see [FakeTrips]).
void main() {
  const raisePath = '/api/driver/trips/1/sos';
  const cancelPath = '/api/driver/sos/7/cancel';

  late FakeTrips trips;
  late FakeApi api;
  late FakeRealtime realtime;
  late FakeLauncher launcher;

  setUpAll(loadAppFont);

  setUp(() {
    trips = FakeTrips()..start(1);
    realtime = FakeRealtime();
    launcher = FakeLauncher();
  });

  Future<void> startApp(WidgetTester tester) async {
    usePhone(tester);
    api = demoDriverServer(trips: trips);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: MemoryTokenStorage()..token = 'saved.token',
          realtime: realtime,
          launcher: launcher,
          location: FakeLocation(
            result: const LocationResult.found(
              LocationFix(point: GeoPoint(6.9, 79.86), accuracy: 8),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// Opens the running trip and, from it, the emergency screen.
  Future<void> openSosScreen(WidgetTester tester) async {
    await startApp(tester);
    await tester.tap(find.text('Continue trip'));
    await settle(tester);
    await tester.tap(find.byType(SosButton));
    await settle(tester);
    expect(find.byType(SosScreen), findsOneWidget);
  }

  /// Presses the round SOS button and keeps the finger on it for [time].
  Future<TestGesture> hold(WidgetTester tester, Duration time) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(HoldButton)),
    );
    // The press is recognised after a moment, then the ring fills.
    await tester.pump(const Duration(milliseconds: 150));
    for (var passed = Duration.zero;
        passed < time;
        passed += const Duration(milliseconds: 250)) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    return gesture;
  }

  /// The server tells the phone that the alert changed.
  void pushUpdate() => realtime.emitTrip(
    tripEvent('SOS_UPDATED', tripId: 1, payload: trips.sos),
  );

  group('reporting an emergency', () {
    testWidgets('the SOS button opens the emergency screen; opening it '
        'sends nothing', (tester) async {
      await openSosScreen(tester);

      expect(find.text('Morning trip · 0 students on board'), findsOneWidget);
      expect(find.text("What's happening?"), findsOneWidget);
      for (final type in [
        'Accident',
        'Breakdown',
        'Child unwell',
        'Security threat',
      ]) {
        expect(find.text(type), findsOneWidget);
      }
      // Until a type is chosen the button cannot be used, and says why.
      expect(find.text('Choose what is happening first'), findsOneWidget);
      expect(
        find.bySemanticsLabel('SOS. Choose what is happening first.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Sends your live location, trip and student list to NovaSys '
          'admins. It does not call emergency services.',
        ),
        findsOneWidget,
      );
      expect(api.callsTo('POST', raisePath), isEmpty);

      // Holding it now does nothing.
      final gesture = await hold(tester, const Duration(seconds: 4));
      await gesture.up();
      await settle(tester);
      expect(api.callsTo('POST', raisePath), isEmpty);
      expect(find.byType(SosScreen), findsOneWidget);
    });

    testWidgets('"Anyone hurt? Call 1990" dials at once', (tester) async {
      await openSosScreen(tester);

      await tapVisible(tester, find.text('Anyone hurt? Call 1990'));
      await settle(tester);

      expect(launcher.called, ['1990']);
      expect(api.callsTo('POST', raisePath), isEmpty);
    });

    testWidgets('letting go before three seconds sends nothing', (
      tester,
    ) async {
      await openSosScreen(tester);
      await tester.tap(find.text('Breakdown'));
      await tester.pump();
      expect(find.text('Hold for 3 seconds'), findsOneWidget);

      // A bump on the road: two seconds, then the finger lifts.
      final gesture = await hold(tester, const Duration(seconds: 2));
      await gesture.up();
      await settle(tester);
      // Even well after the three seconds, nothing was sent.
      await tester.pump(const Duration(seconds: 3));

      expect(api.callsTo('POST', raisePath), isEmpty);
      expect(find.byType(SosScreen), findsOneWidget);
      expect(find.byType(SosStatusScreen), findsNothing);
    });

    testWidgets('a short tap sends nothing', (tester) async {
      await openSosScreen(tester);
      await tester.tap(find.text('Accident'));
      await tester.pump();

      await tester.tap(find.byType(HoldButton));
      await settle(tester);

      expect(api.callsTo('POST', raisePath), isEmpty);
    });

    testWidgets('holding for three seconds sends the type and the '
        'position, and opens the status', (tester) async {
      await openSosScreen(tester);
      await tester.tap(find.text('Breakdown'));
      await tester.pump();

      final gesture = await hold(tester, const Duration(milliseconds: 3250));
      await settle(tester);
      await gesture.up();
      await settle(tester);

      expect(api.callsTo('POST', raisePath).single.json, {
        'sosType': 'BREAKDOWN',
        'latitude': 6.9,
        'longitude': 79.86,
      });
      // The status replaces the emergency screen: Back leads to the trip.
      expect(find.byType(SosStatusScreen), findsOneWidget);
      expect(find.byType(SosScreen), findsNothing);
      expect(find.text('SOS ACTIVE · BREAKDOWN'), findsOneWidget);
      expect(find.text('Alerting admins…'), findsOneWidget);
      expect(find.text('SOS sent'), findsOneWidget);
      expect(find.text('Waiting for an admin'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester);

      expect(find.byType(TripLiveView), findsOneWidget);
      // The trip screen keeps the way back to the open alert in sight.
      expect(find.text('SOS is active'), findsOneWidget);
      expect(
        find.bySemanticsLabel('SOS is active. Open its status.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Open status'));
      await settle(tester);
      expect(find.byType(SosStatusScreen), findsOneWidget);
    });

    testWidgets('the alert cannot be sent: said in capitals, with the '
        'number to call', (tester) async {
      await openSosScreen(tester);
      api.offline('POST', raisePath);
      await tester.tap(find.text('Accident'));
      await tester.pump();

      final gesture = await hold(tester, const Duration(milliseconds: 3250));
      await settle(tester);
      await gesture.up();
      await settle(tester);

      expect(find.text('The alert was NOT sent'), findsOneWidget);
      expect(
        find.textContaining('If anyone is hurt, call 1990 now.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(TextButton, 'OK'));
      await settle(tester);

      // Still on the emergency screen, ready for another try.
      expect(find.byType(SosScreen), findsOneWidget);
      expect(find.byType(SosStatusScreen), findsNothing);
      expect(find.text('Hold for 3 seconds'), findsOneWidget);
    });

    testWidgets('with a screen reader: every step can be pressed, and a '
        'long press sends the alert', (tester) async {
      await startApp(tester);
      await tester.tap(find.text('Continue trip'));
      await settle(tester);

      // The actions are sent the way TalkBack sends them, not as touches.
      tester.semantics.tap(find.semantics.byLabel('SOS: report an emergency'));
      await settle(tester);
      expect(find.byType(SosScreen), findsOneWidget);

      tester.semantics.tap(find.semantics.byLabel('Breakdown'));
      await settle(tester);
      // A screen reader cannot hold a button for three seconds; its long
      // press is the deliberate gesture instead.
      tester.semantics.longPress(
        find.semantics.byLabel(
          'Send SOS. Hold for 3 seconds, or press and hold with a screen '
          'reader.',
        ),
      );
      await settle(tester);

      expect(api.callsTo('POST', raisePath).single.json['sosType'], 'BREAKDOWN');
      expect(find.byType(SosStatusScreen), findsOneWidget);

      tester.semantics.tap(find.semantics.byLabel('Call Ambulance, 1990'));
      await settle(tester);
      expect(launcher.called, ['1990']);
    });

    testWidgets('closing the screen sends nothing', (tester) async {
      await openSosScreen(tester);
      await tester.tap(find.text('Child unwell'));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Close without sending'));
      await settle(tester);

      expect(find.byType(TripLiveView), findsOneWidget);
      expect(api.callsTo('POST', raisePath), isEmpty);
      expect(find.text('SOS is active'), findsNothing);
    });
  });

  group('the status of an alert', () {
    // The alert was sent before the app was closed.
    setUp(() => trips.raiseSos(1, 'BREAKDOWN'));

    testWidgets('reopening the app returns to it: what was sent and what '
        'happens next', (tester) async {
      await startApp(tester);

      expect(find.byType(SosStatusScreen), findsOneWidget);
      expect(find.text('Morning trip · 0 students on board'), findsOneWidget);
      expect(find.text('SOS ACTIVE · BREAKDOWN'), findsOneWidget);
      expect(find.text('Alerting admins…'), findsOneWidget);
      expect(find.text('SOS sent'), findsOneWidget);
      expect(find.text('Waiting for an admin'), findsOneWidget);
      expect(find.text('All admins were alerted'), findsOneWidget);
      expect(find.text('Resolved'), findsOneWidget);
      expect(
        find.text('An admin closes the alert when all are safe'),
        findsOneWidget,
      );
      expect(find.text('Not yet informed'), findsOneWidget);
      expect(find.text('Cancel · it was a mistake'), findsOneWidget);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('an administrator acknowledges: the screen follows at '
        'once', (tester) async {
      await startApp(tester);

      trips.acknowledgeSos(by: 'Admin Nimal');
      pushUpdate();
      await settle(tester);

      expect(find.text('HELP IS ON THE WAY · BREAKDOWN'), findsOneWidget);
      expect(find.text('Help is coming'), findsOneWidget);
      expect(find.text('Admin Nimal acknowledged'), findsOneWidget);
      expect(find.text('Waiting for an admin'), findsNothing);
      // Not over yet: it can still be cancelled.
      expect(find.text('Cancel · it was a mistake'), findsOneWidget);
    });

    testWidgets('an administrator resolves it: closed, with how it ended', (
      tester,
    ) async {
      await startApp(tester);

      trips
        ..acknowledgeSos()
        ..resolveSos(resolution: 'A standby van collected the students.');
      pushUpdate();
      await settle(tester);

      expect(find.text('Alert closed'), findsOneWidget);
      expect(
        find.text('A standby van collected the students.'),
        findsOneWidget,
      );
      expect(find.text('Cancel · it was a mistake'), findsNothing);
      expect(find.text('Back to the trip'), findsOneWidget);
    });

    testWidgets('closed while the phone was not listening: found by '
        'asking the server', (tester) async {
      await startApp(tester);
      trips.resolveSos();

      // No event arrived. The server is asked again when the connection
      // returns (and every ten seconds: see the controller's tests, which
      // can move the clock).
      realtime.emitReconnected();
      await settle(tester);

      expect(find.text('Alert closed'), findsOneWidget);
      expect(find.text('An admin closed this alert.'), findsOneWidget);
      expect(find.text('Back to the trip'), findsOneWidget);
    });

    testWidgets('the emergency numbers dial 1990, 119 and 110', (tester) async {
      await startApp(tester);

      for (final service in ['Ambulance', 'Police', 'Fire']) {
        await tapVisible(tester, find.text(service));
        await settle(tester);
      }

      expect(launcher.called, ['1990', '119', '110']);
    });

    testWidgets('Cancel asks first; "Keep the alert" keeps it', (tester) async {
      await startApp(tester);

      await tester.tap(find.text('Cancel · it was a mistake'));
      await settle(tester);
      expect(find.text('Cancel the alert?'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Keep the alert'));
      await settle(tester);

      expect(api.callsTo('POST', cancelPath), isEmpty);
      expect(find.text('Alerting admins…'), findsOneWidget);
      expect(find.text('Cancel · it was a mistake'), findsOneWidget);
    });

    testWidgets('cancelling closes the alert and leads back', (tester) async {
      await startApp(tester);

      await tester.tap(find.text('Cancel · it was a mistake'));
      await settle(tester);
      await tester.tap(
        find.widgetWithText(TextButton, 'Yes, cancel the alert'),
      );
      await settle(tester);

      expect(api.callsTo('POST', cancelPath), hasLength(1));
      expect(find.text('Alert cancelled'), findsOneWidget);
      expect(find.text('You cancelled the alert'), findsOneWidget);
      expect(find.text('Cancelled by the driver'), findsOneWidget);
      expect(find.text('Cancel · it was a mistake'), findsNothing);

      await tester.tap(find.text('Back to the trip'));
      await settle(tester);

      // The status screen was opened over the tabs when the app started.
      expect(find.byType(SosStatusScreen), findsNothing);
      expect(find.byType(DriverHome), findsOneWidget);

      // The SOS button of the trip is ready for a new alert.
      await tester.tap(find.text('Continue trip'));
      await settle(tester);
      expect(find.text('SOS is active'), findsNothing);
      expect(find.bySemanticsLabel('SOS: report an emergency'), findsOneWidget);
    });

    testWidgets('cancelling an alert an administrator has just closed: '
        'the refusal is shown, then what is true now', (tester) async {
      await startApp(tester);
      trips.resolveSos();

      await tester.tap(find.text('Cancel · it was a mistake'));
      await settle(tester);
      await tester.tap(
        find.widgetWithText(TextButton, 'Yes, cancel the alert'),
      );
      await settle(tester);

      expect(find.text('The alert could not be cancelled'), findsOneWidget);
      expect(find.text('This alert is already closed.'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'OK'));
      await settle(tester);

      expect(find.text('Alert closed'), findsOneWidget);
      expect(find.text('Back to the trip'), findsOneWidget);
    });

    testWidgets('no connection while cancelling: the alert stays open', (
      tester,
    ) async {
      await startApp(tester);
      api.offline('POST', cancelPath);

      await tester.tap(find.text('Cancel · it was a mistake'));
      await settle(tester);
      await tester.tap(
        find.widgetWithText(TextButton, 'Yes, cancel the alert'),
      );
      await settle(tester);

      expect(find.text('The alert could not be cancelled'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'OK'));
      await settle(tester);
      expect(find.text('Alerting admins…'), findsOneWidget);
      expect(find.text('Cancel · it was a mistake'), findsOneWidget);
    });
  });
}
