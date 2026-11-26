import '../models/json.dart';
import '../models/school.dart';
import 'api_client.dart';

/// Reference data shared by parents and drivers.
class CommonApi {
  CommonApi(this._client);

  final ApiClient _client;

  /// `GET /api/schools`
  Future<List<School>> schools() async =>
      asList(await _client.get('/api/schools'), School.fromJson);

  /// `GET /api/settings`: cutoff times and other business rules.
  Future<ServerSettings> settings() async =>
      ServerSettings.fromJson(asMap(await _client.get('/api/settings')));

  /// `GET /api/health`: true when the server answers. Needs no sign-in, so
  /// the Server settings sheet uses it to test an address.
  Future<bool> isHealthy() async {
    final json = asMap(await _client.get('/api/health', authenticated: false));
    return json['status'] == 'UP';
  }
}
