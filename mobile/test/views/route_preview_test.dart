import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/common/app_card.dart';
import 'package:novasys_mobile/views/common/buttons.dart';
import 'package:novasys_mobile/views/driver/driver_home.dart';
import 'package:novasys_mobile/views/driver/today/trip_card.dart';
import 'package:novasys_mobile/views/driver/trip/route_preview_screen.dart';
import 'package:novasys_mobile/views/driver/trip/trip_live_view.dart';
import 'package:novasys_mobile/views/driver/widgets/health_note.dart';
import 'package:novasys_mobile/views/driver/widgets/route_overview.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/samples.dart';

/// "View route" on a trip card of the Today tab: the plan of that trip,
/// to look at before setting off, without starting anything.
///
/// The app is started as the demo driver (Ruwan, four students) against
/// the fake server that keeps his two trips of today (see [FakeTrips]).
/// Their stops, in the server's driving order, are listed at the top of
/// `driver_trip_test.dart`.
void main() {
  const sanuliNote = 'Sanuli: Peanuts (severe) · Mild asthma - inhaler in bag';

  late FakeTrips trips;
  late FakeApi api;
  late FakeLocation location;

  setUpAll(loadAppFont);

  setUp(() {
    trips = FakeTrips();
    api = demoDriverServer(trips: trips);
    location = FakeLocation();
  });

  /// Starts the app signed in as the driver, on the Today tab.
  Future<void> openApp(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
  }) async {
    usePhone(tester, size: size, textScale: textScale);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: MemoryTokenStorage('saved.token'),
          location: location,
        ),
      ),
    );
    await settle(tester);
    expect(find.byType(DriverHome), findsOneWidget);
  }

  /// "View route" on the card of the trip called [title].
  Finder viewRouteOf(String title) => find.descendant(
    of: find.ancestor(of: find.text(title), matching: find.byType(TripCard)),
    matching: find.widgetWithText(SecondaryButton, 'View route'),
  );

  /// Taps "View route" on the card of the trip called [title]; the
  /// afternoon trip's card is further down the Today tab.
  Future<void> viewRoute(WidgetTester tester, String title) async {
    await tester.scrollUntilVisible(
      viewRouteOf(title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(viewRouteOf(title));
    await settle(tester);
    expect(find.byType(RoutePreviewScreen), findsOneWidget);
  }

  /// The list of stops in the panel over the map.
  Finder stopList() => find
      .descendant(
        of: find.byType(RouteOverview),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Scrolls the panel until [text] is on screen.
  Future<void> showStop(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(find.text(text), 120, scrollable: stopList());
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// The card of the stop called [name] in the list.
  Finder stopCard(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(AppCard));

  /// Requests that would mean a trip was started or is being driven.
  Iterable<RecordedCall> drivingCalls() => api.calls.where(
    (call) =>
        call.method == 'POST' ||
        call.path.endsWith('/directions') ||
        call.path.endsWith('/location'),
  );

  testWidgets('the morning trip: the homes first, then the schools, each '
      'with the drive to it, the totals and when it starts', (tester) async {
    await openApp(tester);

    await viewRoute(tester, 'Morning trip');

    expect(find.text('Route preview'), findsOneWidget);
    expect(find.text('Morning trip'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Map of the route with 5 stops in driving order.'),
      findsOneWidget,
    );
    // Its markers are read in driving order, the start first.
    expect(
      find.bySemanticsLabel(
        'Start of the route\n'
        'Stop 1: 3 Station Road, Kotte\n'
        'Stop 2: 42 Lake Drive, Rajagiriya\n'
        'Stop 3: 15 Nawala Road, Nawala\n'
        'Stop 4: Visakha Vidyalaya\n'
        'Stop 5: Royal College',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Show the whole route'), findsOneWidget);
    expect(find.text('Stops in order'), findsOneWidget);
    // A plan, not a trip under way: the parts are "First" and "Then".
    expect(
      find.bySemanticsLabel('Part 1 of 2: Pick up at homes. First'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Part 2 of 2: Drop at schools. Then'),
      findsOneWidget,
    );
    expect(find.text('5 stops'), findsOneWidget);
    expect(find.text('16.0 km'), findsOneWidget);
    expect(find.text('About 48 min'), findsOneWidget);
    expect(find.text('Starts 06:15'), findsOneWidget);
    expect(
      find.text('Road directions unavailable, showing straight lines'),
      findsNothing,
    );

    await showStop(tester, '1 · PICK UP AT HOMES');
    await showStop(tester, '3 Station Road, Kotte');
    expect(find.text('Home · Hiruni'), findsOneWidget);
    expect(find.text('3.4 km · 8 min drive'), findsOneWidget);
    await showStop(tester, 'Home · Sanuli · Kavin');
    expect(find.text('42 Lake Drive, Rajagiriya'), findsOneWidget);
    expect(find.text('2.9 km · 7 min drive'), findsOneWidget);
    // What the driver has to know before a child gets on; a screen
    // reader says it with the stop.
    await showStop(tester, sanuliNote);
    expect(
      find.bySemanticsLabel(
        'Stop 2: 42 Lake Drive, Rajagiriya, Home, Sanuli, Kavin, '
        '2.9 km · 7 min drive, Health note: $sanuliNote',
      ),
      findsOneWidget,
    );
    await showStop(tester, 'Home · Thisal');
    expect(find.text('15 Nawala Road, Nawala'), findsOneWidget);
    expect(find.text('2.0 km · 5 min drive'), findsOneWidget);
    await showStop(tester, '2 · DROP AT SCHOOLS');
    await showStop(tester, 'School · Sanuli · Hiruni');
    expect(find.text('5.3 km · 13 min drive'), findsOneWidget);
    // The note stands where the child gets on, not where she gets off.
    expect(
      find.descendant(
        of: stopCard('Visakha Vidyalaya'),
        matching: find.byType(HealthNote),
      ),
      findsNothing,
    );
    await showStop(tester, 'School · Kavin · Thisal');
    expect(find.text('Royal College'), findsOneWidget);
    expect(find.text('2.4 km · 6 min drive'), findsOneWidget);
    // Nothing on a plan is done or under way, and nobody is absent.
    expect(find.text('Done'), findsNothing);
    expect(find.text('Now'), findsNothing);
    expect(find.text('Absent today'), findsNothing);
    expect(api.unhandled, isEmpty);
  });

  testWidgets('looking at the route starts nothing', (tester) async {
    await openApp(tester);

    await viewRoute(tester, 'Morning trip');

    // No button here starts the trip ...
    expect(find.text('Start trip'), findsNothing);
    // ... and nothing was sent that starts or drives one.
    expect(drivingCalls(), isEmpty);
    expect(location.isListening, isFalse);
    expect(find.byType(TripLiveView), findsNothing);

    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester);

    // Back on Today the trip is as it was.
    expect(find.byType(RoutePreviewScreen), findsNothing);
    expect(find.text('Start trip'), findsWidgets);
    expect(trips.detail(1)['trip']['status'], 'SCHEDULED');
  });

  testWidgets('the afternoon trip is the other way round: the schools '
      'first, then the homes', (tester) async {
    await openApp(tester);

    await viewRoute(tester, 'Afternoon trip');

    expect(find.text('Afternoon trip'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Map of the route with 4 stops in driving order.'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Part 1 of 2: Collect at schools. First'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Part 2 of 2: Drop at homes. Then'),
      findsOneWidget,
    );
    // Hiruni only travels in the morning.
    expect(find.text('4 stops'), findsOneWidget);
    expect(find.text('14.8 km'), findsOneWidget);
    expect(find.text('About 43 min'), findsOneWidget);
    expect(find.text('Starts 13:30'), findsOneWidget);

    await showStop(tester, '1 · COLLECT AT SCHOOLS');
    await showStop(tester, 'School · Sanuli');
    expect(find.text('Visakha Vidyalaya'), findsOneWidget);
    expect(find.text('5.5 km · 13 min drive'), findsOneWidget);
    // In the afternoon Sanuli gets on at her school: the note is there.
    await showStop(tester, sanuliNote);
    expect(
      find.descendant(
        of: stopCard('Visakha Vidyalaya'),
        matching: find.byType(HealthNote),
      ),
      findsOneWidget,
    );
    await showStop(tester, 'School · Kavin · Thisal');
    expect(find.text('2.4 km · 6 min drive'), findsOneWidget);
    await showStop(tester, '2 · DROP AT HOMES');
    await showStop(tester, 'Home · Thisal');
    expect(find.text('15 Nawala Road, Nawala'), findsOneWidget);
    expect(find.text('4.9 km · 12 min drive'), findsOneWidget);
    await showStop(tester, 'Home · Sanuli · Kavin');
    expect(find.text('42 Lake Drive, Rajagiriya'), findsOneWidget);
    expect(find.text('2.0 km · 5 min drive'), findsOneWidget);
    expect(find.text('Hiruni'), findsNothing);
    expect(drivingCalls(), isEmpty);
  });

  testWidgets('a student reported absent after Today was loaded: the stop '
      'is left out and the student is named under "Absent today"', (
    tester,
  ) async {
    await openApp(tester);
    expect(find.text('5 stops · 16.0 km · About 48 min'), findsOneWidget);
    // Hiruni's parent reports her absent; the app is not told.
    trips.mark(1, 4, 'ABSENT');

    await viewRoute(tester, 'Morning trip');

    // Opening the preview asked the server again.
    expect(
      find.bySemanticsLabel('Map of the route with 4 stops in driving order.'),
      findsOneWidget,
    );
    expect(find.text('4 stops'), findsOneWidget);
    await showStop(tester, '42 Lake Drive, Rajagiriya');
    expect(find.text('3 Station Road, Kotte'), findsNothing);
    await showStop(tester, 'School · Sanuli');
    await showStop(tester, 'Absent today');
    await showStop(tester, 'Hiruni Bandara');
    expect(find.text('Absent'), findsOneWidget);
  });

  testWidgets('every student of the trip is absent: no stops, said in '
      'words', (tester) async {
    for (final studentId in [1, 2, 3]) {
      trips.mark(2, studentId, 'ABSENT');
    }
    await openApp(tester);

    await viewRoute(tester, 'Afternoon trip');

    expect(find.text('0 stops'), findsOneWidget);
    await showStop(
      tester,
      'There are no stops: every student of this trip is reported absent '
      'today.',
    );
    await showStop(tester, 'Thisal Gunawardena');
    expect(find.text('Absent'), findsWidgets);
  });

  testWidgets('while the morning trip is under way the afternoon route '
      'can be looked at, and the running trip is left alone', (tester) async {
    trips.start(1);
    await openApp(tester);
    final before = api.calls.length;

    // Only a trip that has not started offers the preview.
    await tester.scrollUntilVisible(
      viewRouteOf('Afternoon trip'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('View route'), findsOneWidget);
    await viewRoute(tester, 'Afternoon trip');

    expect(find.text('4 stops'), findsOneWidget);
    expect(find.text('Starts 13:30'), findsOneWidget);
    expect(
      api.calls.skip(before).where(
        (call) =>
            call.method == 'POST' ||
            call.path.endsWith('/directions') ||
            call.path.endsWith('/location'),
      ),
      isEmpty,
    );
    expect(trips.detail(1)['trip']['status'], 'IN_PROGRESS');
    expect(trips.detail(2)['trip']['status'], 'SCHEDULED');
  });

  testWidgets('roads that could not be looked up: the route is drawn in '
      'straight lines, and the screen says so', (tester) async {
    // HAND-WRITTEN: the routing service was reachable whenever the
    // fixtures were captured, so `roadBased: false` is set by hand. The
    // rest of the answer keeps its shape (CLIENT_GUIDE.md 5a).
    trips.detail(1)['roadBased'] = false;
    await openApp(tester);

    await viewRoute(tester, 'Morning trip');

    // Everything else is as before.
    expect(find.text('5 stops'), findsOneWidget);
    expect(find.text('16.0 km'), findsOneWidget);
    await showStop(
      tester,
      'Road directions unavailable, showing straight lines',
    );
    await showStop(tester, '3.4 km · 8 min drive');
  });

  testWidgets('the panel can be raised over the map and lowered again '
      'with a button, for people who cannot drag', (tester) async {
    await openApp(tester);
    await viewRoute(tester, 'Morning trip');
    final panelTop = tester.getTopLeft(stopList()).dy;

    await tester.tap(find.bySemanticsLabel('Show more of the list'));
    await settle(tester);
    expect(tester.getTopLeft(stopList()).dy, lessThan(panelTop - 100));

    await tester.tap(find.bySemanticsLabel('Show more of the map'));
    await settle(tester);
    expect(tester.getTopLeft(stopList()).dy, closeTo(panelTop, 1));
  });

  testWidgets('the trips cannot be loaded again: the plan Today already '
      'holds stays on screen', (tester) async {
    await openApp(tester);
    api.fail('GET', '/api/driver/trips/today', 500, 'Internal Server Error');

    await viewRoute(tester, 'Morning trip');

    expect(find.text('5 stops'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('on a small phone with large text the plan can be read to '
      'its end', (tester) async {
    await openApp(tester, size: smallPhoneScreen, textScale: 1.6);

    await viewRoute(tester, 'Morning trip');

    // The panel is raised first: the map keeps only a strip.
    await tester.tap(find.bySemanticsLabel('Show more of the list'));
    await settle(tester);
    await showStop(tester, sanuliNote);
    await showStop(tester, 'School · Kavin · Thisal');
    expect(find.text('2.4 km · 6 min drive'), findsOneWidget);
  });
}
