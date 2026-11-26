import '../core/errors/api_exception.dart';
import '../models/user.dart';
import '../services/api_client.dart';
import '../services/auth_api.dart';
import '../services/realtime_service.dart';
import '../services/token_storage.dart';
import 'base_controller.dart';

enum AuthStatus {
  /// App start: checking whether a saved token is still valid.
  restoring,

  /// A token is saved but the server could not be reached to check it.
  restoreFailed,
  signedOut,
  signedIn,
}

/// Who is signed in. Owns the token: it is the only place that saves it,
/// gives it to [ApiClient] and the realtime socket, and clears it.
class AuthController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  AuthController({
    required this._api,
    required this._client,
    required this._tokens,
    required this._realtime,
  }) {
    _client.onSessionExpired = _onSessionExpired;
  }

  final AuthApi _api;
  final ApiClient _client;
  final TokenStorage _tokens;
  final RealtimeService _realtime;

  AuthStatus status = AuthStatus.restoring;
  User? user;

  /// Changes at every sign-in and sign-out. The app keys the per-session
  /// controllers on it so one account never sees another's data.
  int sessionId = 0;

  /// True from the moment a 401 ended the session until the "session
  /// expired" dialog has been shown.
  bool sessionExpired = false;

  bool get isSignedIn => status == AuthStatus.signedIn;

  /// Called once at app start.
  Future<void> restore() async {
    status = AuthStatus.restoring;
    error = null;
    notify();
    final token = await _tokens.read();
    if (token == null || token.isEmpty) {
      status = AuthStatus.signedOut;
      notify();
      return;
    }
    _client.setToken(token);
    try {
      user = await _api.me();
      status = AuthStatus.signedIn;
      sessionId++;
      _realtime.connect(token);
    } on ApiException catch (e) {
      // A 401 has already ended the session through [_onSessionExpired].
      if (status == AuthStatus.restoring) {
        error = e;
        status = AuthStatus.restoreFailed;
      }
    }
    notify();
  }

  Future<ActionResult<User>> signIn(String identifier, String password) =>
      runAction(() async {
        final session = await _api.login(identifier, password);
        await _startSession(session);
        return session.user;
      });

  Future<ActionResult<User>> register(RegisterInput input) =>
      runAction(() async {
        final session = await _api.register(input);
        await _startSession(session);
        return session.user;
      });

  Future<void> signOut() async {
    await _endSession();
    notify();
  }

  /// Saves name, email and address.
  Future<ActionResult<User>> updateProfile({
    required String fullName,
    required String email,
    required String address,
  }) => runAction(() async {
    final updated = await _api.updateProfile(
      ProfileInput(fullName: fullName, email: email, address: address),
    );
    user = updated;
    return updated;
  });

  /// Changes the password and stays signed in.
  ///
  /// The server ends every session of the account, including the one that
  /// asked, and answers with a new token for this device. That token
  /// replaces the old one everywhere it is kept: in [ApiClient], in secure
  /// storage and on the realtime socket. `sessionId` does not change,
  /// because the same person is still signed in and their screens stay.
  Future<ActionResult<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => runAction(() async {
    final session = await _api.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    if (session.token.isEmpty) {
      throw const ApiException.unexpected(
        'The password was changed, but the server did not send a new '
        'sign-in. Sign in again with your new password.',
      );
    }
    _client.setToken(session.token);
    await _tokens.write(session.token);
    user = session.user;
    _realtime.connect(session.token);
  });

  /// Reloads the account, for example to pick up a driver's new
  /// verification status.
  Future<void> refreshUser() async {
    if (!isSignedIn) return;
    try {
      user = await _api.me();
      notify();
    } on ApiException {
      // The current details stay on screen.
    }
  }

  /// Called after the "session expired" dialog has been closed.
  void acknowledgeSessionExpired() {
    sessionExpired = false;
    notify();
  }

  Future<void> _startSession(AuthSession session) async {
    _client.setToken(session.token);
    await _tokens.write(session.token);
    user = session.user;
    status = AuthStatus.signedIn;
    sessionExpired = false;
    sessionId++;
    _realtime.connect(session.token);
  }

  Future<void> _endSession() async {
    _realtime.disconnect();
    _client.setToken(null);
    user = null;
    status = AuthStatus.signedOut;
    sessionId++;
    await _tokens.clear();
  }

  void _onSessionExpired() {
    sessionExpired = true;
    _endSession().whenComplete(notify);
  }
}
