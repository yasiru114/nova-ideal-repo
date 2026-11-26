import '../models/assignment.dart';
import '../models/driver_requests.dart';
import '../models/driver_route.dart';
import '../models/json.dart';
import '../models/transport_request.dart';
import 'api_client.dart';

/// Seat requests from parents, and what follows from approving them: the
/// driver's students and the routes that visit them.
class DriverRequestsApi {
  DriverRequestsApi(this._client);

  static const String _base = '/api/driver';

  final ApiClient _client;

  /// Seat usage and every request, pending and decided, newest first.
  Future<DriverRequests> requests() async =>
      DriverRequests.fromJson(asMap(await _client.get('$_base/requests')));

  /// Gives the child a seat. The server answers 409 with a message when
  /// the vehicle is full on a trip the request needs.
  Future<TransportRequest> approve(int id, {String? note}) => _decide(
    '$_base/requests/$id/approve',
    note,
  );

  Future<TransportRequest> reject(int id, {String? note}) => _decide(
    '$_base/requests/$id/reject',
    note,
  );

  Future<TransportRequest> _decide(String path, String? note) async {
    final text = (note ?? '').trim();
    final json = await _client.post(
      path,
      body: {if (text.isNotEmpty) 'note': text},
    );
    return TransportRequest.fromJson(asMap(json));
  }

  /// The students who hold a seat with this driver.
  Future<List<Assignment>> students() async =>
      asList(await _client.get('$_base/students'), Assignment.fromJson);

  /// The planned morning and afternoon routes.
  Future<List<DriverRoute>> routes() async =>
      asList(await _client.get('$_base/routes'), DriverRoute.fromJson);
}
