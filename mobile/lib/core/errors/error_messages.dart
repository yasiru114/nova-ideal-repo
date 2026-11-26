import 'api_exception.dart';

/// The words shown for a failed request. Pure Dart.
///
/// Connection problems get the app's own plain sentences. Everything else
/// shows the server's message when there is one, because it is written
/// for end users and names the exact rule that was broken.
class ErrorMessages {
  const ErrorMessages._();

  /// A short heading for a full-screen error state.
  static String title(ApiException error) => switch (error.kind) {
    ApiErrorKind.noConnection => 'No connection',
    ApiErrorKind.timeout => 'This is taking too long',
    ApiErrorKind.notFound => 'Not found',
    ApiErrorKind.forbidden => 'Not allowed',
    ApiErrorKind.unauthorized => 'Please sign in again',
    ApiErrorKind.server => 'The server had a problem',
    _ => 'Something went wrong',
  };

  /// The explanation: the server's own sentence, or the app's sentence
  /// for that kind of failure.
  static String message(ApiException error) {
    final fromServer = error.message ?? '';
    if (!error.isConnectivity && fromServer.isNotEmpty) return fromServer;
    return switch (error.kind) {
      ApiErrorKind.noConnection => 'We could not reach NovaSys. Check your mobile data or Wi-Fi and try again.',
      ApiErrorKind.timeout => 'The server did not answer in time. Your connection may be slow. Try again.',
      ApiErrorKind.unauthorized =>
        'Your session has ended. Sign in again to continue.',
      ApiErrorKind.forbidden => 'You are not allowed to do this.',
      ApiErrorKind.notFound => 'We could not find what you were looking for. It may have been removed.',
      ApiErrorKind.conflict => 'This could not be done because something has changed. Refresh and try again.',
      ApiErrorKind.tooLarge => 'The file is too large.',
      ApiErrorKind.tooManyRequests =>
        'Too many attempts. Wait a few minutes and try again.',
      ApiErrorKind.server =>
        'Something went wrong on our side. Try again in a moment.',
      ApiErrorKind.badRequest => 'Please check the details and try again.',
      ApiErrorKind.unexpected => 'Something unexpected happened. Try again.',
    };
  }
}
