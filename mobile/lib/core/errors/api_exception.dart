/// Why a request failed. Views choose the screen or message from this.
enum ApiErrorKind {
  /// The device is offline or the server could not be reached.
  noConnection,

  /// The server did not answer in time.
  timeout,

  /// 400: invalid input or a business rule such as a passed cutoff.
  badRequest,

  /// 401: wrong password at sign-in, or an expired session elsewhere.
  unauthorized,

  /// 403: signed in but not allowed, or a disabled account.
  forbidden,

  /// 404: the record does not exist or belongs to someone else.
  notFound,

  /// 409: the action conflicts with the current state.
  conflict,

  /// 413: the uploaded file is too large.
  tooLarge,

  /// 429: too many failed sign-in attempts.
  tooManyRequests,

  /// 5xx.
  server,

  /// Anything else, for example a reply the app could not read.
  unexpected,
}

/// The one error type that crosses from the services into the controllers.
class ApiException implements Exception {
  const ApiException({
    required this.kind,
    this.statusCode,
    this.message,
    this.fieldErrors = const {},
  });

  const ApiException.noConnection() : this(kind: ApiErrorKind.noConnection);

  const ApiException.timeout() : this(kind: ApiErrorKind.timeout);

  const ApiException.unexpected([String? message])
    : this(kind: ApiErrorKind.unexpected, message: message);

  /// Builds the exception for an HTTP error reply. [body] is the decoded
  /// JSON error (`{status, error, message, path, fieldErrors?}`) when the
  /// server sent one.
  factory ApiException.fromResponse(int statusCode, Object? body) {
    String? message;
    final fieldErrors = <String, String>{};
    if (body is Map) {
      final text = body['message'];
      if (text is String && text.trim().isNotEmpty) message = text.trim();
      final fields = body['fieldErrors'];
      if (fields is Map) {
        fields.forEach((key, value) => fieldErrors['$key'] = '$value');
      }
    }
    return ApiException(
      kind: kindForStatus(statusCode),
      statusCode: statusCode,
      message: message,
      fieldErrors: fieldErrors,
    );
  }

  final ApiErrorKind kind;

  /// The HTTP status, or null when no reply arrived.
  final int? statusCode;

  /// The server's message. It is written for end users and safe to show.
  final String? message;

  /// Request field name to its problem, sent with status 400.
  final Map<String, String> fieldErrors;

  bool get isConnectivity =>
      kind == ApiErrorKind.noConnection || kind == ApiErrorKind.timeout;

  static ApiErrorKind kindForStatus(int statusCode) {
    switch (statusCode) {
      case 400:
        return ApiErrorKind.badRequest;
      case 401:
        return ApiErrorKind.unauthorized;
      case 403:
        return ApiErrorKind.forbidden;
      case 404:
        return ApiErrorKind.notFound;
      case 409:
        return ApiErrorKind.conflict;
      case 413:
        return ApiErrorKind.tooLarge;
      case 429:
        return ApiErrorKind.tooManyRequests;
    }
    return statusCode >= 500 ? ApiErrorKind.server : ApiErrorKind.unexpected;
  }

  @override
  String toString() =>
      'ApiException(${kind.name}, status: $statusCode, message: $message)';
}
