import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/controllers/children_controller.dart';
import 'package:novasys_mobile/controllers/notifications_controller.dart';
import 'package:novasys_mobile/controllers/payments_controller.dart';
import 'package:novasys_mobile/core/routing/routes.dart';
import 'package:novasys_mobile/services/preferences_store.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/auth/sign_in_screen.dart';
import 'package:novasys_mobile/views/auth/welcome_screen.dart';
import 'package:novasys_mobile/views/common/fallback_screens.dart';
import 'package:novasys_mobile/views/driver/driver_shell.dart';
import 'package:novasys_mobile/views/parent/account/account_tab.dart';
import 'package:novasys_mobile/views/parent/home/home_tab.dart';
import 'package:novasys_mobile/views/parent/parent_shell.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/samples.dart';

/// The whole app, started the way `main()` starts it, against a fake
/// server that answers like the demo parent account.
void main() {
  late FakeApi api;
  late MemoryTokenStorage tokens;
  late MemoryPreferencesStore preferences;
  late FakeConnectivity connectivity;
  late FakeRealtime realtime;

  setUpAll(loadAppFont);

  setUp(() {
    api = demoParentServer();
    tokens = MemoryTokenStorage();
    preferences = MemoryPreferencesStore();
    connectivity = FakeConnectivity();
    realtime = FakeRealtime();
  });

  Future<void> startApp(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
  }) async {
    usePhone(tester, size: size, textScale: textScale);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: tokens,
          preferences: preferences,
          connectivity: connectivity,
          realtime: realtime,
        ),
      ),
    );
    await settle(tester);
  }

  /// From the welcome screen to the signed-in side.
  Future<void> signIn(WidgetTester tester) async {
    // On a small screen the pages scroll to reach their buttons.
    await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Sign in'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '+94771234567');
    await tester.enterText(find.byType(TextFormField).at(1), 'Parent@123');
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Sign in'));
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

  /// Scrolls the Account tab until [finder] can be tapped.
  Future<void> showOnAccountTab(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byType(AccountTab),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(tester);
  }

  group('starting the app', () {
    testWidgets('first start: the welcome screen, and no request is sent', (
      tester,
    ) async {
      await startApp(tester);

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text('Safe rides to school, every day'), findsOneWidget);
      expect(find.text('Create an account'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('a saved session opens the parent side without signing in', (
      tester,
    ) async {
      tokens.token = 'saved.token';

      await startApp(tester);

      expect(find.byType(ParentShell), findsOneWidget);
      expect(find.text('Hi Nadeesha'), findsOneWidget);
      expect(api.callsTo('POST', '/api/auth/login'), isEmpty);
      expect(api.calls.first.path, '/api/auth/me');
      expect(
        api.calls.every((call) => call.authorization == 'Bearer saved.token'),
        isTrue,
      );
      expect(realtime.connectedToken, 'saved.token');
    });

    testWidgets('saved session but the server cannot be reached: a '
        'no-connection screen with Retry, which then continues', (
      tester,
    ) async {
      tokens.token = 'saved.token';
      api.offline('GET', '/api/auth/me');

      await startApp(tester);

      expect(find.text('No connection'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
      expect(find.text('Server settings'), findsOneWidget);
      // The banner above every screen says the same.
      expect(
        find.text('Cannot reach the NovaSys server. Trying again…'),
        findsOneWidget,
      );
      // The token is kept: being offline must not sign anyone out.
      expect(tokens.token, 'saved.token');

      api.fixture('GET', '/api/auth/me', 'me');
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await settle(tester);

      expect(find.text('Hi Nadeesha'), findsOneWidget);
      expect(
        find.text('Cannot reach the NovaSys server. Trying again…'),
        findsNothing,
      );
    });

    testWidgets('a saved session the server no longer accepts: "Session '
        'expired", then the sign-in screen', (tester) async {
      tokens.token = 'old.token';
      api.fail('GET', '/api/auth/me', 401, 'Unauthorized');

      await startApp(tester);

      expect(find.text('Session expired'), findsOneWidget);
      expect(tokens.token, isNull);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign in'),
        ),
      );
      await settle(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
    });
  });

  group('the parent side', () {
    testWidgets('signing in opens Home, and every tab shows the data of '
        'the account', (tester) async {
      await startApp(tester);
      await signIn(tester);

      // Home.
      expect(find.byType(ParentShell), findsOneWidget);
      expect(find.text('Hi Nadeesha'), findsOneWidget);
      expect(find.text('The morning trip starts at 06:15.'), findsOneWidget);
      expect(find.text('Mark absent'), findsOneWidget);
      expect(find.textContaining('LKR 10,560'), findsWidgets);

      await openTab(tester, 'Track');
      expect(find.byKey(const Key('track-signal')), findsOneWidget);
      expect(find.text('Starts at 06:15'), findsOneWidget);

      await openTab(tester, 'Payments');
      expect(find.textContaining('INV-202611-00001'), findsOneWidget);
      expect(find.text('Payment history'), findsOneWidget);

      await openTab(tester, 'Alerts');
      expect(find.text('Payment due in 7 days'), findsOneWidget);

      await openTab(tester, 'Account');
      expect(find.text('Nadeesha Perera'), findsOneWidget);
      expect(find.text('Kavin'), findsOneWidget);
      expect(find.text('Sanuli'), findsOneWidget);

      // Nothing the app asked for was missing from the fake server, and
      // every request after sign-in carried the token.
      expect(api.unhandled, isEmpty);
      expect(
        api.calls
            .where((call) => call.path != '/api/auth/login')
            .every((call) => call.authorization == 'Bearer FIXTURE.TOKEN'),
        isTrue,
      );
      expect(tokens.token, 'FIXTURE.TOKEN');
      expect(realtime.connectedToken, 'FIXTURE.TOKEN');
      expect(realtime.hasNotificationListener, isTrue);
    });

    testWidgets('the unread alerts are counted on the Alerts tab', (
      tester,
    ) async {
      await startApp(tester);
      await signIn(tester);
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Back on another tab returns to Home first', (tester) async {
      await startApp(tester);
      await signIn(tester);
      await openTab(tester, 'Payments');

      await tester.binding.handlePopRoute();
      await settle(tester);

      expect(find.text('Hi Nadeesha'), findsOneWidget);
      expect(find.byType(ParentShell), findsOneWidget);
    });

    testWidgets('a driver account opens the driver side instead', (
      tester,
    ) async {
      // The role in the sign-in answer decides which side opens. The
      // driver side has its own tests in driver_flow_test.dart.
      api = demoDriverServer();

      await startApp(tester);
      await signIn(tester);

      expect(find.byType(DriverShell), findsOneWidget);
      expect(find.byType(ParentShell), findsNothing);
      expect(find.text('Hi Ruwan'), findsOneWidget);
      // No parent request is made for a driver.
      expect(
        api.calls.where((call) => call.path.startsWith('/api/parent')),
        isEmpty,
      );
      expect(api.unhandled, isEmpty);
    });
  });

  group('the session ends', () {
    testWidgets('expired while the app is open: several requests fail at '
        'once, ONE dialog appears, then the sign-in screen', (tester) async {
      await startApp(tester);
      await signIn(tester);

      // From now on the server rejects the token.
      for (final path in [
        '/api/parent/students',
        '/api/parent/invoices',
        '/api/parent/payments',
        '/api/notifications',
        '/api/notifications/unread-count',
      ]) {
        api.fail('GET', path, 401, 'Unauthorized');
      }
      final context = tester.element(find.byType(HomeTab));
      context.read<ChildrenController>().load();
      context.read<PaymentsController>().load();
      context.read<NotificationsController>().load();
      await settle(tester);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Session expired'), findsOneWidget);
      expect(
        find.text(
          'For your security you have been signed out. Sign in again to '
          'continue.',
        ),
        findsOneWidget,
      );
      expect(tokens.token, isNull);
      expect(realtime.connectedToken, isNull);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign in'),
        ),
      );
      await settle(tester);

      // No second dialog is waiting behind the first.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(ParentShell), findsNothing);
    });

    testWidgets('after an expired session, signing in again works', (
      tester,
    ) async {
      tokens.token = 'old.token';
      api.fail('GET', '/api/auth/me', 401, 'Unauthorized');
      await startApp(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign in'),
        ),
      );
      await settle(tester);

      api.fixture('GET', '/api/auth/me', 'me');
      await tester.enterText(find.byType(TextFormField).at(0), '+94771234567');
      await tester.enterText(find.byType(TextFormField).at(1), 'Parent@123');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await settle(tester);

      expect(find.text('Hi Nadeesha'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tokens.token, 'FIXTURE.TOKEN');
    });

    testWidgets('sign out asks first, forgets the token, and the next '
        'sign-in loads everything again', (tester) async {
      await startApp(tester);
      await signIn(tester);
      await openTab(tester, 'Account');
      await showOnAccountTab(tester, find.text('Sign out'));

      await tester.tap(find.text('Sign out'));
      await settle(tester);
      expect(find.text('Sign out?'), findsOneWidget);
      // Cancel keeps the session.
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(tokens.token, 'FIXTURE.TOKEN');

      await tester.tap(find.text('Sign out'));
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign out'),
        ),
      );
      await settle(tester);

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(tokens.token, isNull);
      expect(realtime.connectedToken, isNull);
      // Signing out is not an "expired session".
      expect(find.byType(AlertDialog), findsNothing);

      await signIn(tester);
      expect(find.text('Hi Nadeesha'), findsOneWidget);
      // The children were asked for again: nothing was kept from before.
      expect(api.callsTo('GET', '/api/parent/students'), hasLength(2));
    });
  });

  group('things that go wrong', () {
    testWidgets('an unknown screen name shows "Not found" with a way back', (
      tester,
    ) async {
      await startApp(tester);
      await signIn(tester);

      appNavigatorKey.currentState!.pushNamed('/no-such-screen');
      await settle(tester);

      expect(find.byType(NotFoundScreen), findsOneWidget);
      expect(find.text('We could not find that'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Back to home'));
      await settle(tester);
      expect(find.text('Hi Nadeesha'), findsOneWidget);
    });

    testWidgets('a screen opened with the wrong kind of argument shows '
        '"Not found" instead of crashing', (tester) async {
      await startApp(tester);
      await signIn(tester);

      appNavigatorKey.currentState!.pushNamed(
        Routes.childEdit,
        arguments: 'not a number',
      );
      await settle(tester);

      expect(find.byType(NotFoundScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a record that no longer exists gets its own message', (
      tester,
    ) async {
      await startApp(tester);
      await signIn(tester);

      appNavigatorKey.currentState!.pushNamed(
        Routes.childProfile,
        arguments: 999,
      );
      await settle(tester);

      expect(
        find.text('This child is no longer on your account.'),
        findsOneWidget,
      );
    });

    testWidgets('the offline banner appears above every screen and leaves '
        'by itself', (tester) async {
      await startApp(tester);
      await signIn(tester);

      connectivity.setOnline(false);
      await settle(tester);
      expect(find.text('No internet connection'), findsOneWidget);
      // The screen under the banner is still there.
      expect(find.text('Hi Nadeesha'), findsOneWidget);

      connectivity.setOnline(true);
      await settle(tester);
      expect(find.text('No internet connection'), findsNothing);
    });

    testWidgets('one failing part of Home does not take the screen down', (
      tester,
    ) async {
      api.fail(
        'GET',
        '/api/parent/students/*/tracking',
        500,
        'Tracking is restarting.',
      );
      await startApp(tester);
      await signIn(tester);

      expect(find.text('Hi Nadeesha'), findsOneWidget);
      expect(find.text('We could not load the trip status'), findsOneWidget);
      expect(find.text('Tracking is restarting.'), findsOneWidget);
      expect(find.text('Mark absent'), findsOneWidget);
    });

    testWidgets('the children cannot be loaded: Home shows the error with '
        'Retry, and Retry recovers', (tester) async {
      api.offline('GET', '/api/parent/students');
      await startApp(tester);
      await signIn(tester);

      expect(find.text('No connection'), findsOneWidget);

      api.fixture('GET', '/api/parent/students', 'students');
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await settle(tester);

      expect(find.text('No connection'), findsNothing);
      expect(find.text('Mark absent'), findsOneWidget);
    });

    testWidgets('a new parent without children is shown how to start', (
      tester,
    ) async {
      api
        ..reply('GET', '/api/parent/students', const <Object>[])
        ..reply('GET', '/api/parent/invoices', const <Object>[])
        ..reply('GET', '/api/parent/payments', const <Object>[])
        ..reply('GET', '/api/notifications', const <Object>[])
        ..reply('GET', '/api/notifications/unread-count', {'count': 0});
      await startApp(tester);
      await signIn(tester);

      expect(find.text('Add your children'), findsOneWidget);

      await openTab(tester, 'Track');
      expect(find.text('Nothing to track yet'), findsOneWidget);
      await openTab(tester, 'Payments');
      expect(find.text('No invoices yet'), findsOneWidget);
      await openTab(tester, 'Alerts');
      expect(find.text('No notifications yet'), findsOneWidget);
      await openTab(tester, 'Account');
      expect(find.text('No children yet'), findsOneWidget);
    });
  });

  group('English only', () {
    testWidgets('registration is two steps, the role and then the form, '
        'and neither it nor the welcome and sign-in screens offer a '
        'language', (tester) async {
      await startApp(tester);
      expect(find.byIcon(Icons.language_rounded), findsNothing);

      await tapVisible(tester, find.text('Create an account'));
      await settle(tester);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      await tapVisible(tester, find.text('Continue'));
      await settle(tester);
      expect(find.text('Step 2 of 2'), findsOneWidget);
      expect(find.text('Register as a parent'), findsOneWidget);
      expect(find.byIcon(Icons.language_rounded), findsNothing);

      appNavigatorKey.currentState!.popUntil((route) => route.isFirst);
      await settle(tester);
      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Sign in'));
      await settle(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byIcon(Icons.language_rounded), findsNothing);
      expect(api.calls, isEmpty);
    });

    testWidgets('Account has no language setting, and signing in sends '
        'nothing about a language to the account', (tester) async {
      await startApp(tester);
      await signIn(tester);
      await openTab(tester, 'Account');
      await showOnAccountTab(tester, find.text('Sign out'));

      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('Language'), findsNothing);
      expect(find.byIcon(Icons.language_rounded), findsNothing);
      expect(api.callsTo('PUT', '/api/auth/me'), isEmpty);
      expect(preferences.values, isEmpty);
    });
  });

  group('screen sizes and themes', () {
    testWidgets('a wide browser window shows a phone-width column', (
      tester,
    ) async {
      await startApp(tester, size: const Size(1440, 900));
      expect(tester.getSize(find.byType(WelcomeScreen)).width, 480);

      await signIn(tester);
      expect(tester.getSize(find.byType(ParentShell)).width, 480);
    });

    testWidgets('a small phone with large text: every tab fits', (
      tester,
    ) async {
      await startApp(tester, size: smallPhoneScreen, textScale: 1.3);
      await signIn(tester);
      for (final tab in ['Track', 'Payments', 'Alerts', 'Account', 'Home']) {
        await openTab(tester, tab);
        expect(tester.takeException(), isNull, reason: 'the $tab tab');
      }
    });

    testWidgets('the dark theme is used when it was chosen', (tester) async {
      preferences.values['theme'] = 'dark';
      await startApp(tester);
      await signIn(tester);

      final context = tester.element(find.byType(HomeTab));
      expect(Theme.of(context).brightness, Brightness.dark);
      for (final tab in ['Track', 'Payments', 'Alerts', 'Account']) {
        await openTab(tester, tab);
        expect(tester.takeException(), isNull, reason: 'the $tab tab');
      }
    });
  });
}
