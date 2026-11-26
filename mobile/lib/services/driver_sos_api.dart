import '../models/json.dart';
import '../models/sos.dart';
import 'api_client.dart';

/// Emergency alerts raised by the driver.
class DriverSosApi {
  DriverSosApi(this._client);

  final ApiClient _client;

  /// Sends the alert. Raising it again while one is open returns that one.
  Future<Sos> raise(int tripId, SosInput input) async => Sos.fromJson(
    asMap(
      await _client.post(
        '/api/driver/trips/$tripId/sos',
        body: input.toJson(),
      ),
    ),
  );

  /// The driver's open alert, or null when there is none (the server
  /// then answers 204 with an empty body).
  Future<Sos?> active() async {
    final json = await _client.get('/api/driver/sos/active');
    return json is Map ? Sos.fromJson(asMap(json)) : null;
  }

  /// "It was a mistake."
  Future<Sos> cancel(int sosId) async => Sos.fromJson(
    asMap(await _client.post('/api/driver/sos/$sosId/cancel')),
  );
}
