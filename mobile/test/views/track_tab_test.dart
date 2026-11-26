import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/controllers/children_controller.dart';
import 'package:novasys_mobile/controllers/links_controller.dart';
import 'package:novasys_mobile/controllers/rules_controller.dart';
import 'package:novasys_mobile/controllers/tracking_controller.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/students_api.dart';
import 'package:novasys_mobile/services/tracking_api.dart';
import 'package:novasys_mobile/views/common/state_views.dart';
import 'package:novasys_mobile/views/common/status_chip.dart';
import 'package:novasys_mobile/views/parent/track/track_tab.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

const trackingPath = '/api/parent/students/*/tracking';
const signalKey = Key('track-signal');
const noteKey = Key('track-note');
const etaKey = Key('track-eta');

void main() {
  late FakeApi api;
  late FakeRealtime realtime;
  late FakeClock clock;
  late ChildrenController children;
  late TrackingController tracking;

  setUpAll(loadAppFont);

  setUp(() {
    api = FakeApi()..fixture('GET', '/api/parent/students', 'students');
    realtime = FakeRealtime();
    // 06:40 in Colombo, during the morning trip.
    clock = FakeClock(DateTime.utc(2026, 11, 25, 1, 10));
    children = ChildrenController(
      StudentsApi(api.client),
      CommonApi(api.client),
    );
    tracking = TrackingController(
      api: TrackingApi(api.client),
      realtime: realtime,
      rules: RulesController(CommonApi(api.client)),
      clock: clock.call,
      // Only the 5-second redraw runs in these tests, not the reload.
      refreshEvery: const Duration(hours: 1),
    );
  });

  /// Opens the Track tab for Sanuli (child 1) with [answer] as what the
  /// server says about her trip.
  Future<void> openTrack(WidgetTester tester, Object? answer) async {
    usePhone(tester);
    addTearDown(tracking.dispose);
    addTearDown(children.dispose);
    api.reply('GET', trackingPath, answer);
    await children.load();
    children.select(1);
    await tracking.watch(1);
    await tester.pumpWidget(
      inApp(
        const Scaffold(body: TrackTab()),
        providers: [
          ChangeNotifierProvider.value(value: children),
          ChangeNotifierProvider.value(value: tracking),
          Provider<LinksController>(
            create: (_) => LinksController(FakeLauncher()),
          ),
        ],
      ),
    );
    await tester.pump();
  }

  /// Lets time pass on the clock and on the 5-second redraw timer.
  Future<void> wait(WidgetTester tester, Duration time) async {
    clock.advance(time);
    await tester.pump(time);
    await tester.pump();
  }

  String signalText(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(of: find.byKey(signalKey), matching: find.byType(Text)),
      )
      .data!;

  Color? signalColor(WidgetTester tester) => tester
      .widget<Material>(
        find
            .descendant(
              of: find.byKey(signalKey),
              matching: find.byType(Material),
            )
            .first,
      )
      .color;

  String etaText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(etaKey)).data!;

  InfoBanner note(WidgetTester tester) =>
      tester.widget<InfoBanner>(find.byKey(noteKey));

  // The van marker on the map, by what a screen reader says for it.
  final liveVan = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'School van, live position',
  );
  final lastKnownVan = find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.label == 'School van, last known position',
  );

  group('LIVE: fresh positions keep arriving', () {
    testWidgets('says "Live", shows the exact arrival time and a live van', (
      tester,
    ) async {
      await openTrack(tester, runningTrip(secondsSinceUpdate: 8));

      expect(signalText(tester), 'Live · 8s ago');
      expect(etaText(tester), '06:52');
      expect(find.byKey(noteKey), findsNothing);
      expect(liveVan, findsOneWidget);
      expect(lastKnownVan, findsNothing);
      expect(find.text('Van arrives at your home'), findsOneWidget);
    });

    testWidgets('the age keeps counting while the screen is open', (
      tester,
    ) async {
      await openTrack(tester, runningTrip(secondsSinceUpdate: 8));

      await wait(tester, const Duration(seconds: 5));
      expect(signalText(tester), 'Live · 13s ago');

      await wait(tester, const Duration(seconds: 40));
      expect(signalText(tester), 'Live · 53s ago');
      expect(find.byKey(noteKey), findsNothing);
    });

    testWidgets('once the child is on board the heading says so', (
      tester,
    ) async {
      await openTrack(tester, runningTrip(attendance: 'BOARDED'));
      expect(find.text('Sanuli arrives at school'), findsOneWidget);
      expect(find.text('On the bus'), findsOneWidget);
    });

    testWidgets('in the afternoon the van comes to the school first, then '
        'home (hand-written: the captured trip is the morning one)', (
      tester,
    ) async {
      final stops = fixtureMap('tracking_scheduled')['stops'] as List;
      final home = {...stops.first as Map, 'stopType': 'DROPOFF'};
      final school = stops.last;
      final afternoon = {
        ...runningTrip(),
        'stops': [school, home],
        'childStop': school,
      };
      await openTrack(tester, afternoon);
      expect(
        find.text('Van arrives at school to collect Sanuli'),
        findsOneWidget,
      );

      api.reply('GET', trackingPath, {
        ...afternoon,
        'attendanceStatus': 'BOARDED',
        'childStop': home,
      });
      await tracking.refresh();
      await tester.pump();
      expect(find.text('Sanuli arrives home'), findsOneWidget);
    });
  });

  group('STALE: the last position is old', () {
    testWidgets('a silent van turns stale by itself: different words, a '
        'warning, an approximate time and a greyed van', (tester) async {
      await openTrack(tester, runningTrip(secondsSinceUpdate: 8));
      final liveColor = signalColor(tester);
      expect(signalText(tester), startsWith('Live'));

      // Two minutes pass and no new position arrives.
      await wait(tester, const Duration(minutes: 2));

      expect(signalText(tester), 'Updated 2 min ago');
      expect(signalText(tester), isNot(contains('Live')));
      expect(
        note(tester).message,
        'Weak GPS signal. The bus may be further along. Last position at '
        '06:39.',
      );
      expect(note(tester).tone, StatusTone.warning);
      // "~" marks the time as an estimate.
      expect(etaText(tester), '~06:52');
      expect(lastKnownVan, findsOneWidget);
      expect(liveVan, findsNothing);
      // The pill is tinted, so the difference is not only in the words.
      expect(signalColor(tester), isNot(liveColor));
    });

    testWidgets('an old position reported by the server is stale at once', (
      tester,
    ) async {
      await openTrack(tester, runningTrip(secondsSinceUpdate: 300));

      expect(signalText(tester), 'Updated 5 min ago');
      expect(find.byKey(noteKey), findsOneWidget);
      expect(etaText(tester), '~06:52');
      expect(lastKnownVan, findsOneWidget);
      expect(liveVan, findsNothing);
    });

    testWidgets('a new position from the socket makes it live again', (
      tester,
    ) async {
      await openTrack(tester, runningTrip(secondsSinceUpdate: 300));
      expect(signalText(tester), startsWith('Updated'));

      realtime.emitTrip(locationEvent());
      await tester.pump();

      expect(signalText(tester), 'Live · 0s ago');
      expect(find.byKey(noteKey), findsNothing);
      expect(etaText(tester), '06:52');
      expect(liveVan, findsOneWidget);
      expect(lastKnownVan, findsNothing);
    });
  });

  group('LOCATION UNAVAILABLE: the trip runs but no position has arrived', () {
    testWidgets('says so, shows no van and no arrival time', (tester) async {
      await openTrack(tester, runningTrip(withPosition: false));

      expect(signalText(tester), 'Location unavailable');
      expect(etaText(tester), '—');
      expect(
        note(tester).message,
        'No location from the van yet. The map shows home and school until '
        'the first position arrives.',
      );
      expect(note(tester).tone, StatusTone.neutral);
      expect(liveVan, findsNothing);
      expect(lastKnownVan, findsNothing);
      // Home and school are still on the map.
      expect(find.bySemanticsLabel('Home'), findsWidgets);
      expect(find.bySemanticsLabel('School'), findsWidgets);
    });
  });

  group('no trip is running', () {
    testWidgets('before the trip: when it starts, and no van on the map', (
      tester,
    ) async {
      // The real answer of the backend before the morning trip.
      await openTrack(tester, fixture('tracking_scheduled'));

      expect(signalText(tester), 'Starts at 06:15');
      expect(etaText(tester), '06:15');
      expect(
        find.text('The trip has not started. It starts at'),
        findsOneWidget,
      );
      expect(find.text('The morning trip starts at 06:15.'), findsOneWidget);
      expect(find.byKey(noteKey), findsNothing);
      expect(liveVan, findsNothing);
      expect(lastKnownVan, findsNothing);
    });

    testWidgets('the driver is shown with a call button', (tester) async {
      await openTrack(tester, fixture('tracking_scheduled'));
      expect(find.text('Ruwan Jayasinghe'), findsOneWidget);
      expect(find.text('WP PH-4521 · Toyota HiAce'), findsOneWidget);
      expect(find.bySemanticsLabel('Call Ruwan'), findsOneWidget);
    });

    testWidgets('a child marked absent is told apart from a missing van', (
      tester,
    ) async {
      await openTrack(
        tester,
        fixtureWith('tracking_scheduled', {
          'attendanceStatus': 'ABSENT',
          'statusText': 'Sanuli is marked absent for this trip.',
        }),
      );
      expect(signalText(tester), 'Marked absent');
      expect(find.text('Sanuli is marked absent'), findsOneWidget);
      expect(find.text('View absences'), findsOneWidget);
    });
  });

  group('loading, failing and empty', () {
    testWidgets('the trip could not be loaded: error with Retry, and Retry '
        'loads it', (tester) async {
      usePhone(tester);
      addTearDown(tracking.dispose);
      addTearDown(children.dispose);
      api.offline('GET', trackingPath);
      await children.load();
      children.select(1);
      await tracking.watch(1);
      await tester.pumpWidget(
        inApp(
          const Scaffold(body: TrackTab()),
          providers: [
            ChangeNotifierProvider.value(value: children),
            ChangeNotifierProvider.value(value: tracking),
          ],
        ),
      );

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
      expect(find.byKey(signalKey), findsNothing);

      api.reply('GET', trackingPath, runningTrip());
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(ErrorState), findsNothing);
      expect(signalText(tester), 'Live · 8s ago');
    });

    testWidgets('a parent without children is told what to do', (tester) async {
      usePhone(tester);
      addTearDown(tracking.dispose);
      addTearDown(children.dispose);
      api.reply('GET', '/api/parent/students', const <Object>[]);
      await children.load();
      await tester.pumpWidget(
        inApp(
          const Scaffold(body: TrackTab()),
          providers: [
            ChangeNotifierProvider.value(value: children),
            ChangeNotifierProvider.value(value: tracking),
          ],
        ),
      );
      expect(find.text('Nothing to track yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add a child'), findsOneWidget);
    });
  });
}
