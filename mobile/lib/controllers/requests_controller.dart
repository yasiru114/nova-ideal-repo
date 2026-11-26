import '../models/transport_request.dart';
import '../services/requests_api.dart';
import 'base_controller.dart';

/// The parent's seat requests to drivers.
class RequestsController extends BaseController {
  RequestsController(this._api);

  final RequestsApi _api;

  /// Newest first, as the server sends them.
  List<TransportRequest> requests = [];

  TransportRequest? byId(int id) {
    for (final request in requests) {
      if (request.id == id) return request;
    }
    return null;
  }

  /// The newest request for a child, if any.
  TransportRequest? latestFor(int studentId) {
    for (final request in requests) {
      if (request.studentId == studentId) return request;
    }
    return null;
  }

  /// A request for the child that the driver has not answered yet.
  TransportRequest? pendingFor(int studentId) {
    for (final request in requests) {
      if (request.studentId == studentId && request.isPending) return request;
    }
    return null;
  }

  Future<void> load() => runLoad(() async {
    requests = await _api.list();
  });

  Future<ActionResult<TransportRequest>> send(SeatRequestInput input) =>
      runAction(() async {
        final created = await _api.create(input);
        requests = [created, ...requests];
        return created;
      });

  Future<ActionResult<TransportRequest>> cancel(int id) => runAction(() async {
    final cancelled = await _api.cancel(id);
    requests = [
      for (final request in requests)
        if (request.id == id) cancelled else request,
    ];
    return cancelled;
  });
}
