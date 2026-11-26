import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/auth_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/user.dart';
import 'package:novasys_mobile/services/auth_api.dart';
import 'package:novasys_mobile/services/token_storage.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';

void main() {
  late FakeApi api;
  late FakeRealtime realtime;
  late MemoryTokenStorage tokens;
  late AuthController auth;

  AuthController build({String? savedToken}) {
    tokens = MemoryTokenStorage(savedToken);
    return AuthController(
      api: AuthApi(api.client),
      client: api.client,
      tokens: tokens,
      realtime: realtime,
    );
  }

  setUp(() {
    api = FakeApi();
    realtime = FakeRealtime();
    auth = build();
  });

  group('app start', () {
    test('no saved token: signed out without asking the server', () async {
      expect(auth.status, AuthStatus.restoring);
      await auth.restore();
      expect(auth.status, AuthStatus.signedOut);
      expect(api.calls, isEmpty);
    });

    test('a valid saved token signs the user straight in', () async {
      api.fixture('GET', '/api/auth/me', 'me');
      auth = build(savedToken: 'saved.token');
      await auth.restore();

      expect(auth.status, AuthStatus.signedIn);
      expect(auth.isSignedIn, isTrue);
      expect(auth.user?.fullName, 'Nadeesha Perera');
      expect(auth.user?.role, UserRole.parent);
      expect(auth.sessionId, 1);
      expect(api.calls.single.authorization, 'Bearer saved.token');
      expect(realtime.connectedToken, 'saved.token');
    });

    test(
      'an expired saved token ends in "signed out, session expired"',
      () async {
        api.fail('GET', '/api/auth/me', 401, 'Unauthorized');
        auth = build(savedToken: 'old.token');
        await auth.restore();
        await pumpEventQueue();

        expect(auth.status, AuthStatus.signedOut);
        expect(auth.sessionExpired, isTrue);
        expect(tokens.token, isNull);
        expect(api.client.hasToken, isFalse);
      },
    );

    test(
      'server unreachable: the session is kept and can be retried',
      () async {
        api.offline('GET', '/api/auth/me');
        auth = build(savedToken: 'saved.token');
        await auth.restore();

        expect(auth.status, AuthStatus.restoreFailed);
        expect(auth.error?.kind, ApiErrorKind.noConnection);
        expect(tokens.token, 'saved.token', reason: 'the token must survive');

        api.fixture('GET', '/api/auth/me', 'me');
        await auth.restore();
        expect(auth.status, AuthStatus.signedIn);
        expect(auth.error, isNull);
      },
    );
  });

  group('sign in', () {
    setUp(() => auth.restore());

    test('success saves the token and opens the session', () async {
      api.fixture('POST', '/api/auth/login', 'login');
      final states = <bool>[];
      auth.addListener(() => states.add(auth.busy));

      final result = await auth.signIn('+94771234567', 'Parent@123');

      expect(result.ok, isTrue);
      expect(result.value?.role, UserRole.parent);
      expect(auth.status, AuthStatus.signedIn);
      expect(auth.sessionId, 1);
      expect(tokens.token, 'FIXTURE.TOKEN');
      expect(api.client.hasToken, isTrue);
      expect(realtime.connectedToken, 'FIXTURE.TOKEN');
      // Busy while the request runs, so the button is disabled.
      expect(states.first, isTrue);
      expect(states.last, isFalse);
    });

    test(
      'wrong password: the server message, and nobody is signed in',
      () async {
        api.reply(
          'POST',
          '/api/auth/login',
          fixture('error_unauthorized'),
          status: 401,
        );
        final result = await auth.signIn('+94771234567', 'wrong');

        expect(result.ok, isFalse);
        expect(result.error?.kind, ApiErrorKind.unauthorized);
        expect(
          result.error?.message,
          'Incorrect mobile number, email or password',
        );
        expect(auth.status, AuthStatus.signedOut);
        expect(auth.sessionExpired, isFalse);
        expect(tokens.token, isNull);
      },
    );

    test('a disabled account is "forbidden"', () async {
      api.fail('POST', '/api/auth/login', 403, 'This account is disabled.');
      final result = await auth.signIn('+94771234567', 'Parent@123');
      expect(result.error?.kind, ApiErrorKind.forbidden);
      expect(result.error?.message, 'This account is disabled.');
    });

    test('too many attempts is its own kind', () async {
      api.fail(
        'POST',
        '/api/auth/login',
        429,
        'Too many failed attempts. Try again in 15 minutes.',
      );
      final result = await auth.signIn('+94771234567', 'wrong');
      expect(result.error?.kind, ApiErrorKind.tooManyRequests);
      expect(result.error?.message, contains('15 minutes'));
    });

    test('no connection', () async {
      api.offline('POST', '/api/auth/login');
      final result = await auth.signIn('+94771234567', 'Parent@123');
      expect(result.error?.kind, ApiErrorKind.noConnection);
      expect(auth.status, AuthStatus.signedOut);
    });
  });

  group('registration', () {
    setUp(() => auth.restore());

    test('a driver sends the licence and NIC numbers', () async {
      api.reply('POST', '/api/auth/register', {
        'token': 'new.token',
        'user': {
          'id': 30,
          'fullName': 'New Driver',
          'role': 'DRIVER',
          'driverId': 9,
          'verificationStatus': 'PENDING_DOCUMENTS',
        },
      });
      final result = await auth.register(
        const RegisterInput(
          role: UserRole.driver,
          fullName: 'New Driver',
          phone: '+94710000001',
          password: 'Driver@123',
          licenseNo: 'B1234567',
          nicNo: '901234567V',
        ),
      );
      expect(result.ok, isTrue);
      expect(auth.user?.role, UserRole.driver);
      expect(
        auth.user?.verificationStatus,
        VerificationStatus.pendingDocuments,
      );
      expect(api.calls.single.json, {
        'role': 'DRIVER',
        'fullName': 'New Driver',
        'phone': '+94710000001',
        'password': 'Driver@123',
        'licenseNo': 'B1234567',
        'nicNo': '901234567V',
      });
      expect(tokens.token, 'new.token');
    });

    test('field errors come back for the form to show', () async {
      api.reply(
        'POST',
        '/api/auth/register',
        fixture('error_validation'),
        status: 400,
      );
      final result = await auth.register(
        const RegisterInput(
          role: UserRole.parent,
          fullName: '',
          phone: 'x',
          password: 'short',
        ),
      );
      expect(result.error?.fieldErrors.keys, {'fullName', 'password', 'phone'});
      expect(auth.status, AuthStatus.signedOut);
    });

    test('a phone number that is already registered', () async {
      api.fail(
        'POST',
        '/api/auth/register',
        409,
        'This mobile number is already registered.',
      );
      final result = await auth.register(
        const RegisterInput(
          role: UserRole.parent,
          fullName: 'Someone',
          phone: '+94771234567',
          password: 'Parent@123',
        ),
      );
      expect(result.error?.kind, ApiErrorKind.conflict);
    });
  });

  group('during a session', () {
    setUp(() async {
      api
        ..fixture('POST', '/api/auth/login', 'login')
        ..fixture('GET', '/api/auth/me', 'me');
      await auth.restore();
      await auth.signIn('+94771234567', 'Parent@123');
    });

    test('sign out forgets the token everywhere', () async {
      await auth.signOut();
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.user, isNull);
      expect(auth.sessionId, 2);
      expect(auth.sessionExpired, isFalse);
      expect(tokens.token, isNull);
      expect(api.client.hasToken, isFalse);
      expect(realtime.connectedToken, isNull);
    });

    test('a 401 from any request ends the session once', () async {
      api.fail('GET', '/api/parent/*', 401, 'Unauthorized');
      var notified = 0;
      auth.addListener(() => notified++);

      // Three screens ask at the same moment.
      await Future.wait([
        for (final path in ['students', 'invoices', 'requests'])
          api.client
              .get('/api/parent/$path')
              .then<void>((_) {}, onError: (Object _) {}),
      ]);
      await pumpEventQueue();

      expect(auth.status, AuthStatus.signedOut);
      expect(auth.sessionExpired, isTrue);
      expect(auth.sessionId, 2);
      expect(tokens.token, isNull);
      expect(realtime.connectedToken, isNull);
      expect(notified, 1, reason: 'one notification, so one dialog');

      auth.acknowledgeSessionExpired();
      expect(auth.sessionExpired, isFalse);
    });

    test(
      'editing the profile sends the name, email and address, nothing '
      'else, and updates the user',
      () async {
        api.reply('PUT', '/api/auth/me', {
          ...fixtureMap('me'),
          'fullName': 'Nadeesha P. Perera',
          'address': '7 New Road, Kotte',
        });
        final result = await auth.updateProfile(
          fullName: 'Nadeesha P. Perera',
          email: 'nadeesha.p@example.com',
          address: '7 New Road, Kotte',
        );
        expect(result.ok, isTrue);
        expect(auth.user?.fullName, 'Nadeesha P. Perera');
        expect(api.callsTo('PUT', '/api/auth/me').single.json, {
          'fullName': 'Nadeesha P. Perera',
          'email': 'nadeesha.p@example.com',
          'address': '7 New Road, Kotte',
        });
      },
    );

    test(
      'changing the password shows the server\'s reason on failure',
      () async {
        api.fail(
          'PUT',
          '/api/auth/password',
          400,
          'Your current password is incorrect',
        );
        final failed = await auth.changePassword(
          currentPassword: 'wrong',
          newPassword: 'Parent@456',
        );
        expect(failed.error?.message, 'Your current password is incorrect');
        // Nothing changed: the old sign-in is still the one in use.
        expect(tokens.token, 'FIXTURE.TOKEN');
        expect(realtime.connectedToken, 'FIXTURE.TOKEN');
        expect(auth.status, AuthStatus.signedIn);
      },
    );

    // The server ends every session when the password changes and answers
    // with a new token in the shape of a sign-in. The body below is the
    // captured sign-in answer with another token (the live contract test
    // checks the real answer with an account it registers itself).
    test('changing the password keeps the user signed in with the NEW '
        'token: saved, sent with requests and used by the socket', () async {
      api.reply('PUT', '/api/auth/password', {
        ...fixtureMap('login'),
        'token': 'NEW.TOKEN',
      });
      final sessionBefore = auth.sessionId;

      final result = await auth.changePassword(
        currentPassword: 'Parent@123',
        newPassword: 'Parent@456',
      );

      expect(result.ok, isTrue);
      expect(api.callsTo('PUT', '/api/auth/password').single.json, {
        'currentPassword': 'Parent@123',
        'newPassword': 'Parent@456',
      });
      // The request itself was still made with the old token.
      expect(
        api.callsTo('PUT', '/api/auth/password').single.authorization,
        'Bearer FIXTURE.TOKEN',
      );
      expect(tokens.token, 'NEW.TOKEN');
      expect(realtime.connectedToken, 'NEW.TOKEN');
      expect(auth.status, AuthStatus.signedIn);
      expect(auth.user?.fullName, 'Nadeesha Perera');
      // The same person is signed in, so their screens are kept.
      expect(auth.sessionId, sessionBefore);

      // The next request carries the new token.
      api.fixture('GET', '/api/auth/me', 'me');
      await auth.refreshUser();
      expect(api.calls.last.authorization, 'Bearer NEW.TOKEN');
    });

    test('a password change answered without a token is reported, not '
        'silently accepted', () async {
      api.reply('PUT', '/api/auth/password', null);
      final result = await auth.changePassword(
        currentPassword: 'Parent@123',
        newPassword: 'Parent@456',
      );
      expect(result.ok, isFalse);
      expect(result.error?.message, contains('Sign in again'));
      // The old token is not thrown away for nothing.
      expect(tokens.token, 'FIXTURE.TOKEN');
    });

    test('refreshing the account picks up a changed status', () async {
      api.reply('GET', '/api/auth/me', {
        ...fixtureMap('me'),
        'fullName': 'Changed Name',
      });
      await auth.refreshUser();
      expect(auth.user?.fullName, 'Changed Name');
    });
  });
}
