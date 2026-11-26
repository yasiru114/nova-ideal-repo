import '../models/json.dart';
import '../models/user.dart';
import 'api_client.dart';

/// `/api/auth/**`: sign-in, registration and the account profile.
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  /// [identifier] is a mobile number or an email address.
  Future<AuthSession> login(String identifier, String password) async {
    final json = await _client.post(
      '/api/auth/login',
      body: {'identifier': identifier.trim(), 'password': password},
      // A 401 here means a wrong password, not an expired session.
      authenticated: false,
    );
    return AuthSession.fromJson(asMap(json));
  }

  Future<AuthSession> register(RegisterInput input) async {
    final json = await _client.post(
      '/api/auth/register',
      body: input.toJson(),
      authenticated: false,
    );
    return AuthSession.fromJson(asMap(json));
  }

  Future<User> me() async =>
      User.fromJson(asMap(await _client.get('/api/auth/me')));

  /// The server keeps the saved email when the field is left out. The app
  /// still sends the current email with every change, which also worked
  /// with the older server that cleared a missing one.
  Future<User> updateProfile(ProfileInput input) async => User.fromJson(
    asMap(await _client.put('/api/auth/me', body: input.toJson())),
  );

  /// Changing the password signs out every device, this one included: the
  /// token that made the request stops working. The answer carries a new
  /// token for this device, in the same shape as a sign-in.
  Future<AuthSession> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final json = await _client.put(
      '/api/auth/password',
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
    return AuthSession.fromJson(asMap(json));
  }
}
