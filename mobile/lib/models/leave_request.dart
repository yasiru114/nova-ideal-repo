import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'support.dart';

/// Why a driver cannot drive. [label] is shown on the chips and written
/// into the request for the admin.
enum LeaveReason {
  sick('Feeling sick'),
  breakdown('Van breakdown'),
  familyEmergency('Family emergency'),
  plannedLeave('Planned leave');

  const LeaveReason(this.label);

  final String label;
}

/// A driver's "I can't drive" request.
///
/// The backend stores it as a support ticket (`SERVICE_REQUEST` of type
/// `DRIVER_LEAVE`) with the two dates. A ticket has no fields for the
/// reason or for which trips are affected, and the server replaces the
/// subject with its own, so both are written as labelled lines at the top
/// of the message. [LeaveDetails] reads them back for the status screen.
class LeaveRequestInput {
  const LeaveRequestInput({
    required this.reason,
    required this.from,
    required this.to,
    this.trips = TripPlan.both,
    this.note,
  });

  final LeaveReason reason;
  final Day from;
  final Day to;

  /// Both trips, or only the morning or the afternoon one.
  final TripPlan trips;
  final String? note;

  static const String _reasonLabel = 'Reason: ';
  static const String _tripsLabel = 'Trips: ';
  static const String _noteLabel = 'Note: ';

  static const Map<TripPlan, String> _tripsText = {
    TripPlan.both: 'Morning and afternoon',
    TripPlan.morning: 'Morning only',
    TripPlan.afternoon: 'Afternoon only',
  };

  String get message => [
    '$_reasonLabel${reason.label}',
    '$_tripsLabel${_tripsText[trips]}',
    if ((note ?? '').trim().isNotEmpty) '$_noteLabel${note!.trim()}',
  ].join('\n');

  TicketInput toTicketInput() => TicketInput(
    kind: TicketKind.serviceRequest,
    requestType: ServiceRequestType.driverLeave,
    subject: reason.label,
    message: message,
    dateFrom: from,
    dateTo: to,
  );
}

/// What a leave request says, read back from its ticket.
class LeaveDetails {
  const LeaveDetails({this.reason, this.trips, this.note});

  /// Reads the labelled lines written by [LeaveRequestInput.message]. A
  /// request made elsewhere (the web console, the help form) has none of
  /// them; its whole message is then kept as the [note].
  factory LeaveDetails.fromTicket(Ticket ticket) {
    LeaveReason? reason;
    TripPlan? trips;
    final rest = <String>[];
    for (final line in (ticket.message ?? '').split('\n')) {
      final text = line.trim();
      if (text.startsWith(LeaveRequestInput._reasonLabel)) {
        final value = text.substring(LeaveRequestInput._reasonLabel.length);
        for (final candidate in LeaveReason.values) {
          if (candidate.label == value) reason = candidate;
        }
        if (reason == null) rest.add(value);
      } else if (text.startsWith(LeaveRequestInput._tripsLabel)) {
        final value = text.substring(LeaveRequestInput._tripsLabel.length);
        for (final entry in LeaveRequestInput._tripsText.entries) {
          if (entry.value == value) trips = entry.key;
        }
      } else if (text.startsWith(LeaveRequestInput._noteLabel)) {
        rest.add(text.substring(LeaveRequestInput._noteLabel.length));
      } else if (text.isNotEmpty) {
        rest.add(text);
      }
    }
    return LeaveDetails(
      reason: reason,
      trips: trips,
      note: rest.isEmpty ? null : rest.join('\n'),
    );
  }

  final LeaveReason? reason;
  final TripPlan? trips;
  final String? note;
}
