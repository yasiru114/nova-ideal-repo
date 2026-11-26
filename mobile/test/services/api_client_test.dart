import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/services/api_client.dart';
import 'package:novasys_mobile/services/auth_api.dart';
import 'package:novasys_mobile/services/common_api.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

/// Runs [body] and returns the [ApiException] it throws.
Future<ApiException> failureOf(Future<Object?> Function() body) async {
  try {
    await body();
  } on ApiException catch (e) {
    return e;
  }
  fail('Expected an ApiException');
}

void main() {
  group('requests', () {
    test('the bearer token is sent once it has been set', () async {
      final api = FakeApi()..reply('GET', '/api/auth/me', {'id': 1});
      await api.client.get('/api/auth/me');
      expect(api.calls.single.authorization, isNull);

      api.client.setToken('abc.def');
      await api.client.get('/api/auth/me');
      expect(api.calls.last.authorization, 'Bearer abc.def');
      expect(api.client.hasToken, isTrue);
    });

    test('sign-in never carries an old token', () async {
      final api = FakeApi()..fixture('POST', '/api/auth/login', 'login');
      api.client.setToken('old.token');
      await AuthApi(api.client).login(' +94771234567 ', 'Parent@123');
      final call = api.calls.single;
      expect(call.authorization, isNull);
      expect(call.json, {
        'identifier': '+94771234567',
        'password': 'Parent@123',
      });
    });

    test('query values that are null are left out', () async {
      final api = FakeApi()..reply('GET', '/api/parent/drivers', []);
      await api.client.get(
        '/api/parent/drivers',
        query: {'studentId': 5, 'sort': 'NEAREST', 'unused': null},
      );
      expect(api.calls.single.query, {'studentId': '5', 'sort': 'NEAREST'});
    });

    test('the server address is read again for every request', () async {
      final seen = <String>[];
      var address = 'http://first.test/';
      final client = ApiClient(
        baseUrl: () => address,
        httpClient: MockClient((request) async {
          seen.add(request.url.toString());
          return http.Response('{}', 200);
        }),
      );
      await client.get('/api/health');
      address = 'https://second.test';
      await client.get('/api/health');
      expect(seen, [
        'http://first.test/api/health',
        'https://second.test/api/health',
      ]);
    });

    test('an empty answer is null, not an error', () async {
      final api = FakeApi()..reply('PUT', '/api/notifications/3/read', null);
      expect(await api.client.put('/api/notifications/3/read'), isNull);
    });

    test('the health check understands the server answer', () async {
      final api = FakeApi()..reply('GET', '/api/health', {'status': 'UP'});
      expect(await CommonApi(api.client).isHealthy(), isTrue);
    });
  });

  group('failures become one typed error', () {
    test('no reply at all is "no connection"', () async {
      final api = FakeApi()..offline('GET', '/api/settings');
      final error = await failureOf(() => api.client.get('/api/settings'));
      expect(error.kind, ApiErrorKind.noConnection);
      expect(error.isConnectivity, isTrue);
      expect(error.statusCode, isNull);
    });

    test('a reply that takes too long is "timeout"', () async {
      final client = ApiClient(
        baseUrl: () => FakeApi.baseUrl,
        httpClient: MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 20),
      );
      final error = await failureOf(() => client.get('/api/settings'));
      expect(error.kind, ApiErrorKind.timeout);
      expect(error.isConnectivity, isTrue);
    });

    test(
      'an error status carries the server message and field errors',
      () async {
        final api = FakeApi()
          ..reply(
            'POST',
            '/api/auth/register',
            fixture('error_validation'),
            status: 400,
          );
        final error = await failureOf(
          () => api.client.post('/api/auth/register', body: {}),
        );
        expect(error.kind, ApiErrorKind.badRequest);
        expect(error.message, 'Please correct the highlighted fields');
        expect(error.fieldErrors['phone'], 'Enter a valid mobile number');
      },
    );

    test('each status has its own kind', () async {
      final expected = {
        403: ApiErrorKind.forbidden,
        404: ApiErrorKind.notFound,
        409: ApiErrorKind.conflict,
        413: ApiErrorKind.tooLarge,
        429: ApiErrorKind.tooManyRequests,
        500: ApiErrorKind.server,
      };
      for (final entry in expected.entries) {
        final api = FakeApi()..fail('GET', '/x', entry.key, 'Message');
        final error = await failureOf(() => api.client.get('/x'));
        expect(error.kind, entry.value, reason: 'status ${entry.key}');
        expect(error.message, 'Message');
      }
    });

    test('an error page that is not JSON still gives a typed error', () async {
      final client = ApiClient(
        baseUrl: () => FakeApi.baseUrl,
        httpClient: MockClient(
          (_) async => http.Response('<html>Bad gateway</html>', 502),
        ),
      );
      final error = await failureOf(() => client.get('/x'));
      expect(error.kind, ApiErrorKind.server);
      expect(error.message, isNull);
    });

    test('a 200 answer that is not JSON is reported, not thrown raw', () async {
      final client = ApiClient(
        baseUrl: () => FakeApi.baseUrl,
        httpClient: MockClient((_) async => http.Response('not json', 200)),
      );
      final error = await failureOf(() => client.get('/x'));
      expect(error.kind, ApiErrorKind.unexpected);
    });
  });

  group('session expiry', () {
    test('a 401 on a signed-in request is reported exactly once', () async {
      final api = FakeApi()..fail('GET', '/api/*', 401, 'Unauthorized');
      var expired = 0;
      api.client
        ..setToken('token')
        ..onSessionExpired = () => expired++;

      // Several screens load at the same time and all get a 401.
      final errors = await Future.wait([
        failureOf(() => api.client.get('/api/a')),
        failureOf(() => api.client.get('/api/b')),
        failureOf(() => api.client.get('/api/c')),
      ]);
      expect(errors.every((e) => e.kind == ApiErrorKind.unauthorized), isTrue);
      expect(expired, 1);
    });

    test('a wrong password at sign-in is not an expired session', () async {
      final api = FakeApi()
        ..fail('POST', '/api/auth/login', 401, 'Incorrect password');
      var expired = 0;
      api.client
        ..setToken('token')
        ..onSessionExpired = () => expired++;
      final error = await failureOf(
        () => AuthApi(api.client).login('+94771234567', 'wrong'),
      );
      expect(error.kind, ApiErrorKind.unauthorized);
      expect(expired, 0);
    });

    test('a 401 without a token is not an expired session', () async {
      final api = FakeApi()..fail('GET', '/api/a', 401, 'Unauthorized');
      var expired = 0;
      api.client.onSessionExpired = () => expired++;
      await failureOf(() => api.client.get('/api/a'));
      expect(expired, 0);
    });

    test('a new sign-in can expire again', () async {
      final api = FakeApi()..fail('GET', '/api/a', 401, 'Unauthorized');
      var expired = 0;
      api.client
        ..setToken('first')
        ..onSessionExpired = () => expired++;
      await failureOf(() => api.client.get('/api/a'));
      api.client.setToken('second');
      await failureOf(() => api.client.get('/api/a'));
      expect(expired, 2);
    });
  });

  group('reachability (drives the offline banner)', () {
    test(
      'false when the server cannot be reached, true when it answers',
      () async {
        final api = FakeApi()
          ..offline('GET', '/api/down')
          ..reply('GET', '/api/up', {})
          ..fail('GET', '/api/error', 500, 'Broken');
        final seen = <bool>[];
        api.client.onReachabilityChanged = seen.add;

        await failureOf(() => api.client.get('/api/down'));
        await api.client.get('/api/up');
        // A server error is still an answer: the server is reachable.
        await failureOf(() => api.client.get('/api/error'));
        expect(seen, [false, true, true]);
      },
    );
  });

  group('files', () {
    test('upload sends multipart form data with the token', () async {
      late http.Request received;
      final client = ApiClient(
        baseUrl: () => FakeApi.baseUrl,
        httpClient: MockClient((request) async {
          received = request;
          return http.Response(jsonEncode({'id': 9}), 200);
        }),
      )..setToken('token');

      final answer = await client.upload(
        '/api/driver/documents',
        fileName: 'licence.jpg',
        bytes: [1, 2, 3, 4],
        contentType: 'image/jpeg',
        fields: {'type': 'LICENSE'},
      );
      expect(answer, {'id': 9});
      expect(received.method, 'POST');
      expect(received.headers['Authorization'], 'Bearer token');
      expect(
        received.headers['content-type'],
        startsWith('multipart/form-data'),
      );
      final body = latin1.decode(received.bodyBytes);
      expect(body, contains('name="type"'));
      expect(body, contains('filename="licence.jpg"'));
      expect(body, contains('image/jpeg'));
    });

    test('download returns the raw bytes', () async {
      final client = ApiClient(
        baseUrl: () => FakeApi.baseUrl,
        httpClient: MockClient(
          (_) async => http.Response.bytes(
            [37, 80, 68, 70],
            200,
            headers: {'content-type': 'application/pdf'},
          ),
        ),
      );
      final file = await client.download('/api/files/1');
      expect(file.bytes, [37, 80, 68, 70]);
      expect(file.contentType, 'application/pdf');
    });

    test('a failed download is a typed error', () async {
      final api = FakeApi()..fail('GET', '/api/files/1', 404, 'No such file');
      final error = await failureOf(() => api.client.download('/api/files/1'));
      expect(error.kind, ApiErrorKind.notFound);
      expect(error.message, 'No such file');
    });
  });
}
