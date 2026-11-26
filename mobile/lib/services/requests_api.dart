import '../models/json.dart';
import '../models/transport_request.dart';
import 'api_client.dart';

/// `/api/parent/requests/**`: seat requests sent to drivers.
class RequestsApi {
  RequestsApi(this._client);

  static const String _base = '/api/parent/requests';

  final ApiClient _client;

  Future<List<TransportRequest>> list() async =>
      asList(await _client.get(_base), TransportRequest.fromJson);

  Future<TransportRequest> create(SeatRequestInput input) async =>
      TransportRequest.fromJson(
        asMap(await _client.post(_base, body: input.toJson())),
      );

  /// Withdraws a request that is still pending.
  Future<TransportRequest> cancel(int id) async =>
      TransportRequest.fromJson(asMap(await _client.delete('$_base/$id')));
}
