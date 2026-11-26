import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/core/formatters/formatters.dart';
import 'package:novasys_mobile/models/directions.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/road_path.dart';
import 'package:novasys_mobile/services/location_service.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/common/buttons.dart';
import 'package:novasys_mobile/views/common/call_button.dart';
import 'package:novasys_mobile/views/common/choices.dart';
import 'package:novasys_mobile/views/common/status_chip.dart';
import 'package:novasys_mobile/views/driver/driver_home.dart';
import 'package:novasys_mobile/views/driver/trip/handover_screen.dart';
import 'package:novasys_mobile/views/driver/trip/school_drop_off_screen.dart';
import 'package:novasys_mobile/views/driver/trip/sos_button.dart';
import 'package:novasys_mobile/views/driver/trip/stop_panel.dart';
import 'package:novasys_mobile/views/driver/trip/trip_live_view.dart';
import 'package:novasys_mobile/views/driver/trip/trip_screen.dart';
import 'package:novasys_mobile/views/driver/trip/trip_student_tile.dart';
import 'package:novasys_mobile/views/driver/trip/trip_summary_view.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fake_trips.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

/// The trip screens of the driver side, used the way a driver uses them:
/// the whole app is started as the demo driver (Ruwan, four students) and
/// the trip is opened from the Today tab. The fake server keeps the trip
/// and changes it like the real one (see [FakeTrips]).
///
/// The demo morning trip, in the server's driving order:
///
/// | Stop | Where | Who |
/// |---|---|---|
/// | 1 | 3 Station Road, Kotte | Hiruni gets on |
/// | 2 | 42 Lake Drive, Rajagiriya | Sanuli and Kavin get on |
/// | 3 | 15 Nawala Road, Nawala | Thisal gets on |
/// | 4 | Visakha Vidyalaya | Sanuli and Hiruni get off |
/// | 5 | Royal College | Kavin and Thisal get off |
///
/// The afternoon trip (Hiruni does not ride it): Visakha Vidyalaya
/// (Sanuli gets on), Royal College (Kavin and Thisal), then the homes
/// 15 Nawala Road (Thisal) and 42 Lake Drive (Sanuli and Kavin).
void main() {
  const board4 = '/api/driver/trips/1/students/4/board';
  const location1 = '/api/driver/trips/1/location';
  const directions1 = '/api/driver/trips/1/directions';

  /// Where Ruwan sets off from: both trips start here.
  const startPoint = GeoPoint(6.9106, 79.8948);

  late FakeTrips trips;
  late FakeApi api;
  late FakeLocation location;
  late FakeConnectivity connectivity;
  late FakeLauncher launcher;
  late FakeRealtime realtime;

  setUpAll(loadAppFont);

  setUp(() {
    trips = FakeTrips();
    api = demoDriverServer(trips: trips);
    location = FakeLocation(
      result: const LocationResult.found(
        LocationFix(point: startPoint, accuracy: 8),
      ),
    );
    connectivity = FakeConnectivity();
    launcher = FakeLauncher();
    realtime = FakeRealtime();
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
          tokens: MemoryTokenStorage()..token = 'saved.token',
          location: location,
          connectivity: connectivity,
          launcher: launcher,
          realtime: realtime,
        ),
      ),
    );
    await settle(tester);
  }

  /// Starts the app and opens the trip that is in progress.
  Future<void> openRunningTrip(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
  }) async {
    await openApp(tester, size: size, textScale: textScale);
    // The afternoon trip's card is further down the Today tab.
    await tester.scrollUntilVisible(
      find.text('Continue trip'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Continue trip'));
    await settle(tester);
    expect(find.byType(TripLiveView), findsOneWidget);
  }

  /// The words of one line of the navigation banner (`nav-distance`,
  /// `nav-instruction`, `nav-stop`, `nav-remaining`) or of the title of
  /// the panel (`panel-stop`).
  String shown(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data ?? '';

  /// The card of one student at the current stop.
  Finder tileOf(String name) => find.ancestor(
    of: find.text(name),
    matching: find.byType(TripStudentTile),
  );

  Finder inTile(String name, String label) =>
      find.descendant(of: tileOf(name), matching: find.text(label));

  /// The list of the lower panel.
  Finder panelList() => find
      .descendant(of: find.byType(StopPanel), matching: find.byType(Scrollable))
      .first;

  /// Scrolls the lower panel until [target] is on screen.
  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 120, scrollable: panelList());
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// True when the filled or outlined button with [label] can be pressed.
  bool enabled(WidgetTester tester, String label) {
    final button = tester.widget<ButtonStyleButton>(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate(
              (widget) => widget is ButtonStyleButton,
            ),
          )
          .first,
    );
    return button.onPressed != null;
  }

  Future<void> closeDialog(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'OK'));
    await settle(tester);
  }

  /// The list inside the bottom sheet that is open.
  Finder sheetList() => find
      .descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Opens the list of all stops from the panel.
  Future<void> openAllStops(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('All stops'));
    await settle(tester);
    expect(find.text('All stops'), findsOneWidget);
  }

  group('the morning trip, at a home', () {
    setUp(() => trips.start(1));

    testWidgets('shows the way to the stop, who waits there, and SOS and '
        'the sharing state at all times', (tester) async {
      await openRunningTrip(tester);

      // The top, like a navigation app: how far, what to do, which stop.
      // (The fake server knows no turns: the group with the recorded
      // directions further down shows those.)
      expect(shown(tester, 'nav-distance'), '3.4 km');
      expect(shown(tester, 'nav-instruction'), 'Arrive at the stop');
      expect(shown(tester, 'nav-stop'), 'Pick up at 3 Station Road, Kotte');
      expect(shown(tester, 'nav-remaining'), 'Stop 1 of 5 · 3.4 km · 8 min');
      expect(find.text('Directions'), findsOneWidget);
      // Which half of the trip this is.
      expect(
        find.bySemanticsLabel('Part 1 of 2: Pick up at homes. Now'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Part 2 of 2: Drop at schools. Next'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('SOS: report an emergency'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      final sos = tester.getSize(find.byType(SosButton));
      expect(sos.width, greaterThanOrEqualTo(48));
      expect(sos.height, greaterThanOrEqualTo(48));

      // The map, and on it whether the position reaches the parents.
      expect(
        find.bySemanticsLabel('Map of the trip with 5 stops and your van.'),
        findsOneWidget,
      );
      expect(find.text('Sharing location · GPS ±8 m'), findsOneWidget);
      expect(find.text('Demo: simulate driving'), findsOneWidget);

      // The panel: the stop, the progress and who waits there.
      expect(shown(tester, 'panel-stop'), '3 Station Road, Kotte');
      expect(find.text('Home · 1 student'), findsOneWidget);
      expect(find.text('Stop 1 of 5'), findsOneWidget);
      expect(find.text('0 of 4 on board'), findsOneWidget);
      expect(find.text('Hiruni Bandara'), findsOneWidget);
      expect(find.text('Grade 4 · Visakha Vidyalaya'), findsOneWidget);
      expect(inTile('Hiruni Bandara', 'Board'), findsOneWidget);
      expect(inTile('Hiruni Bandara', 'Not at stop'), findsOneWidget);
      expect(find.bySemanticsLabel('All stops'), findsOneWidget);
      expect(
        find.text('Next stop · 42 Lake Drive, Rajagiriya'),
        findsOneWidget,
      );

      // The directions were asked for from where the van is, and the
      // position went out when the trip was taken up.
      expect(api.callsTo('GET', directions1).last.query, {
        'lat': '6.9106',
        'lng': '79.8948',
      });
      expect(api.callsTo('POST', location1), isNotEmpty);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('Call parent dials the parent of that child', (tester) async {
      await openRunningTrip(tester);

      await tester.tap(
        find.descendant(
          of: tileOf('Hiruni Bandara'),
          matching: find.byType(CallButton),
        ),
      );
      await settle(tester);

      expect(launcher.called, ['+94771234569']);
    });

    testWidgets('Board records the child; Undo takes it back', (tester) async {
      await openRunningTrip(tester);

      await tester.tap(inTile('Hiruni Bandara', 'Board'));
      await settle(tester);

      expect(api.callsTo('POST', board4), hasLength(1));
      expect(find.text('1 of 4 on board'), findsOneWidget);
      expect(inTile('Hiruni Bandara', 'Board'), findsNothing);
      expect(
        find.descendant(
          of: tileOf('Hiruni Bandara'),
          matching: find.textContaining('Boarded'),
        ),
        findsOneWidget,
      );

      await tester.tap(inTile('Hiruni Bandara', 'Undo'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/1/students/4/undo'),
        hasLength(1),
      );
      expect(inTile('Hiruni Bandara', 'Board'), findsOneWidget);
      expect(find.text('0 of 4 on board'), findsOneWidget);
    });

    testWidgets('Not at stop is recorded, and Undo is offered at once', (
      tester,
    ) async {
      await openRunningTrip(tester);

      await tester.tap(inTile('Hiruni Bandara', 'Not at stop'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/1/students/4/no-show'),
        hasLength(1),
      );
      // Her home was the only reason to go there: the stop is gone and
      // the next one is in front ...
      expect(tileOf('Hiruni Bandara'), findsNothing);
      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(find.text('Stop 1 of 4'), findsOneWidget);
      // ... and the way back is on screen.
      expect(find.text('Hiruni marked as not at the stop'), findsOneWidget);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/1/students/4/undo'),
        hasLength(1),
      );
      expect(inTile('Hiruni Bandara', 'Board'), findsOneWidget);
      expect(find.text('Stop 1 of 5'), findsOneWidget);
    });

    testWidgets('a home with two children, one of them with a health '
        'note', (tester) async {
      trips.mark(1, 4, 'BOARDED');
      await openRunningTrip(tester);

      // Opened in the middle of the trip: the first stop that is not done.
      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(find.text('Home · 2 students'), findsOneWidget);
      expect(find.text('Stop 2 of 5'), findsOneWidget);
      expect(find.text('1 of 4 on board'), findsOneWidget);
      expect(shown(tester, 'nav-stop'), 'Pick up at 42 Lake Drive, Rajagiriya');
      expect(find.text('Grade 5 - B · Visakha Vidyalaya'), findsOneWidget);
      // Allergies and medical notes are in words on the card.
      expect(
        find.text('Peanuts (severe) · Mild asthma - inhaler in bag'),
        findsOneWidget,
      );
      expect(inTile('Sanuli Perera', 'Board'), findsOneWidget);

      // The second child is one short scroll away.
      await reveal(tester, inTile('Kavin Perera', 'Board'));
      expect(inTile('Kavin Perera', 'Not at stop'), findsOneWidget);
    });

    testWidgets('when everyone at the stop is dealt with, the banner '
        'already leads on and the next stop is one tap away', (tester) async {
      trips
        ..mark(1, 4, 'BOARDED')
        ..mark(1, 1, 'BOARDED');
      await openRunningTrip(tester);
      expect(find.text('2 of 4 on board'), findsOneWidget);
      // Leaving now would skip Kavin: the way onwards is only outlined.
      expect(
        find.widgetWithText(
          SecondaryButton,
          'Next stop · 15 Nawala Road, Nawala',
        ),
        findsOneWidget,
      );

      await reveal(tester, inTile('Kavin Perera', 'Board'));
      await tester.tap(inTile('Kavin Perera', 'Board'));
      await settle(tester);

      // The stop stays in front until the driver moves on ...
      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(tileOf('Kavin Perera'), findsOneWidget);
      // ... while the way to the next one is already shown, and the way
      // onwards has become the main button.
      expect(shown(tester, 'nav-stop'), 'Pick up at 15 Nawala Road, Nawala');
      expect(shown(tester, 'nav-remaining'), 'Stop 3 of 5 · 2.0 km · 5 min');
      const onwards = 'Next stop · 15 Nawala Road, Nawala';
      expect(find.widgetWithText(PrimaryButton, onwards), findsOneWidget);
      // Back at the top of the list, the stop is marked as done.
      await tester.drag(panelList(), const Offset(0, 300));
      await tester.pump();
      expect(find.widgetWithText(StatusChip, 'Done'), findsOneWidget);

      await tester.tap(find.text(onwards));
      await settle(tester);

      expect(shown(tester, 'panel-stop'), '15 Nawala Road, Nawala');
      expect(find.text('Stop 3 of 5'), findsOneWidget);
      expect(find.text('3 of 4 on board'), findsOneWidget);
      expect(tileOf('Thisal Gunawardena'), findsOneWidget);
    });

    testWidgets('the phone reaches the stop: the screen says so, and '
        'records nothing by itself', (tester) async {
      await openRunningTrip(tester);
      expect(find.textContaining('Arrived'), findsNothing);

      location.emit(
        const LocationFix(point: GeoPoint(6.8905, 79.9022), accuracy: 6),
      );
      // The next position goes out within five seconds.
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);

      // Nothing is left to drive: the banner shrinks to what to do here.
      expect(shown(tester, 'nav-distance'), 'Arrived');
      expect(
        shown(tester, 'nav-instruction'),
        'Pick up at 3 Station Road, Kotte',
      );
      expect(find.byKey(const Key('nav-stop')), findsNothing);
      expect(find.text('Directions'), findsNothing);
      expect(find.text('Arrived · stop 1 of 5'), findsOneWidget);
      await reveal(
        tester,
        find.text(
          'Arrival detected by GPS. Nothing is recorded until you tap.',
        ),
      );
      expect(
        api.calls.where((call) => call.path.contains('/students/')),
        isEmpty,
      );
      expect(find.text('0 of 4 on board'), findsOneWidget);
    });

    testWidgets('at the stop the panel rises: two children have their '
        'buttons on screen, and nothing has to be scrolled while the van '
        'waits', (tester) async {
      trips.mark(1, 4, 'BOARDED');
      await openRunningTrip(tester);

      location.emit(
        const LocationFix(point: GeoPoint(6.908, 79.8975), accuracy: 6),
      );
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);

      expect(find.text('Arrived · stop 2 of 5'), findsOneWidget);
      final list = tester.state<ScrollableState>(panelList());
      expect(list.position.maxScrollExtent, 0);
      expect(inTile('Sanuli Perera', 'Board').hitTestable(), findsOneWidget);
      expect(inTile('Kavin Perera', 'Board').hitTestable(), findsOneWidget);
      // The map is still there above it.
      expect(find.text('Sharing location · GPS ±6 m'), findsOneWidget);
    });

    testWidgets('the panel folds down to its title to show more of the '
        'map, and opens again', (tester) async {
      await openRunningTrip(tester);
      final open = tester.getSize(find.byType(StopPanel)).height;

      await tester.tap(find.bySemanticsLabel('Show more of the map'));
      await settle(tester);

      expect(tileOf('Hiruni Bandara'), findsNothing);
      expect(shown(tester, 'panel-stop'), '3 Station Road, Kotte');
      // The way onwards stays within reach.
      expect(
        find.text('Next stop · 42 Lake Drive, Rajagiriya'),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(StopPanel)).height, lessThan(open));

      await tester.tap(
        find.bySemanticsLabel('Show the students of this stop'),
      );
      await settle(tester);

      expect(inTile('Hiruni Bandara', 'Board'), findsOneWidget);
    });

    testWidgets('the roster changes while driving (an absence comes in): '
        'the screen and the directions follow', (tester) async {
      await openRunningTrip(tester);
      expect(tileOf('Hiruni Bandara'), findsOneWidget);
      expect(find.text('Stop 1 of 5'), findsOneWidget);

      // Hiruni is reported absent: nobody is left at the first stop.
      trips.mark(1, 4, 'ABSENT');
      realtime.emitTrip(tripEvent('ROSTER_CHANGED', tripId: 1));
      await settle(tester);

      expect(tileOf('Hiruni Bandara'), findsNothing);
      // Her stop is gone: two homes and two schools are left.
      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(find.text('Stop 1 of 4'), findsOneWidget);
      expect(find.text('0 of 3 on board'), findsOneWidget);
      expect(shown(tester, 'nav-stop'), 'Pick up at 42 Lake Drive, Rajagiriya');
    });
  });

  group('All stops: the whole route of the running trip', () {
    setUp(() => trips.start(1));

    testWidgets('the two parts of the trip, every stop in driving order '
        'with the drive to it, and the totals', (tester) async {
      trips.mark(1, 4, 'BOARDED');
      await openRunningTrip(tester);
      await openAllStops(tester);

      expect(find.text('1 of 5 done'), findsOneWidget);
      // Morning: first the homes, then the schools.
      expect(find.text('Pick up at homes'), findsWidgets);
      expect(find.text('Drop at schools'), findsWidgets);
      expect(find.text('1 · PICK UP AT HOMES'), findsOneWidget);
      // The totals of the route.
      expect(find.text('5 stops'), findsOneWidget);
      expect(find.text('16.0 km'), findsOneWidget);
      expect(find.text('About 48 min'), findsOneWidget);
      // Each stop: who, and the drive from the stop before.
      expect(find.text('Home · Hiruni'), findsOneWidget);
      expect(find.text('3.4 km · 8 min drive'), findsOneWidget);
      expect(find.text('Home · Sanuli · Kavin'), findsOneWidget);
      expect(find.text('2.9 km · 7 min drive'), findsOneWidget);
      // Words, never the colour alone: done, and where the van is going.
      expect(find.widgetWithText(StatusChip, 'Done'), findsOneWidget);
      expect(find.widgetWithText(StatusChip, 'Now'), findsOneWidget);
      // A health note is on the stop where that child gets on.
      expect(
        find.text('Sanuli: Peanuts (severe) · Mild asthma - inhaler in bag'),
        findsOneWidget,
      );

      // Further down: the third home and the schools.
      final sheet = find
          .ancestor(
            of: find.text('1 · PICK UP AT HOMES'),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Royal College'),
        150,
        scrollable: sheet,
      );
      expect(find.text('Home · Thisal'), findsOneWidget);
      expect(find.text('2.0 km · 5 min drive'), findsOneWidget);
      expect(find.text('2 · DROP AT SCHOOLS'), findsOneWidget);
      expect(find.text('School · Sanuli · Hiruni'), findsOneWidget);
      expect(find.text('5.3 km · 13 min drive'), findsOneWidget);
      expect(find.text('School · Kavin · Thisal'), findsOneWidget);
      expect(find.text('2.4 km · 6 min drive'), findsOneWidget);
    });

    testWidgets('a stop chosen there comes to the front, and the banner '
        'heads for it along the planned road', (tester) async {
      await openRunningTrip(tester);
      await openAllStops(tester);
      final asked = api.callsTo('GET', directions1).length;

      await tester.tap(find.text('15 Nawala Road, Nawala'));
      await settle(tester);

      expect(find.text('All stops'), findsNothing);
      expect(shown(tester, 'panel-stop'), '15 Nawala Road, Nawala');
      expect(tileOf('Thisal Gunawardena'), findsOneWidget);
      // The server only guides to the first stop that is not done, so
      // for a stop out of order the app shows the road the trip planned.
      expect(
        shown(tester, 'nav-instruction'),
        'Head to 15 Nawala Road, Nawala',
      );
      expect(shown(tester, 'nav-stop'), '15 Nawala Road, Nawala');
      expect(shown(tester, 'nav-remaining'), 'Stop 3 of 5 · 2.0 km · 5 min');
      expect(api.callsTo('GET', directions1), hasLength(asked));
    });

    testWidgets('a "Not at stop" can be taken back there', (tester) async {
      trips.mark(1, 3, 'NO_SHOW');
      await openRunningTrip(tester);
      await openAllStops(tester);

      // Thisal's stop left the list; he is under "Not travelling".
      expect(find.text('0 of 4 done'), findsOneWidget);
      expect(find.text('15 Nawala Road, Nawala'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Not travelling'),
        150,
        scrollable: find
            .ancestor(
              of: find.text('1 · PICK UP AT HOMES'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Thisal Gunawardena'), findsOneWidget);

      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Undo'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/1/students/3/undo'),
        hasLength(1),
      );
      expect(find.text('0 of 5 done'), findsOneWidget);
      expect(find.text('Not travelling'), findsNothing);
    });

    testWidgets('the afternoon is the other way round: first the schools, '
        'then the homes', (tester) async {
      trips
        ..complete(1)
        ..start(2);
      await openRunningTrip(tester);

      expect(
        find.bySemanticsLabel('Part 1 of 2: Collect at schools. Now'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Part 2 of 2: Drop at homes. Next'),
        findsOneWidget,
      );

      await openAllStops(tester);

      expect(find.text('0 of 4 done'), findsOneWidget);
      expect(find.text('1 · COLLECT AT SCHOOLS'), findsOneWidget);
      expect(find.text('4 stops'), findsOneWidget);
      expect(find.text('14.8 km'), findsOneWidget);
      expect(find.text('About 43 min'), findsOneWidget);
      expect(find.text('School · Sanuli'), findsOneWidget);
      expect(find.text('School · Kavin · Thisal'), findsOneWidget);
    });
  });

  group('the way to the stop, turn by turn (directions recorded from the '
      'real server)', () {
    // The trip the live contract test ran, just after Start, and the
    // server's directions from the driver's start point to its first
    // stop: five steps along real roads.
    late Directions recorded;
    late int tripId;
    late String directionsPath;

    setUp(() {
      recorded = Directions.fromJson(fixtureMap('live_directions_first_stop'));
      trips = FakeTrips(fixtures: ['live_trip_morning_started']);
      api = demoDriverServer(trips: trips);
      tripId = fixtureMap('live_trip_morning_started')['trip']['id'] as int;
      directionsPath = '/api/driver/trips/$tripId/directions';
      api.fixture('GET', directionsPath, 'live_directions_first_stop');
      // The van stands where those directions begin.
      location.result = LocationResult.found(
        LocationFix(point: recorded.road.first, accuracy: 8),
      );
    });

    /// The van reports the position [metres] along the recorded road.
    Future<void> driveTo(WidgetTester tester, double metres) async {
      location.emit(
        LocationFix(
          point: RoadPath.after(recorded.road, metres).first,
          accuracy: 8,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('the next turn with the distance to it, and the stop with '
        'what is left of the way', (tester) async {
      await openRunningTrip(tester);

      final [setOff, turn, ...] = recorded.steps;
      // "Head east on 36th Lane" is the road being driven; what the
      // driver needs is the turn at its end.
      expect(turn.instruction, 'Turn left onto Galle Road');
      expect(shown(tester, 'nav-instruction'), turn.instruction);
      expect(shown(tester, 'nav-distance'), Fmt.distance(setOff.distanceMeters));
      expect(
        find.bySemanticsLabel(
          'In ${Fmt.distance(setOff.distanceMeters)}: ${turn.instruction}',
        ),
        findsOneWidget,
      );
      expect(shown(tester, 'nav-stop'), recorded.summary);
      expect(
        shown(tester, 'nav-remaining'),
        'Stop 1 of 3 · ${Fmt.distance(recorded.distanceMeters)} · '
        '${recorded.minutes} min',
      );
      expect(find.text('Road directions unavailable, showing straight lines'),
          findsNothing);
    });

    testWidgets('between two answers the banner follows the van: the '
        'distance counts down, and after the turn the next one shows', (
      tester,
    ) async {
      await openRunningTrip(tester);
      final asked = api.callsTo('GET', directionsPath).length;
      final [setOff, turn, afterIt, ...] = recorded.steps;
      final firstRoad = setOff.distanceMeters!;
      expect(firstRoad, greaterThan(100), reason: 'the recorded first road');

      // 80 m before the turn.
      await driveTo(tester, firstRoad - 80);
      expect(shown(tester, 'nav-instruction'), turn.instruction);
      expect(shown(tester, 'nav-distance'), '80 m');

      // 40 m past it: the next turn, with the length of this road less
      // those 40 m.
      await driveTo(tester, firstRoad + 40);
      expect(shown(tester, 'nav-instruction'), afterIt.instruction);
      expect(
        shown(tester, 'nav-distance'),
        Fmt.distance(turn.distanceMeters! - 40),
      );
      // Less of the way is left, too.
      expect(
        shown(tester, 'nav-remaining'),
        'Stop 1 of 3 · '
        '${Fmt.distance(recorded.distanceMeters! - firstRoad - 40)} · '
        '${recorded.minutes} min',
      );

      // All of it was worked out on the phone.
      expect(api.callsTo('GET', directionsPath), hasLength(asked));
    });

    testWidgets('about every 15 seconds fresh directions are asked for, '
        'from where the van is then', (tester) async {
      await openRunningTrip(tester);
      final asked = api.callsTo('GET', directionsPath).length;
      await driveTo(tester, 60);

      await tester.pump(const Duration(seconds: 15));
      await settle(tester);

      final calls = api.callsTo('GET', directionsPath);
      expect(calls, hasLength(asked + 1));
      final from = RoadPath.after(recorded.road, 60).first;
      expect(double.parse(calls.last.query['lat']!), from.latitude);
      expect(double.parse(calls.last.query['lng']!), from.longitude);
    });

    testWidgets('"Directions" lists every step to the stop', (tester) async {
      await openRunningTrip(tester);

      await tester.tap(find.text('Directions'));
      await settle(tester);

      // The title of the sheet, over the button that opened it.
      expect(find.text('Directions'), findsNWidgets(2));
      expect(
        find.text(
          '${Fmt.distance(recorded.distanceMeters)} · '
          '${recorded.minutes} min',
        ),
        findsOneWidget,
      );
      for (final step in recorded.steps) {
        expect(find.text(step.instruction!), findsWidgets);
      }
      expect(find.text('Head east on 36th Lane'), findsOneWidget);
      expect(find.text('Arrive: the stop is on your left'), findsOneWidget);
      // How long the driver stays on each road.
      final [setOff, turn, ...] = recorded.steps;
      expect(
        find.text('for ${Fmt.distance(setOff.distanceMeters)}'),
        findsOneWidget,
      );
      expect(
        find.text('for ${Fmt.distance(turn.distanceMeters)}'),
        findsOneWidget,
      );
    });

    testWidgets('no answer from the server: the planned road and "Head '
        'to" the stop; the turns come back by themselves', (tester) async {
      api.offline('GET', directionsPath);
      await openRunningTrip(tester);

      // What the trip itself planned for this leg.
      expect(
        shown(tester, 'nav-instruction'),
        'Head to 14 Test Road, Colombo 05',
      );
      expect(shown(tester, 'nav-stop'), '14 Test Road, Colombo 05');
      expect(shown(tester, 'nav-remaining'), 'Stop 1 of 3 · 2.4 km · 6 min');
      expect(shown(tester, 'nav-distance'), '2.4 km');

      await tester.tap(find.text('Directions'));
      await settle(tester);
      expect(
        find.text('Step-by-step directions are not available'),
        findsOneWidget,
      );
      expect(
        find.textContaining('There is no connection. Follow the road'),
        findsOneWidget,
      );

      // The connection is back; the sheet is still open.
      api.fixture('GET', directionsPath, 'live_directions_first_stop');
      await tester.pump(const Duration(seconds: 15));
      await settle(tester);

      expect(
        find.text('Step-by-step directions are not available'),
        findsNothing,
      );
      expect(find.text('Turn left onto Galle Road'), findsWidgets);
      expect(shown(tester, 'nav-instruction'), 'Turn left onto Galle Road');
    });

    testWidgets('a request that fails later keeps the last answer on '
        'screen', (tester) async {
      await openRunningTrip(tester);
      api.fail('GET', directionsPath, 500, 'Internal Server Error');

      await tester.pump(const Duration(seconds: 15));
      await settle(tester);

      expect(shown(tester, 'nav-instruction'), 'Turn left onto Galle Road');
      expect(shown(tester, 'nav-stop'), recorded.summary);
    });

    testWidgets('leaving the trip screen stops the requests', (tester) async {
      await openRunningTrip(tester);

      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester);
      expect(find.byType(TripLiveView), findsNothing);
      final asked = api.callsTo('GET', directionsPath).length;

      await tester.pump(const Duration(seconds: 40));
      await settle(tester);

      expect(api.callsTo('GET', directionsPath), hasLength(asked));
      // The position is still shared: the trip goes on.
      expect(location.isListening, isTrue);
    });

    testWidgets('the routing service is down: straight lines, and a small '
        'notice says so', (tester) async {
      // HAND-WRITTEN: the service was reachable whenever the fixtures
      // were captured, so `roadBased: false` is set by hand here. The
      // rest of the answer keeps its shape (CLIENT_GUIDE.md 5a).
      trips.detail(tripId)['roadBased'] = false;
      api.reply('GET', directionsPath, {
        ...fixtureMap('live_directions_first_stop'),
        'roadBased': false,
      });
      await openRunningTrip(tester);

      const notice = 'Road directions unavailable, showing straight lines';
      expect(find.text(notice), findsOneWidget);
      // Everything else works as before.
      expect(shown(tester, 'nav-stop'), recorded.summary);

      await openAllStops(tester);
      expect(find.text(notice), findsNWidgets(2));
    });

    // A driver reads the screen at arm's length, so large text is likely.
    // The two lists are bottom sheets, which the every-screen test cannot
    // open; a line that does not fit fails the test.
    for (final textScale in [1.3, 1.6]) {
      testWidgets('on a small phone with large text (x$textScale) the '
          'banner, "Directions", "All stops" and the arrival fit', (
        tester,
      ) async {
        // The longest road name of the recording, and no roads at all,
        // which adds the notice to every list.
        trips.detail(tripId)['roadBased'] = false;
        api.reply('GET', directionsPath, {
          ...fixtureMap('live_directions_next_stop'),
          'target': fixtureMap('live_directions_first_stop')['target'],
          'roadBased': false,
        });
        await openRunningTrip(
          tester,
          size: smallPhoneScreen,
          textScale: textScale,
        );
        const longest =
            "Turn right onto Dr. Lester James Peiris Mawatha (Dickman's Road)";
        expect(shown(tester, 'nav-instruction'), longest);

        // Every step of the directions, down to the arrival.
        await tester.tap(find.text('Directions'));
        await settle(tester);
        await tester.scrollUntilVisible(
          find.text('Arrive: the stop is on your left'),
          120,
          scrollable: sheetList(),
        );
        await tester.pump(const Duration(milliseconds: 300));
        // A tap beside the sheet closes it.
        await tester.tapAt(const Offset(160, 20));
        await settle(tester);

        // So little room is left under the banner that the whole panel
        // scrolls, also when the finger starts on its title: its last
        // line is the way onwards and "All stops".
        await reveal(tester, find.bySemanticsLabel('All stops'));
        expect(
          find.text('Next stop · 9 Test Gardens, Colombo 05').hitTestable(),
          findsOneWidget,
        );
        // Every stop of the route, down to the school, over "End trip".
        await openAllStops(tester);
        await tester.scrollUntilVisible(
          find.text('Royal College'),
          120,
          scrollable: sheetList(),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('End trip').hitTestable(), findsOneWidget);
        await tester.tapAt(const Offset(160, 20));
        await settle(tester);

        // The van reaches the stop: the banner shrinks and the panel
        // rises over the map.
        location.emit(LocationFix(point: recorded.road.last, accuracy: 6));
        await tester.pump(const Duration(seconds: 6));
        await settle(tester);

        expect(shown(tester, 'nav-distance'), 'Arrived');
        tester.state<ScrollableState>(panelList()).position.jumpTo(0);
        await tester.pump();
        await reveal(tester, find.text('Arrived · stop 1 of 3'));
        await reveal(tester, find.text('Board'));
        await reveal(tester, find.text('Not at stop'));
        await reveal(
          tester,
          find.text(
            'Arrival detected by GPS. Nothing is recorded until you tap.',
          ),
        );
      });
    }
  });

  group('connection lost during the trip', () {
    setUp(() => trips.start(1));

    testWidgets('a tap that cannot be sent says so, the buttons say why '
        'they are off, and Retry brings them back', (tester) async {
      await openRunningTrip(tester);
      api
        ..offline('POST', board4)
        ..offline('GET', '/api/driver/trips/1');

      await tester.tap(inTile('Hiruni Bandara', 'Board'));
      await settle(tester);

      // Said at once, in words.
      expect(find.text('Boarding was not recorded'), findsOneWidget);
      expect(
        find.text(
          'There is no connection, so nothing was recorded. Try again '
          'when the connection is back.',
        ),
        findsOneWidget,
      );
      await closeDialog(tester);

      // The banner explains the switched-off buttons.
      expect(find.text('No connection'), findsOneWidget);
      expect(
        find.textContaining('Nothing is sent later by itself'),
        findsOneWidget,
      );
      await reveal(tester, inTile('Hiruni Bandara', 'Board'));
      expect(enabled(tester, 'Board'), isFalse);
      expect(enabled(tester, 'Not at stop'), isFalse);
      // SOS stays available.
      expect(find.bySemanticsLabel('SOS: report an emergency'), findsOneWidget);

      // Still no connection: Retry changes nothing.
      await reveal(tester, find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.text('No connection'), findsOneWidget);

      // The connection is back.
      trips.install(api);
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.text('No connection'), findsNothing);
      expect(enabled(tester, 'Board'), isTrue);
      // Nothing was recorded behind the driver's back.
      expect(trips.detail(1)['trip']['boarded'], 0);
      expect(inTile('Hiruni Bandara', 'Board'), findsOneWidget);

      await tester.tap(inTile('Hiruni Bandara', 'Board'));
      await settle(tester);
      expect(trips.detail(1)['trip']['boarded'], 1);
    });

    testWidgets('the phone itself reports no network: the buttons are off '
        'before anything is tapped', (tester) async {
      await openRunningTrip(tester);

      connectivity.setOnline(false);
      await settle(tester);

      expect(find.text('No connection'), findsWidgets);
      await reveal(tester, inTile('Hiruni Bandara', 'Board'));
      expect(enabled(tester, 'Board'), isFalse);
      expect(enabled(tester, 'Not at stop'), isFalse);
      expect(api.callsTo('POST', board4), isEmpty);

      connectivity.setOnline(true);
      await settle(tester);

      expect(enabled(tester, 'Board'), isTrue);
    });

    testWidgets('the trip cannot end without a connection', (tester) async {
      for (final id in [1, 2, 3, 4]) {
        trips.mark(1, id, 'DROPPED_OFF');
      }
      await openRunningTrip(tester);
      expect(enabled(tester, 'End trip'), isTrue);

      connectivity.setOnline(false);
      await settle(tester);

      expect(enabled(tester, 'End trip'), isFalse);
      expect(find.text('No connection'), findsWidgets);
    });
  });

  group('GPS problems during the trip', () {
    setUp(() => trips.start(1));

    testWidgets('permission denied: said in words, the trip still runs by '
        'hand, and Try again shares once it is allowed', (tester) async {
      location.result = const LocationResult.failed(LocationProblem.denied);
      await openRunningTrip(tester);

      expect(find.text('Location is not shared'), findsOneWidget);
      expect(find.text('Location permission was not given'), findsOneWidget);
      expect(
        find.textContaining('You can still run the trip by hand'),
        findsOneWidget,
      );
      expect(api.callsTo('POST', location1), isEmpty);
      // The way to the stop is shown all the same, from the planned start.
      expect(shown(tester, 'nav-stop'), 'Pick up at 3 Station Road, Kotte');
      expect(api.callsTo('GET', directions1).last.query, isEmpty);

      // Attendance does not depend on the GPS.
      await reveal(tester, inTile('Hiruni Bandara', 'Board'));
      await tester.tap(inTile('Hiruni Bandara', 'Board'));
      await settle(tester);
      expect(api.callsTo('POST', board4), hasLength(1));

      // The driver allows it and tries again.
      location.result = const LocationResult.found(
        LocationFix(point: startPoint, accuracy: 8),
      );
      await reveal(tester, find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.text('Sharing location · GPS ±8 m'), findsOneWidget);
      expect(find.text('Location permission was not given'), findsNothing);
      expect(api.callsTo('POST', location1), isNotEmpty);
    });

    testWidgets('location switched off: the way to the settings', (
      tester,
    ) async {
      location.result = const LocationResult.failed(
        LocationProblem.serviceOff,
      );
      await openRunningTrip(tester);

      expect(find.text('Location is not shared'), findsOneWidget);
      expect(find.text('Location is switched off'), findsOneWidget);

      // The system's location page, not the app's permission page.
      await tester.tap(find.text('Open settings'));
      await settle(tester);
      expect(location.locationSettingsOpened, 1);
      expect(location.appSettingsOpened, 0);
    });

    testWidgets('permission blocked for good: the way to the app\'s '
        'permission page', (tester) async {
      location.result = const LocationResult.failed(
        LocationProblem.deniedForever,
      );
      await openRunningTrip(tester);

      expect(find.text('Location permission is blocked'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Open settings'));
      await settle(tester);
      expect(location.appSettingsOpened, 1);
      expect(location.locationSettingsOpened, 0);
    });

    testWidgets('no GPS fix: what to do about it', (tester) async {
      location.result = const LocationResult.failed(
        LocationProblem.unavailable,
      );
      await openRunningTrip(tester);

      expect(find.text('Location is not shared'), findsOneWidget);
      expect(find.text('We could not find your position'), findsOneWidget);
      expect(
        find.textContaining('Move near a window or go outside'),
        findsOneWidget,
      );
    });

    testWidgets('a weak signal is shared, with a warning', (tester) async {
      location.result = const LocationResult.found(
        LocationFix(point: startPoint, accuracy: 120),
      );
      await openRunningTrip(tester);

      expect(find.text('Weak GPS signal · ±120 m'), findsOneWidget);
      expect(find.text('Weak GPS signal'), findsOneWidget);
      expect(
        find.textContaining('Tap the buttons yourself at each stop'),
        findsOneWidget,
      );
      expect(api.callsTo('POST', location1), isNotEmpty);
    });

    testWidgets('the server does not take the position: said, and why '
        'nothing else is affected', (tester) async {
      await openRunningTrip(tester);
      api.fail('POST', location1, 500, 'Internal Server Error');

      await tester.pump(const Duration(seconds: 6));
      await settle(tester);

      // On the map and, with the explanation, above the students.
      expect(find.text('Location is not being sent'), findsNWidgets(2));
      expect(
        find.textContaining('The app tries again every few seconds'),
        findsOneWidget,
      );
      // It is not a lost connection, so attendance still works.
      expect(find.text('No connection'), findsNothing);
      await reveal(tester, inTile('Hiruni Bandara', 'Board'));
      expect(enabled(tester, 'Board'), isTrue);

      // The next position that arrives clears it.
      trips.install(api);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(find.text('Location is not being sent'), findsNothing);
      expect(find.text('Sharing location · GPS ±8 m'), findsOneWidget);
    });
  });

  group('"Demo: simulate driving"', () {
    setUp(() => trips.start(1));

    testWidgets('says clearly that the position is not real, and stops '
        'again', (tester) async {
      await openRunningTrip(tester);
      final before = api.callsTo('POST', location1).length;

      await tester.tap(find.text('Demo: simulate driving'));
      await settle(tester);

      expect(find.text('Demo: simulated position'), findsOneWidget);
      expect(find.text('The position is simulated'), findsOneWidget);
      expect(find.text('Stop the demo drive'), findsOneWidget);
      expect(find.text('Demo: simulate driving'), findsNothing);
      // The pretend position is sent like a real one.
      final sent = api.callsTo('POST', location1);
      expect(sent.length, greaterThan(before));
      expect(sent.last.json['accuracy'], 5);
      expect(location.isListening, isFalse);

      await tester.tap(find.text('Stop the demo drive'));
      await settle(tester);

      expect(find.text('Sharing location · GPS ±8 m'), findsOneWidget);
      expect(find.text('The position is simulated'), findsNothing);
      expect(find.text('Demo: simulate driving'), findsOneWidget);
      expect(location.isListening, isTrue);
      expect(api.callsTo('POST', location1).last.json['accuracy'], 8);
    });

    testWidgets('works with the GPS denied, which is what it is for: the '
        'van sets off where the road to the next stop begins', (tester) async {
      location.result = const LocationResult.failed(LocationProblem.denied);
      await openRunningTrip(tester);
      expect(find.text('Location is not shared'), findsOneWidget);

      await tester.tap(find.text('Demo: simulate driving'));
      await settle(tester);

      expect(find.text('Demo: simulated position'), findsOneWidget);
      expect(find.text('Location permission was not given'), findsNothing);
      // The first point of the road the server planned to the first stop.
      final stops = fixtureMap('driver_trip_morning')['stops'] as List;
      final road = RoadPath.decode(stops.first['path'] as String);
      final sent = api.callsTo('POST', location1).first.json;
      expect(sent['latitude'], closeTo(road.first.latitude, 0.00001));
      expect(sent['longitude'], closeTo(road.first.longitude, 0.00001));
      // The directions are asked for from the pretend position too.
      expect(api.callsTo('GET', directions1).last.query, isNotEmpty);
    });
  });

  group('the morning trip, at a school', () {
    setUp(() {
      trips.start(1);
      for (final id in [1, 2, 3, 4]) {
        trips.mark(1, id, 'BOARDED');
      }
    });

    testWidgets('the checklist: Select all, then one tap drops them off', (
      tester,
    ) async {
      await openRunningTrip(tester);

      // The second half of the trip.
      expect(
        find.bySemanticsLabel('Part 1 of 2: Pick up at homes. Done'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Part 2 of 2: Drop at schools. Now'),
        findsOneWidget,
      );
      expect(shown(tester, 'nav-stop'), 'Drop off at Visakha Vidyalaya');
      expect(shown(tester, 'panel-stop'), 'Visakha Vidyalaya');
      expect(find.text('School · 2 students'), findsOneWidget);
      expect(find.text('Stop 4 of 5'), findsOneWidget);
      expect(find.text('4 of 4 on board'), findsOneWidget);
      expect(find.text('2 on board for this school'), findsOneWidget);
      expect(find.text('Sanuli, Hiruni'), findsOneWidget);

      await tester.tap(find.text('Drop off at school'));
      await settle(tester);

      expect(find.byType(SchoolDropOffScreen), findsOneWidget);
      expect(find.text('SCHOOL DROP-OFF'), findsOneWidget);
      expect(find.text('0 of 2 dropped off'), findsOneWidget);
      expect(find.text('Sanuli Perera'), findsOneWidget);
      expect(find.text('Hiruni Bandara'), findsOneWidget);
      expect(find.text('2 still on board for this school'), findsOneWidget);
      // Nothing is ticked yet, so nothing can be recorded.
      expect(enabled(tester, 'Tick who got off'), isFalse);
      // SOS is on this screen too.
      expect(find.bySemanticsLabel('SOS: report an emergency'), findsOneWidget);

      await tester.tap(find.text('Select all'));
      await tester.pump();
      expect(find.text('Clear'), findsOneWidget);

      await tester.tap(find.text('Drop off 2 students'));
      await settle(tester);

      // One request per child, and a school drop-off names no adult.
      for (final id in [1, 4]) {
        final call = api
            .callsTo('POST', '/api/driver/trips/1/students/$id/drop-off')
            .single;
        expect(call.body, anyOf(isNull, isEmpty), reason: 'student $id');
      }
      expect(find.text('2 of 2 dropped off'), findsOneWidget);
      expect(
        find.text(
          'All students dropped off at Visakha Vidyalaya. Each parent has '
          'been notified.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Next stop · Royal College'));
      await settle(tester);

      expect(find.byType(SchoolDropOffScreen), findsNothing);
      expect(find.byType(TripLiveView), findsOneWidget);
      expect(shown(tester, 'panel-stop'), 'Royal College');
      expect(shown(tester, 'nav-stop'), 'Drop off at Royal College');
      expect(find.text('Stop 5 of 5'), findsOneWidget);
      expect(find.text('Kavin, Thisal'), findsOneWidget);
    });

    testWidgets('one child at a time: the button names the child', (
      tester,
    ) async {
      await openRunningTrip(tester);
      await tester.tap(find.text('Drop off at school'));
      await settle(tester);

      await tester.tap(find.text('Hiruni Bandara'));
      await tester.pump();
      expect(find.text('Drop off Hiruni'), findsOneWidget);

      await tester.tap(find.text('Drop off Hiruni'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/1/students/4/drop-off'),
        hasLength(1),
      );
      expect(
        api.callsTo('POST', '/api/driver/trips/1/students/1/drop-off'),
        isEmpty,
      );
      expect(find.text('1 of 2 dropped off'), findsOneWidget);
      expect(find.text('1 still on board for this school'), findsOneWidget);
      expect(find.textContaining('Dropped off'), findsOneWidget);
    });

    testWidgets('a drop-off that fails half-way: who was dropped off '
        'stays, and the rest can be tried again', (tester) async {
      await openRunningTrip(tester);
      await tester.tap(find.text('Drop off at school'));
      await settle(tester);
      api.offline('POST', '/api/driver/trips/1/students/4/drop-off');

      await tester.tap(find.text('Select all'));
      await tester.pump();
      await tester.tap(find.text('Drop off 2 students'));
      await settle(tester);

      expect(find.text('Not everyone was dropped off'), findsOneWidget);
      await closeDialog(tester);
      expect(find.text('1 of 2 dropped off'), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
      // Hiruni is still ticked, ready for another try.
      expect(find.text('Drop off Hiruni'), findsOneWidget);
      expect(enabled(tester, 'Drop off Hiruni'), isFalse);

      trips.install(api);
      await tester.tap(find.text('Retry'));
      await settle(tester);
      await tester.tap(find.text('Drop off Hiruni'));
      await settle(tester);

      expect(find.text('2 of 2 dropped off'), findsOneWidget);
    });
  });

  group('ending the trip', () {
    setUp(() => trips.start(1));

    testWidgets('refused while students are on board: the server\'s reason '
        'is shown and the trip goes on', (tester) async {
      trips
        ..mark(1, 1, 'BOARDED')
        ..mark(1, 4, 'BOARDED')
        ..mark(1, 2, 'DROPPED_OFF')
        ..mark(1, 3, 'DROPPED_OFF');
      await openRunningTrip(tester);
      expect(shown(tester, 'panel-stop'), 'Visakha Vidyalaya');

      await tester.tap(find.text('End trip'));
      await settle(tester);
      expect(find.text('End the trip?'), findsOneWidget);
      // Nothing is sent before the driver confirms.
      expect(api.callsTo('POST', '/api/driver/trips/1/complete'), isEmpty);

      await tester.tap(find.widgetWithText(TextButton, 'End trip'));
      await settle(tester);

      expect(api.callsTo('POST', '/api/driver/trips/1/complete'), hasLength(1));
      expect(find.text('The trip cannot end yet'), findsOneWidget);
      expect(
        find.text(
          '2 students are still on board. Record every drop-off before '
          'ending the trip.',
        ),
        findsOneWidget,
      );
      await closeDialog(tester);

      expect(find.byType(TripLiveView), findsOneWidget);
      expect(location.isListening, isTrue);
    });

    testWidgets('changing one\'s mind sends nothing', (tester) async {
      for (final id in [1, 2, 3, 4]) {
        trips.mark(1, id, 'DROPPED_OFF');
      }
      await openRunningTrip(tester);

      await tester.tap(find.text('End trip'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settle(tester);

      expect(api.callsTo('POST', '/api/driver/trips/1/complete'), isEmpty);
      expect(find.byType(TripLiveView), findsOneWidget);
    });

    testWidgets('with everyone dropped off: the summary, and sharing and '
        'the directions stop', (tester) async {
      trips
        ..mark(1, 1, 'DROPPED_OFF')
        ..mark(1, 2, 'DROPPED_OFF')
        ..mark(1, 3, 'DROPPED_OFF')
        ..mark(1, 4, 'NO_SHOW');
      await openRunningTrip(tester);

      // Nowhere left to drive to.
      expect(shown(tester, 'nav-distance'), 'All done');
      expect(
        shown(tester, 'nav-instruction'),
        'Every stop is done. End the trip below.',
      );
      expect(find.byKey(const Key('nav-stop')), findsNothing);
      expect(
        find.bySemanticsLabel('Part 2 of 2: Drop at schools. Done'),
        findsOneWidget,
      );
      expect(shown(tester, 'panel-stop'), 'Every stop is done');
      expect(
        find.text(
          'End the trip to tell parents and stop sharing your location.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('End trip'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'End trip'));
      await settle(tester);

      expect(find.byType(TripSummaryView), findsOneWidget);
      expect(find.text('Trip completed'), findsOneWidget);
      expect(
        find.text('Parents have been told. Your location is no longer shared.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Dropped off: 3'), findsOneWidget);
      expect(find.bySemanticsLabel('Absent: 0'), findsOneWidget);
      expect(find.bySemanticsLabel('Not at stop: 1'), findsOneWidget);
      expect(find.text('Hiruni Bandara'), findsOneWidget);
      expect(location.isListening, isFalse);
      // A trip that is over needs no directions.
      final asked = api.callsTo('GET', directions1).length;
      await tester.pump(const Duration(seconds: 40));
      expect(api.callsTo('GET', directions1), hasLength(asked));

      await tester.tap(find.text('Back to today'));
      await settle(tester);

      expect(find.byType(TripScreen), findsNothing);
      expect(find.byType(DriverHome), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('View summary'), findsOneWidget);
      // The afternoon trip can be started now.
      expect(enabled(tester, 'Start trip'), isTrue);
    });
  });

  group('starting a trip', () {
    testWidgets('refused by the server: its reason is shown', (tester) async {
      await openApp(tester);
      // The afternoon trip was started somewhere else meanwhile.
      trips.start(2);

      await tester.tap(find.text('Start trip').first);
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Start trip'));
      await settle(tester);

      expect(find.text('The trip could not be started'), findsOneWidget);
      expect(
        find.text('Finish your current trip before starting another one.'),
        findsOneWidget,
      );
      await closeDialog(tester);

      expect(find.byType(TripScreen), findsNothing);
    });

    testWidgets('no connection: said, and nothing starts', (tester) async {
      await openApp(tester);
      api.offline('POST', '/api/driver/trips/1/start');

      await tester.tap(find.text('Start trip').first);
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Start trip'));
      await settle(tester);

      expect(find.text('The trip could not be started'), findsOneWidget);
      expect(
        find.textContaining('There is no connection, so nothing was recorded'),
        findsOneWidget,
      );
      await closeDialog(tester);
      expect(find.byType(TripScreen), findsNothing);
      expect(location.isListening, isFalse);
    });

    testWidgets('a trip that is over opens its summary from Today', (
      tester,
    ) async {
      for (final id in [1, 2, 3, 4]) {
        trips.mark(1, id, 'DROPPED_OFF');
      }
      trips.complete(1);
      await openApp(tester);

      await tester.tap(find.text('View summary'));
      await settle(tester);

      expect(find.byType(TripSummaryView), findsOneWidget);
      expect(find.text('Trip summary'), findsOneWidget);
      expect(find.bySemanticsLabel('Dropped off: 4'), findsOneWidget);
      // A finished trip shares nothing and needs no directions.
      expect(location.isListening, isFalse);
      expect(api.callsTo('POST', location1), isEmpty);
      expect(api.callsTo('GET', directions1), isEmpty);
    });
  });

  group('the afternoon trip: handing a child over at home', () {
    const dropOff3 = '/api/driver/trips/2/students/3/drop-off';

    setUp(() {
      trips
        ..start(2)
        ..mark(2, 1, 'BOARDED')
        ..mark(2, 2, 'BOARDED')
        ..mark(2, 3, 'BOARDED');
    });

    Future<void> openHandover(WidgetTester tester, String firstName) async {
      await openRunningTrip(tester);
      await reveal(tester, find.text('Hand over $firstName'));
      await tester.tap(find.text('Hand over $firstName'));
      await settle(tester);
      expect(find.byType(HandoverScreen), findsOneWidget);
    }

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.text('Confirm safe handover'));
      await settle(tester);
    }

    /// True when the adult called [name] is the chosen one.
    bool chosen(WidgetTester tester, String name) => tester
        .widget<OptionTile>(find.widgetWithText(OptionTile, name))
        .selected;

    testWidgets('the trip screen leads to the handover of each child', (
      tester,
    ) async {
      await openRunningTrip(tester);

      // The second half of the afternoon: the homes.
      expect(
        find.bySemanticsLabel('Part 1 of 2: Collect at schools. Done'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Part 2 of 2: Drop at homes. Now'),
        findsOneWidget,
      );
      expect(shown(tester, 'nav-stop'), 'Drop off at 15 Nawala Road, Nawala');
      expect(shown(tester, 'panel-stop'), '15 Nawala Road, Nawala');
      expect(find.text('Home · 1 student'), findsOneWidget);
      expect(find.text('Stop 3 of 4'), findsOneWidget);
      expect(find.text('3 of 3 on board'), findsOneWidget);
      expect(inTile('Thisal Gunawardena', 'Hand over Thisal'), findsOneWidget);
      // A child is never just "dropped off" at home.
      expect(find.text('Board'), findsNothing);
      expect(find.text('Drop off at school'), findsNothing);
    });

    testWidgets('asks who receives the child, and nothing else: a family '
        'that listed nobody leaves the parent, who is already chosen', (
      tester,
    ) async {
      await openHandover(tester, 'Thisal');

      expect(find.text('AFTERNOON HANDOVER'), findsOneWidget);
      expect(find.text('Thisal Gunawardena'), findsOneWidget);
      expect(find.text('15 Nawala Road, Nawala'), findsOneWidget);
      expect(find.text('Who is receiving Thisal?'), findsOneWidget);
      expect(
        find.text(
          'Hand Thisal to an adult only. The parent sees the name you '
          'choose.',
        ),
        findsOneWidget,
      );
      expect(find.text('Parent'), findsOneWidget);
      expect(find.text('Someone else'), findsOneWidget);
      expect(find.text("Not on the family's list"), findsOneWidget);
      expect(chosen(tester, 'Chathura Gunawardena'), isTrue);
      expect(chosen(tester, 'Someone else'), isFalse);
      // There is no PIN or anything else to type.
      expect(find.byType(TextField), findsNothing);
      expect(find.bySemanticsLabel('SOS: report an emergency'), findsOneWidget);
      // Nothing is sent until the driver confirms.
      expect(api.callsTo('POST', dropOff3), isEmpty);

      await confirm(tester);

      // The name of the adult is all the server is told.
      expect(api.callsTo('POST', dropOff3).single.json, {
        'receivedBy': 'Chathura Gunawardena',
      });
      expect(find.text('Handed over safely'), findsOneWidget);
      expect(
        find.textContaining('Thisal Gunawardena → Chathura Gunawardena at'),
        findsOneWidget,
      );
      expect(
        find.text('Chathura Gunawardena has been notified.'),
        findsOneWidget,
      );
      expect(trips.detail(2)['trip']['droppedOff'], 1);

      await tester.tap(find.text('Next stop · 42 Lake Drive, Rajagiriya'));
      await settle(tester);

      expect(find.byType(HandoverScreen), findsNothing);
      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(find.text('Stop 4 of 4'), findsOneWidget);
      expect(shown(tester, 'nav-stop'), 'Drop off at 42 Lake Drive, Rajagiriya');
    });

    testWidgets('several adults on the family\'s list: the driver has to '
        'choose one, with the health note in view', (tester) async {
      trips.mark(2, 3, 'DROPPED_OFF');
      await openHandover(tester, 'Sanuli');
      const dropOff1 = '/api/driver/trips/2/students/1/drop-off';

      expect(find.text('Who is receiving Sanuli?'), findsOneWidget);
      expect(
        find.text('Peanuts (severe) · Mild asthma - inhaler in bag'),
        findsOneWidget,
      );
      // The parent first, without being listed twice, then the others.
      expect(find.text('Nadeesha Perera'), findsOneWidget);
      expect(find.text('Mother'), findsOneWidget);
      expect(find.text('Sunil Perera'), findsOneWidget);
      expect(find.text('Father'), findsOneWidget);
      expect(find.text('Kamala Dissanayake'), findsOneWidget);
      expect(find.text('Grandmother'), findsOneWidget);
      for (final name in [
        'Nadeesha Perera',
        'Sunil Perera',
        'Kamala Dissanayake',
        'Someone else',
      ]) {
        expect(chosen(tester, name), isFalse, reason: name);
      }

      // Nobody chosen yet.
      await confirm(tester);
      expect(find.text('Choose who is receiving the child'), findsOneWidget);
      expect(api.callsTo('POST', dropOff1), isEmpty);

      await tester.tap(find.text('Kamala Dissanayake'));
      await tester.pump();
      expect(chosen(tester, 'Kamala Dissanayake'), isTrue);
      expect(find.text('Choose who is receiving the child'), findsNothing);
      await confirm(tester);

      expect(api.callsTo('POST', dropOff1).single.json, {
        'receivedBy': 'Kamala Dissanayake',
      });
      expect(find.text('Handed over safely'), findsOneWidget);

      // Kavin is still on board at this stop.
      await tester.tap(find.text('Back to the trip'));
      await settle(tester);

      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(
        find.textContaining('Handed over to Kamala Dissanayake'),
        findsOneWidget,
      );
      await reveal(tester, find.text('Hand over Kavin'));
    });

    testWidgets('a mother who listed only herself is chosen, as "Mother"', (
      tester,
    ) async {
      trips.mark(2, 3, 'DROPPED_OFF');
      await openHandover(tester, 'Kavin');

      expect(find.text('Mother'), findsOneWidget);
      expect(find.text('Parent'), findsNothing);
      expect(chosen(tester, 'Nadeesha Perera'), isTrue);

      await confirm(tester);

      expect(
        api
            .callsTo('POST', '/api/driver/trips/2/students/2/drop-off')
            .single
            .json,
        {'receivedBy': 'Nadeesha Perera'},
      );
      expect(find.text('Handed over safely'), findsOneWidget);
    });

    testWidgets('someone who is not on the list: their name is asked for, '
        'with a warning and the parent one tap away', (tester) async {
      await openHandover(tester, 'Thisal');

      await tester.tap(find.text('Someone else'));
      await tester.pump();

      expect(chosen(tester, 'Someone else'), isTrue);
      expect(chosen(tester, 'Chathura Gunawardena'), isFalse);
      expect(find.text('Name of the adult'), findsOneWidget);
      expect(find.text('Check before you hand over'), findsOneWidget);
      expect(
        find.text(
          'The family did not name this adult. Call Chathura Gunawardena '
          'first if you are not sure.',
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Call the parent'));
      await settle(tester);
      expect(launcher.called, ['+94771234568']);

      // No name yet.
      await confirm(tester);
      expect(find.text('Enter the name of the adult'), findsOneWidget);
      expect(api.callsTo('POST', dropOff3), isEmpty);

      await tester.enterText(find.byType(TextField), '  Aunt Mala ');
      await tester.pump();
      expect(find.text('Enter the name of the adult'), findsNothing);
      await confirm(tester);

      expect(api.callsTo('POST', dropOff3).single.json, {
        'receivedBy': 'Aunt Mala',
      });
      expect(find.text('Handed over safely'), findsOneWidget);
      expect(
        find.textContaining('Thisal Gunawardena → Aunt Mala at'),
        findsOneWidget,
      );
    });

    testWidgets('no adult known at all: the driver types the name', (
      tester,
    ) async {
      // HAND-WRITTEN: the server always sends the parent's name. Taken
      // out here, nobody is left to choose from.
      final roster = trips.detail(2)['roster'] as List;
      (roster.firstWhere((entry) => entry['studentId'] == 3) as Map)
        ..remove('parentName')
        ..remove('parentPhone');
      await openHandover(tester, 'Thisal');

      expect(chosen(tester, 'Someone else'), isTrue);
      expect(find.text('Name of the adult'), findsOneWidget);
      expect(
        find.text(
          'The family did not name this adult. Call the parent first if '
          'you are not sure.',
        ),
        findsOneWidget,
      );
      expect(find.text('Call the parent'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Mala Fernando');
      await confirm(tester);

      expect(api.callsTo('POST', dropOff3).single.json, {
        'receivedBy': 'Mala Fernando',
      });
      expect(find.text('Handed over safely'), findsOneWidget);
      expect(find.text('The parent has been notified.'), findsOneWidget);
    });

    testWidgets('a name the server does not accept (400): its words under '
        'the list, and the child stays on board', (tester) async {
      await openHandover(tester, 'Thisal');
      // HAND-WRITTEN in the server's error format (`error_validation`):
      // the app never sends a name of more than 120 characters, so the
      // real server had nothing to refuse.
      api.fail(
        'POST',
        dropOff3,
        400,
        'Please correct the highlighted fields',
        fieldErrors: {'receivedBy': 'size must be between 0 and 120'},
      );

      await confirm(tester);

      expect(find.text('size must be between 0 and 120'), findsOneWidget);
      expect(find.text('Handed over safely'), findsNothing);
      expect(find.text('Who is receiving Thisal?'), findsOneWidget);
      expect(trips.detail(2)['trip']['boarded'], 3);
    });

    testWidgets('"No one at home": asked first, then guidance; the child '
        'stays on board', (tester) async {
      await openHandover(tester, 'Thisal');

      await tester.tap(find.text('No one at home'));
      await settle(tester);
      expect(find.text('No one at home for Thisal?'), findsOneWidget);
      expect(
        api.callsTo('POST', '/api/driver/trips/2/students/3/handover-issue'),
        isEmpty,
      );

      await tester.tap(find.widgetWithText(TextButton, 'No one at home'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/2/students/3/handover-issue'),
        hasLength(1),
      );
      expect(find.text('Do not leave Thisal alone'), findsOneWidget);
      expect(find.text('What happens next'), findsOneWidget);
      expect(find.text('Call Chathura Gunawardena'), findsOneWidget);
      expect(find.text('Continue the route'), findsOneWidget);
      expect(find.text('Still nobody? Contact NovaSys'), findsOneWidget);
      expect(trips.detail(2)['trip']['boarded'], 3);

      // Step 1: call the parent.
      await tester.tap(find.byType(CallButton));
      await settle(tester);
      expect(launcher.called, ['+94771234568']);

      // A guardian turns up after all.
      await tester.tap(find.text('Guardian arrived · verify now'));
      await settle(tester);
      expect(find.text('Who is receiving Thisal?'), findsOneWidget);
      expect(
        find.text('Nobody was home earlier. Thisal is still on board.'),
        findsOneWidget,
      );
    });

    testWidgets('after "No one at home" the route continues with the '
        'child on board, and the stop stays on the list', (tester) async {
      await openHandover(tester, 'Thisal');
      await tester.tap(find.text('No one at home'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'No one at home'));
      await settle(tester);

      await tester.tap(find.text('Continue route with Thisal on board'));
      await settle(tester);

      expect(find.byType(HandoverScreen), findsNothing);
      expect(shown(tester, 'panel-stop'), '42 Lake Drive, Rajagiriya');
      expect(find.text('3 of 3 on board'), findsOneWidget);

      await openAllStops(tester);
      expect(find.text('2 of 4 done'), findsOneWidget);

      // Back at his home later, the card remembers.
      await tester.tap(find.text('15 Nawala Road, Nawala'));
      await settle(tester);
      expect(find.text('Nobody was home earlier'), findsOneWidget);
      expect(find.text('Hand over Thisal'), findsOneWidget);
    });

    testWidgets('changing one\'s mind about "No one at home" sends '
        'nothing', (tester) async {
      await openHandover(tester, 'Thisal');

      await tester.tap(find.text('No one at home'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/2/students/3/handover-issue'),
        isEmpty,
      );
      expect(find.text('Who is receiving Thisal?'), findsOneWidget);
    });

    testWidgets('no connection: the handover cannot be recorded, and the '
        'screen says to keep the child', (tester) async {
      await openHandover(tester, 'Thisal');

      connectivity.setOnline(false);
      await settle(tester);

      expect(find.text('No connection'), findsOneWidget);
      expect(
        find.text(
          'The handover cannot be recorded until the connection is back. '
          'Keep the child with you.',
        ),
        findsOneWidget,
      );
      expect(enabled(tester, 'Confirm safe handover'), isFalse);
      expect(enabled(tester, 'No one at home'), isFalse);
    });

    testWidgets('the connection drops while confirming: said in a dialog, '
        'nothing is recorded', (tester) async {
      await openHandover(tester, 'Thisal');
      api.offline('POST', dropOff3);

      await confirm(tester);

      expect(find.text('The handover was not recorded'), findsOneWidget);
      await closeDialog(tester);
      expect(find.text('Handed over safely'), findsNothing);
      expect(trips.detail(2)['trip']['boarded'], 3);
    });
  });

  group('the afternoon trip, at a school', () {
    testWidgets('children get ON here: Board and Not at stop', (tester) async {
      trips.start(2);
      await openRunningTrip(tester);

      expect(
        shown(tester, 'nav-stop'),
        'Collect students at Visakha Vidyalaya',
      );
      expect(shown(tester, 'panel-stop'), 'Visakha Vidyalaya');
      expect(find.text('School · 1 student'), findsOneWidget);
      expect(find.text('Stop 1 of 4'), findsOneWidget);
      expect(inTile('Sanuli Perera', 'Board'), findsOneWidget);
      expect(inTile('Sanuli Perera', 'Not at stop'), findsOneWidget);
      expect(find.text('Drop off at school'), findsNothing);

      await tester.tap(inTile('Sanuli Perera', 'Board'));
      await settle(tester);

      expect(
        api.callsTo('POST', '/api/driver/trips/2/students/1/board'),
        hasLength(1),
      );
      expect(find.text('1 of 3 on board'), findsOneWidget);
    });

    testWidgets('a child who was not collected cannot be handed over', (
      tester,
    ) async {
      // Kavin and Sanuli are on board; Thisal was never collected, yet
      // the driver opens his home stop from All stops.
      trips
        ..start(2)
        ..mark(2, 1, 'BOARDED')
        ..mark(2, 2, 'BOARDED');
      await openRunningTrip(tester);
      expect(shown(tester, 'panel-stop'), 'Royal College');

      await openAllStops(tester);
      await tester.tap(find.text('15 Nawala Road, Nawala'));
      await settle(tester);

      expect(
        find.text('Thisal is not on board. Collect them at school first.'),
        findsOneWidget,
      );
      expect(find.text('Hand over Thisal'), findsNothing);
    });
  });
}
