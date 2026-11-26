import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novasys_mobile/services/api_client.dart';

import 'fixtures.dart' as files;

/// One request the app sent to the [FakeApi].
class RecordedCall {
  RecordedCall({
    required this.method,
    required this.path,
    required this.query,
    required this.body,
    required this.authorization,
    this.contentType,
    this.text = '',
  });

  final String method;
  final String path;
  final Map<String, String> query;

  /// The decoded JSON body, or null.
  final Object? body;
  final String? authorization;

  /// The `Content-Type` header: `multipart/form-data; ...` for an upload.
  final String? contentType;

  /// The body as it was sent. For a file upload this is the form with its
  /// fields and the file, which a test can search for a name.
  final String text;

  Map<String, dynamic> get json => (body as Map).cast<String, dynamic>();

  @override
  String toString() => '$method $path';
}

/// What the fake server answers.
class FakeReply {
  const FakeReply(this.status, [this.body]);

  const FakeReply.ok([Object? body]) : this(200, body);

  /// An error in the backend's format.
  FakeReply.error(
    int status,
    String message, {
    Map<String, String> fieldErrors = const {},
  }) : this(status, {
         'status': status,
         'message': message,
         if (fieldErrors.isNotEmpty) 'fieldErrors': fieldErrors,
       });

  final int status;
  final Object? body;
}

typedef FakeHandler = FutureOr<FakeReply> Function(RecordedCall call);

class _Route {
  _Route(this.method, String path, this.handler)
    : pattern = RegExp(
        '^${path.split('*').map(RegExp.escape).join('[^/]+')}\$',
      );

  final String method;
  final RegExp pattern;
  FakeHandler handler;
}

/// A pretend NovaSys server for tests.
///
/// It sits behind the real [ApiClient], so a test exercises the real API
/// classes and the real JSON parsing; only the network is replaced.
///
/// ```dart
/// final api = FakeApi()
///   ..fixture('GET', '/api/parent/invoices', 'invoices')
///   ..fail('POST', '/api/parent/absences', 400, 'The cutoff has passed');
/// final controller = PaymentsController(PaymentsApi(api.client));
/// ```
///
/// A `*` in a path stands for one segment: `/api/parent/students/*/tracking`.
class FakeApi {
  FakeApi() {
    httpClient = MockClient(_handle);
    client = ApiClient(baseUrl: () => baseUrl, httpClient: httpClient);
  }

  static const String baseUrl = 'http://fake.test';

  late final http.Client httpClient;
  late final ApiClient client;

  /// Every request received, oldest first.
  final List<RecordedCall> calls = [];

  /// Requests no reply was registered for. A test can check it is empty.
  final List<RecordedCall> unhandled = [];

  final List<_Route> _routes = [];

  /// Answers with [body] encoded as JSON.
  void reply(String method, String path, Object? body, {int status = 200}) =>
      handle(method, path, (_) => FakeReply(status, body));

  /// Answers with `test/fixtures/<name>.json`.
  void fixture(String method, String path, String name) =>
      reply(method, path, files.fixture(name));

  /// Answers with an error in the backend's format.
  void fail(
    String method,
    String path,
    int status,
    String message, {
    Map<String, String> fieldErrors = const {},
  }) => handle(
    method,
    path,
    (_) => FakeReply.error(status, message, fieldErrors: fieldErrors),
  );

  /// Behaves as if the device had no connection.
  void offline(String method, String path) => handle(
    method,
    path,
    (_) => throw http.ClientException('No connection (fake)'),
  );

  /// Computes the answer from the request.
  void handle(String method, String path, FakeHandler handler) =>
      _routes.add(_Route(method, path, handler));

  /// Holds back the answer to [method] [path] until the returned
  /// completer is completed, so a test can look at the loading state.
  Completer<void> hold(String method, String path) {
    final gate = Completer<void>();
    final route = _find(method, path);
    if (route == null) {
      throw StateError('Register a reply for $method $path before hold()');
    }
    final inner = route.handler;
    route.handler = (call) async {
      await gate.future;
      return inner(call);
    };
    return gate;
  }

  List<RecordedCall> callsTo(String method, String path) {
    final route = _Route(method, path, (_) => const FakeReply.ok());
    return [
      for (final call in calls)
        if (call.method == method && route.pattern.hasMatch(call.path)) call,
    ];
  }

  // The newest registration wins, so a test can replace an earlier reply.
  _Route? _find(String method, String path) {
    for (final route in _routes.reversed) {
      if (route.method == method && route.pattern.hasMatch(path)) return route;
    }
    return null;
  }

  Future<http.Response> _handle(http.Request request) async {
    Object? body;
    if (request.bodyBytes.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(request.bodyBytes));
      } on FormatException {
        body = null; // A file upload, not JSON.
      }
    }
    final call = RecordedCall(
      method: request.method,
      path: request.url.path,
      query: request.url.queryParameters,
      body: body,
      authorization: request.headers['Authorization'],
      contentType: request.headers['content-type'],
      text: latin1.decode(request.bodyBytes),
    );
    calls.add(call);
    final route = _find(call.method, call.path);
    if (route == null) {
      unhandled.add(call);
      return _response(FakeReply.error(501, 'No fake reply for $call'));
    }
    return _response(await route.handler(call));
  }

  http.Response _response(FakeReply reply) => http.Response.bytes(
    reply.body == null ? const [] : utf8.encode(jsonEncode(reply.body)),
    reply.status,
    headers: {'content-type': 'application/json'},
  );
}
