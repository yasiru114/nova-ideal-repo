import '../core/formatters/colombo_time.dart';
import '../models/enums.dart';
import '../models/leave_request.dart';
import '../models/support.dart';
import 'base_controller.dart';
import 'support_controller.dart';

/// "I can't drive": the driver asks an administrator for cover.
///
/// The backend keeps such a request as a support ticket, so this
/// controller builds the ticket and hands it to [SupportController], which
/// owns the list of tickets for the whole app.
class DriverLeaveController extends BaseController {
  // `required this._support` is passed by callers as `support:`.
  DriverLeaveController({
    required this._support,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SupportController _support;
  final DateTime Function() _clock;

  Day get today => ColomboTime.today(_clock());

  /// The last day that can be chosen: about three months ahead.
  Day get lastDay => today.addDays(90);

  /// The driver's earlier requests of this kind, newest first.
  List<Ticket> get requests => [
    for (final ticket in _support.tickets)
      if (ticket.requestType == ServiceRequestType.driverLeave) ticket,
  ];

  /// The request with reference [ref] ("S-12"), once the tickets loaded.
  Ticket? byRef(String ref) => _support.byRef(ref);

  /// Returns a message in English when the dates cannot be sent, or null
  /// when they are fine.
  String? validate({required Day? from, required Day? to}) {
    if (from == null) return 'Choose the first day you cannot drive';
    if (to == null) return 'Choose the last day you cannot drive';
    if (from.isBefore(today)) return 'The first day cannot be in the past';
    if (to.isBefore(from)) {
      return 'The last day cannot be before the first day';
    }
    return null;
  }

  /// Sends the request and returns the ticket that follows it.
  Future<ActionResult<Ticket>> send(LeaveRequestInput input) =>
      runAction(() async {
        final result = await _support.createTicket(input.toTicketInput());
        final error = result.error;
        if (error != null) throw error;
        return result.value!;
      });
}
