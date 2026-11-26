/// Helpers for the contract tests in `test/live`, which call a REAL
/// backend with the app's own ApiClient and API classes.
///
/// They are skipped unless the environment variable NOVASYS_LIVE is 1:
///
///   $env:NOVASYS_LIVE = '1'; flutter test test/live      (PowerShell)
///   NOVASYS_LIVE=1 flutter test test/live                (bash)
///
/// The server address is http://localhost:8085 unless NOVASYS_API_BASE_URL
/// says otherwise.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/driver_profile.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/geo_point.dart';
import 'package:novasys_mobile/models/json.dart';
import 'package:novasys_mobile/models/school.dart';
import 'package:novasys_mobile/models/user.dart';
import 'package:novasys_mobile/services/api_client.dart';
import 'package:novasys_mobile/services/auth_api.dart';
import 'package:novasys_mobile/services/driver_profile_api.dart';

import 'contract.dart';

final bool live = Platform.environment['NOVASYS_LIVE'] == '1';

/// With NOVASYS_CAPTURE=1 the contract tests also save the answers to
/// their write requests into `test/fixtures`, so the unit tests parse what
/// the server really sends for a started trip, the directions to a stop,
/// a declined payment and so on.
final bool capturing = Platform.environment['NOVASYS_CAPTURE'] == '1';

final String baseUrl =
    Platform.environment['NOVASYS_API_BASE_URL'] ?? 'http://localhost:8085';

/// Why the live tests are skipped, or null when they run.
final String? skipUnlessLive = live
    ? null
    : 'Needs a running backend. Set NOVASYS_LIVE=1 to run it.';

ApiClient newClient() => ApiClient(baseUrl: () => baseUrl);

/// A phone number nobody has registered: `+94` and nine digits starting
/// with [prefix]. The demo accounts use other prefixes.
String randomPhone(String prefix) =>
    '+94$prefix${1000000 + Random().nextInt(8999999)}';

/// The school the live tests use: one from the demo data, which the demo
/// drivers serve. The server is shared and other people add schools while
/// these tests run, so "the first school in the list" is not a safe choice.
School demoSchool(List<School> schools) => schools.firstWhere(
      (school) => school.name == 'Royal College',
      orElse: () => schools.first,
    );

/// Signs in and returns a client that carries the token.
Future<(ApiClient, AuthSession)> signIn(String identifier, String password) {
  final client = newClient();
  return AuthApi(client).login(identifier, password).then((session) {
    client.setToken(session.token);
    return (client, session);
  });
}

/// The smallest real PDF. The server checks that the bytes of an upload
/// are what its content type says.
List<int> pdfBytes() => utf8.encode(
  '%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n'
  'trailer\n<< /Root 1 0 R >>\n%%EOF\n',
);

/// Registers a driver and takes the account all the way to "can take
/// students": documents uploaded and sent, approved by the administrator,
/// vehicle with [seats] seats and profile saved. The driver serves
/// [school] and starts 4 km south of it.
///
/// The approval is the one request the live tests make as an
/// administrator. The driver contract test walks through the same steps
/// one by one and checks each answer; this is the short way for a test
/// that only needs a driver to exist.
Future<(ApiClient, DriverProfile)> newVerifiedDriver({
  required School school,
  required int seats,
}) async {
  final phone = randomPhone('70');
  final client = newClient();
  final session = await AuthApi(client).register(
    RegisterInput(
      role: UserRole.driver,
      fullName: 'Live Test Driver',
      phone: phone,
      password: 'LiveTest123',
      licenseNo: 'B${phone.substring(5)}',
      nicNo: '19${phone.substring(5)}123',
      address: '1 Test Lane, Colombo 05',
    ),
  );
  client.setToken(session.token);

  final api = DriverProfileApi(client);
  for (final slot in await api.documents()) {
    if (!slot.required) continue;
    await api.uploadDocument(
      type: slot.docType!,
      fileName: 'document.pdf',
      bytes: pdfBytes(),
    );
  }
  final submitted = await api.submitDocuments();
  final (admin, _) = await signIn('admin@novasys.lk', 'Admin@123');
  await admin.post('/api/admin/drivers/${submitted.id}/approve');
  admin.close();

  await api.saveVehicle(
    VehicleInput(registrationNo: 'WP LT-${phone.substring(5)}', capacity: seats),
  );
  final near = school.location!;
  final profile = await api.saveProfile(
    DriverProfileInput(
      pricePerKm: 1200,
      schoolIds: [school.id],
      pickupAreas: 'Test Town',
      homeAddress: '1 Test Lane, Colombo 05',
      homePoint: GeoPoint(near.latitude - 0.036, near.longitude),
      bankName: 'Test Bank',
      bankAccountNo: '000111222333',
    ),
  );
  return (client, profile);
}

/// Matches the typed error the services throw for a refused request.
TypeMatcher<ApiException> apiError(ApiErrorKind kind, {int? status}) {
  var matcher = isA<ApiException>().having((e) => e.kind, 'kind', kind);
  if (status != null) {
    matcher = matcher.having((e) => e.statusCode, 'statusCode', status);
  }
  return matcher;
}

/// Fetches [path] and checks that the model keeps every field the server
/// sent (see test/support/contract.dart). [roundTrip] is
/// `(json) => Model.fromJson(json).toJson()`.
Future<void> expectNothingLost(
  ApiClient client,
  String path,
  JsonMap Function(JsonMap json) roundTrip, {
  Map<String, Object?>? query,
}) async {
  final sent = await client.get(path, query: query);
  expect(
    lostInAnswer(sent, roundTrip, path),
    isEmpty,
    reason: 'fields of GET $path the model did not keep',
  );
}

/// An HTTP client that remembers the body of the last answer, so a test
/// can check the raw JSON behind the model an API class returned.
class RecordingClient extends http.BaseClient {
  final http.Client _inner = http.Client();

  /// The text of the newest answer.
  String lastBody = '';
  int lastStatus = 0;

  /// The newest answer decoded, or null when it had no JSON body.
  Object? get lastJson {
    if (lastBody.isEmpty) return null;
    try {
      return jsonDecode(lastBody);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    final bytes = await response.stream.toBytes();
    lastBody = utf8.decode(bytes, allowMalformed: true);
    lastStatus = response.statusCode;
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      contentLength: bytes.length,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  /// Checks that [roundTrip] keeps every field of the newest answer.
  void expectNothingLost(
    String what,
    JsonMap Function(JsonMap json) roundTrip,
  ) {
    expect(
      lostInAnswer(lastJson, roundTrip, what),
      isEmpty,
      reason: 'fields of $what the model did not keep',
    );
  }

  /// Saves the newest answer as `test/fixtures/<name>.json` when
  /// [capturing]. Sign-in tokens are replaced by a dummy.
  void save(String name) {
    if (!capturing) return;
    final text = lastBody.replaceAll(
      RegExp(r'"token"\s*:\s*"[^"]+"'),
      '"token":"FIXTURE.TOKEN"',
    );
    File('test/fixtures/$name.json').writeAsStringSync(text);
  }

  @override
  void close() => _inner.close();
}
