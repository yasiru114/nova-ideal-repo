import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../core/config/app_config.dart';
import '../core/errors/api_exception.dart';

/// A file fetched with the bearer token (driver documents, CSV exports).
class DownloadedFile {
  const DownloadedFile({required this.bytes, this.contentType});

  final Uint8List bytes;
  final String? contentType;
}

/// The only class that talks HTTP. Pure Dart (no Flutter imports), so it
/// runs in plain `dart test` and in the live contract test.
///
/// Every failure leaves here as an [ApiException]:
///  * no reply at all        -> [ApiErrorKind.noConnection]
///  * reply took too long    -> [ApiErrorKind.timeout]
///  * HTTP error status      -> the kind for that status, with the server's
///                              `message` and `fieldErrors`
class ApiClient {
  ApiClient({
    required this._baseUrl,
    http.Client? httpClient,
    this.timeout = AppConfig.requestTimeout,
    this.uploadTimeout = AppConfig.uploadTimeout,
  }) : _http = httpClient ?? http.Client();

  /// Read on every request, because a tester can change the server address
  /// while the app is running.
  final String Function() _baseUrl;
  final http.Client _http;
  final Duration timeout;
  final Duration uploadTimeout;

  String? _token;
  bool _expiryReported = false;

  /// Called once when a request made with a token is answered with 401.
  void Function()? onSessionExpired;

  /// Called with false when the server cannot be reached and with true as
  /// soon as any reply arrives. Drives the offline banner.
  void Function(bool reachable)? onReachabilityChanged;

  bool get hasToken => _token != null;

  /// Sets or clears the bearer token. The token is never logged.
  void setToken(String? token) {
    _token = token;
    _expiryReported = false;
  }

  Future<Object?> get(
    String path, {
    Map<String, Object?>? query,
    bool authenticated = true,
  }) => _sendJson('GET', path, query: query, authenticated: authenticated);

  Future<Object?> post(
    String path, {
    Object? body,
    Map<String, Object?>? query,
    bool authenticated = true,
  }) => _sendJson(
    'POST',
    path,
    body: body,
    query: query,
    authenticated: authenticated,
  );

  Future<Object?> put(
    String path, {
    Object? body,
    Map<String, Object?>? query,
    bool authenticated = true,
  }) => _sendJson(
    'PUT',
    path,
    body: body,
    query: query,
    authenticated: authenticated,
  );

  Future<Object?> delete(
    String path, {
    Map<String, Object?>? query,
    bool authenticated = true,
  }) => _sendJson('DELETE', path, query: query, authenticated: authenticated);

  /// Sends one file as `multipart/form-data` and returns the decoded reply.
  Future<Object?> upload(
    String path, {
    required String fileName,
    required List<int> bytes,
    String fileField = 'file',
    String? contentType,
    Map<String, String> fields = const {},
    Map<String, Object?>? query,
  }) async {
    final request = http.MultipartRequest('POST', _uri(path, query))
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes(
          fileField,
          bytes,
          filename: fileName,
          contentType: contentType == null
              ? null
              : MediaType.parse(contentType),
        ),
      );
    final response = await _send(request, uploadTimeout);
    return _decode(response, authenticated: true);
  }

  /// Fetches raw bytes with the bearer token. A plain link cannot be used
  /// for protected files because it would not carry the token.
  Future<DownloadedFile> download(
    String path, {
    Map<String, Object?>? query,
  }) async {
    final request = http.Request('GET', _uri(path, query));
    final response = await _send(request, uploadTimeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return DownloadedFile(
        bytes: response.bodyBytes,
        contentType: response.headers['content-type'],
      );
    }
    throw _failure(response, authenticated: true);
  }

  void close() => _http.close();

  Future<Object?> _sendJson(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    required bool authenticated,
  }) async {
    final request = http.Request(method, _uri(path, query));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final response = await _send(
      request,
      timeout,
      authenticated: authenticated,
    );
    return _decode(response, authenticated: authenticated);
  }

  Uri _uri(String path, Map<String, Object?>? query) {
    final base = AppConfig.normaliseBaseUrl(_baseUrl());
    final uri = Uri.parse('$base$path');
    final parameters = <String, String>{
      for (final entry in (query ?? const <String, Object?>{}).entries)
        if (entry.value != null) entry.key: '${entry.value}',
    };
    return parameters.isEmpty ? uri : uri.replace(queryParameters: parameters);
  }

  Future<http.Response> _send(
    http.BaseRequest request,
    Duration limit, {
    bool authenticated = true,
  }) async {
    request.headers['Accept'] = 'application/json';
    final token = _token;
    if (authenticated && token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    try {
      final streamed = await _http.send(request).timeout(limit);
      final response = await http.Response.fromStream(streamed).timeout(limit);
      onReachabilityChanged?.call(true);
      return response;
    } on TimeoutException {
      throw const ApiException.timeout();
    } catch (_) {
      // A socket error, a failed DNS lookup, a refused connection or a
      // failed TLS handshake: in every case no reply arrived.
      onReachabilityChanged?.call(false);
      throw const ApiException.noConnection();
    }
  }

  Object? _decode(http.Response response, {required bool authenticated}) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _failure(response, authenticated: authenticated);
    }
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException.unexpected(
        'The server sent a reply the app could not read.',
      );
    }
  }

  ApiException _failure(http.Response response, {required bool authenticated}) {
    Object? body;
    try {
      if (response.bodyBytes.isNotEmpty) {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      }
    } on FormatException {
      body = null;
    }
    final error = ApiException.fromResponse(response.statusCode, body);
    if (error.kind == ApiErrorKind.unauthorized &&
        authenticated &&
        _token != null &&
        !_expiryReported) {
      // Several screens may be loading at once; only the first 401 is
      // reported so the user sees one "session expired" dialog.
      _expiryReported = true;
      onSessionExpired?.call();
    }
    return error;
  }
}
