import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/controllers/auth_controller.dart';
import 'package:novasys_mobile/providers.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/auth/sign_in_screen.dart';
import 'package:novasys_mobile/views/common/status_chip.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fixtures.dart';

const loginPath = '/api/auth/login';

void main() {
  late FakeApi api;
  late MemoryTokenStorage tokens;

  setUpAll(loadAppFont);

  setUp(() {
    api = FakeApi();
    tokens = MemoryTokenStorage();
  });

  Future<void> openSignIn(WidgetTester tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      inApp(
        const SignInScreen(),
        providers: appProviders(fakeOverrides(api, tokens: tokens)),
      ),
    );
  }

  final identifierField = find.byType(TextFormField).at(0);
  final passwordField = find.byType(TextFormField).at(1);
  final signInButton = find.byType(FilledButton);

  Future<void> submit(
    WidgetTester tester, {
    String identifier = '+94771234567',
    String password = 'Parent@123',
  }) async {
    await tester.enterText(identifierField, identifier);
    await tester.enterText(passwordField, password);
    await tapVisible(tester, signInButton);
    // One frame for the request and its answer, one to draw the result.
    await tester.pump();
    await tester.pump();
  }

  AuthController auth(WidgetTester tester) =>
      tester.element(find.byType(SignInScreen)).read<AuthController>();

  InfoBanner banner(WidgetTester tester) =>
      tester.widget<InfoBanner>(find.byType(InfoBanner));

  group('validation on the device', () {
    testWidgets('an empty form says what is missing and sends nothing', (
      tester,
    ) async {
      await openSignIn(tester);

      await tester.tap(signInButton);
      await tester.pump();

      expect(find.text('Enter your mobile number or email'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('only the password is missing', (tester) async {
      await openSignIn(tester);

      await tester.enterText(identifierField, '+94771234567');
      await tester.tap(signInButton);
      await tester.pump();

      expect(find.text('Enter your mobile number or email'), findsNothing);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('a badly written email is caught', (tester) async {
      await openSignIn(tester);
      await submit(tester, identifier: 'nadeesha@');
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('a badly written mobile number is caught', (tester) async {
      await openSignIn(tester);
      await submit(tester, identifier: '0771');
      expect(find.text('Enter a valid mobile number'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('the messages disappear once the form is filled in', (
      tester,
    ) async {
      api.fixture('POST', loginPath, 'login');
      await openSignIn(tester);
      await tester.tap(signInButton);
      await tester.pump();
      expect(find.text('Enter your password'), findsOneWidget);

      await submit(tester);

      expect(find.text('Enter your password'), findsNothing);
      expect(find.text('Enter your mobile number or email'), findsNothing);
      expect(api.calls, hasLength(1));
    });
  });

  group('signing in', () {
    testWidgets('sends the trimmed details and starts the session', (
      tester,
    ) async {
      api.fixture('POST', loginPath, 'login');
      await openSignIn(tester);

      await submit(tester, identifier: '  +94771234567 ');

      expect(api.calls.single.json, {
        'identifier': '+94771234567',
        'password': 'Parent@123',
      });
      // Signing in must not send a token left over from before.
      expect(api.calls.single.authorization, isNull);
      expect(auth(tester).isSignedIn, isTrue);
      expect(auth(tester).user?.fullName, 'Nadeesha Perera');
      expect(tokens.token, 'FIXTURE.TOKEN');
      expect(find.byType(InfoBanner), findsNothing);
    });

    testWidgets('an email address works as well', (tester) async {
      api.fixture('POST', loginPath, 'login');
      await openSignIn(tester);
      await submit(tester, identifier: 'nadeesha.p@example.com');
      expect(api.calls.single.json['identifier'], 'nadeesha.p@example.com');
      expect(auth(tester).isSignedIn, isTrue);
    });

    testWidgets('while the request runs the button is busy and cannot be '
        'pressed twice', (tester) async {
      api.fixture('POST', loginPath, 'login');
      final answer = api.hold('POST', loginPath);
      await openSignIn(tester);

      await submit(tester);

      expect(
        find.descendant(
          of: signInButton,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(signInButton).onPressed, isNull);

      await tester.tap(signInButton);
      await tester.pump();
      expect(api.calls, hasLength(1));

      answer.complete();
      await tester.pump();
      await tester.pump();
      expect(auth(tester).isSignedIn, isTrue);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('when the server refuses', () {
    testWidgets('wrong password (401): "Sign-in failed" with the server\'s '
        'words, and the form stays filled in', (tester) async {
      // The real answer of the backend to a wrong password.
      api.reply('POST', loginPath, fixture('error_unauthorized'), status: 401);
      await openSignIn(tester);

      await submit(tester, password: 'wrong-password1');

      expect(banner(tester).title, 'Sign-in failed');
      expect(
        banner(tester).message,
        'Incorrect mobile number, email or password',
      );
      expect(banner(tester).tone, StatusTone.danger);
      expect(auth(tester).isSignedIn, isFalse);
      // A wrong password at sign-in is not an "expired session".
      expect(auth(tester).sessionExpired, isFalse);
      expect(tokens.token, isNull);
      expect(find.text('+94771234567'), findsOneWidget);
    });

    testWidgets('a 401 without a message still explains itself', (
      tester,
    ) async {
      api.reply('POST', loginPath, null, status: 401);
      await openSignIn(tester);
      await submit(tester);
      expect(banner(tester).title, 'Sign-in failed');
      expect(
        banner(tester).message,
        'Incorrect mobile number, email or password',
      );
    });

    testWidgets('disabled account (403) has its own heading', (tester) async {
      api.fail(
        'POST',
        loginPath,
        403,
        'This account has been disabled. Contact NovaSys support.',
      );
      await openSignIn(tester);

      await submit(tester);

      expect(banner(tester).title, 'This account is disabled');
      expect(
        banner(tester).message,
        'This account has been disabled. Contact NovaSys support.',
      );
      expect(find.text('Sign-in failed'), findsNothing);
    });

    testWidgets('too many attempts (429) has its own heading', (tester) async {
      api.fail(
        'POST',
        loginPath,
        429,
        'Too many failed sign-in attempts. Try again in 15 minutes.',
      );
      await openSignIn(tester);

      await submit(tester);

      expect(banner(tester).title, 'Too many attempts');
      expect(
        banner(tester).message,
        'Too many failed sign-in attempts. Try again in 15 minutes.',
      );
      expect(banner(tester).tone, StatusTone.warning);
    });

    testWidgets('no connection is not blamed on the password', (tester) async {
      api.offline('POST', loginPath);
      await openSignIn(tester);

      await submit(tester);

      expect(banner(tester).title, 'No connection');
      expect(
        banner(tester).message,
        'We could not reach NovaSys. Check your mobile data or Wi-Fi and '
        'try again.',
      );
      expect(find.text('Sign-in failed'), findsNothing);
    });

    testWidgets('a server problem (500) shows the server\'s message', (
      tester,
    ) async {
      api.fail('POST', loginPath, 500, 'The database is restarting.');
      await openSignIn(tester);
      await submit(tester);
      expect(banner(tester).title, isNull);
      expect(banner(tester).message, 'The database is restarting.');
    });

    testWidgets('a message for one field is shown under that field and goes '
        'away when the field is corrected', (tester) async {
      api.fail(
        'POST',
        loginPath,
        400,
        'Please correct the highlighted fields',
        fieldErrors: {'identifier': 'This number is not registered'},
      );
      await openSignIn(tester);

      await submit(tester);
      expect(find.text('This number is not registered'), findsOneWidget);
      expect(banner(tester).message, 'Please correct the highlighted fields');

      await tester.enterText(identifierField, '+94771234568');
      await tester.pump();
      expect(find.text('This number is not registered'), findsNothing);
    });

    testWidgets('the error goes away when the next attempt succeeds', (
      tester,
    ) async {
      api.reply('POST', loginPath, fixture('error_unauthorized'), status: 401);
      await openSignIn(tester);
      await submit(tester, password: 'wrong-password1');
      expect(find.byType(InfoBanner), findsOneWidget);

      api.fixture('POST', loginPath, 'login');
      await submit(tester);

      expect(find.byType(InfoBanner), findsNothing);
      expect(auth(tester).isSignedIn, isTrue);
    });
  });

  group('layout', () {
    testWidgets('fits a small phone with large text, the error included', (
      tester,
    ) async {
      usePhone(tester, size: smallPhoneScreen, textScale: 1.3);
      api.reply('POST', loginPath, fixture('error_unauthorized'), status: 401);
      await tester.pumpWidget(
        inApp(
          const SignInScreen(),
          providers: appProviders(fakeOverrides(api)),
        ),
      );
      await submit(tester, password: 'wrong-password1');
      expect(find.byType(InfoBanner), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
