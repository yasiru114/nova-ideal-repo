import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/errors/error_messages.dart';
import 'package:novasys_mobile/core/utils/validators.dart';

void main() {
  group('form validators (the same rules as the backend)', () {
    test('mobile number', () {
      expect(Validators.phone('+94771234567'), isNull);
      expect(Validators.phone('077 123 4567'), isNull);
      expect(Validators.phone(''), 'Enter your mobile number');
      expect(Validators.phone('12345'), 'Enter a valid mobile number');
      expect(Validators.phone('+94 77 abc'), 'Enter a valid mobile number');
      expect(Validators.phone('', optional: true), isNull);
    });

    test('email is optional unless asked for', () {
      expect(Validators.email(''), isNull);
      expect(Validators.email('a@b.lk'), isNull);
      expect(Validators.email('a@b'), 'Enter a valid email address');
      expect(Validators.email('', optional: false), 'Enter your email address');
    });

    test('password: 8 to 72 characters with a letter and a number', () {
      expect(Validators.password('Parent@123'), isNull);
      expect(Validators.password(''), 'Enter a password');
      expect(
        Validators.password('abc12'),
        'Password must be 8 to 72 characters',
      );
      expect(
        Validators.password('abcdefgh'),
        'Password must contain at least one letter and one number',
      );
      expect(
        Validators.password('12345678'),
        'Password must contain at least one letter and one number',
      );
      expect(
        Validators.password('a1' * 37),
        'Password must be 8 to 72 characters',
      );
    });

    test('password confirmation', () {
      expect(Validators.confirmPassword('Parent@123', 'Parent@123'), isNull);
      expect(
        Validators.confirmPassword('Parent@124', 'Parent@123'),
        'The two passwords do not match',
      );
      expect(
        Validators.confirmPassword('', 'Parent@123'),
        'Enter the password again',
      );
    });

    test('sign-in identifier is a phone number or an email', () {
      expect(Validators.identifier('+94771234567'), isNull);
      expect(Validators.identifier('admin@novasys.lk'), isNull);
      expect(Validators.identifier(''), 'Enter your mobile number or email');
      expect(Validators.identifier('nadeesha@'), 'Enter a valid email address');
      expect(Validators.identifier('hello'), 'Enter a valid mobile number');
    });
  });

  group('server address', () {
    test('default depends on the platform unless --dart-define is given', () {
      expect(
        AppConfig.defaultBaseUrl(onAndroid: true, defined: ''),
        'http://10.0.2.2:8085',
      );
      expect(
        AppConfig.defaultBaseUrl(onAndroid: false, defined: ''),
        'http://localhost:8085',
      );
      expect(
        AppConfig.defaultBaseUrl(
          onAndroid: true,
          defined: 'https://api.novasys.lk/',
        ),
        'https://api.novasys.lk',
      );
    });

    test('only http and https addresses are accepted', () {
      expect(AppConfig.validateServerUrl('http://192.168.1.20:8085'), isNull);
      expect(AppConfig.validateServerUrl('https://api.novasys.lk'), isNull);
      expect(AppConfig.validateServerUrl(''), 'Enter the server address');
      expect(AppConfig.validateServerUrl('192.168.1.20:8085'), isNotNull);
      expect(
        AppConfig.validateServerUrl('ftp://example.com'),
        'The address must start with http:// or https://',
      );
      expect(AppConfig.validateServerUrl('javascript:alert(1)'), isNotNull);
    });

    test('the socket address follows the server address', () {
      expect(
        AppConfig.webSocketUrl('http://10.0.2.2:8085/'),
        'ws://10.0.2.2:8085/ws',
      );
      expect(
        AppConfig.webSocketUrl('https://api.novasys.lk'),
        'wss://api.novasys.lk/ws',
      );
    });
  });

  group('error wording', () {
    test('connection problems use the app\'s own plain words', () {
      const offline = ApiException.noConnection();
      expect(ErrorMessages.title(offline), 'No connection');
      expect(ErrorMessages.message(offline), contains('Wi-Fi'));

      const slow = ApiException.timeout();
      expect(ErrorMessages.title(slow), 'This is taking too long');
      expect(ErrorMessages.message(slow), contains('did not answer in time'));
    });

    test('otherwise the server\'s own message is shown', () {
      final error = ApiException.fromResponse(409, {
        'message': 'Remove the driver before deleting this child.',
      });
      expect(
        ErrorMessages.message(error),
        'Remove the driver before deleting this child.',
      );
    });

    test('every kind has a fallback sentence', () {
      for (final kind in ApiErrorKind.values) {
        final error = ApiException(kind: kind);
        expect(ErrorMessages.title(error), isNotEmpty);
        expect(ErrorMessages.message(error), isNotEmpty);
      }
    });

    test('status codes map to kinds', () {
      expect(ApiException.kindForStatus(400), ApiErrorKind.badRequest);
      expect(ApiException.kindForStatus(401), ApiErrorKind.unauthorized);
      expect(ApiException.kindForStatus(403), ApiErrorKind.forbidden);
      expect(ApiException.kindForStatus(404), ApiErrorKind.notFound);
      expect(ApiException.kindForStatus(409), ApiErrorKind.conflict);
      expect(ApiException.kindForStatus(413), ApiErrorKind.tooLarge);
      expect(ApiException.kindForStatus(429), ApiErrorKind.tooManyRequests);
      expect(ApiException.kindForStatus(500), ApiErrorKind.server);
      expect(ApiException.kindForStatus(503), ApiErrorKind.server);
      expect(ApiException.kindForStatus(418), ApiErrorKind.unexpected);
    });
  });
}
