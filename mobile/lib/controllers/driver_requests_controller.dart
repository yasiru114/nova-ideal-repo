import '../core/errors/api_exception.dart';
import '../models/driver_requests.dart';
import '../models/transport_request.dart';
import '../services/driver_requests_api.dart';
import 'base_controller.dart';

/// The driver's Requests tab: seat usage and parents' seat requests.
class DriverRequestsController extends BaseController {
  DriverRequestsController(this._api);

  final DriverRequestsApi _api;

  SeatSummary seats = const SeatSummary();

  /// Newest first, as the server sends them.
  List<TransportRequest> requests = [];

  /// The request being approved or declined, to show its progress.
  int? decidingId;

  List<TransportRequest> get pending => [
    for (final request in requests)
      if (request.isPending) request,
  ];

  List<TransportRequest> get decided => [
    for (final request in requests)
      if (!request.isPending) request,
  ];

  int get pendingCount => pending.length;

  Future<void> load() => runLoad(_fetch);

  Future<void> _fetch() async {
    final result = await _api.requests();
    seats = result.seats;
    requests = result.requests;
  }

  /// Gives the child a seat. The server checks the seats again; when the
  /// vehicle is full it refuses and its message is returned.
  Future<ActionResult<TransportRequest>> approve(int id, {String? note}) =>
      _decide(id, () => _api.approve(id, note: note));

  Future<ActionResult<TransportRequest>> decline(int id, {String? note}) =>
      _decide(id, () => _api.reject(id, note: note));

  Future<ActionResult<TransportRequest>> _decide(
    int id,
    Future<TransportRequest> Function() send,
  ) async {
    if (busy) return const ActionResult.ignored();
    decidingId = id;
    final result = await runAction(() async {
      try {
        final decided = await send();
        requests = [
          for (final request in requests)
            if (request.id == id) decided else request,
        ];
        return decided;
      } on ApiException catch (e) {
        // A conflict means the screen is out of date (the request was
        // withdrawn, or the seats filled up): show what is true now.
        if (e.kind == ApiErrorKind.conflict) await _reloadQuietly();
        rethrow;
      }
    });
    decidingId = null;
    // An approved seat changes the seat bars.
    if (result.ok) await _reloadQuietly();
    notify();
    return result;
  }

  Future<void> _reloadQuietly() async {
    try {
      await _fetch();
    } on ApiException {
      // The list on screen stays; pull to refresh tries again.
    }
  }
}
