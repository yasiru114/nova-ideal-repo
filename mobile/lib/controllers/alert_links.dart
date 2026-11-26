import '../models/app_notification.dart';
import '../models/enums.dart';

/// The screens a tapped notification can lead to.
enum AlertDestination {
  /// Nothing to open; the notification is only marked as read.
  none,

  /// A support ticket; [AlertTarget.ticketRef] says which.
  ticket,

  /// Help & support.
  help,

  // Parent side.
  parentHome,
  parentTrack,
  parentPayments,
  parentAbsences,

  /// A seat request; [AlertTarget.id] is the request id.
  parentRequest,

  /// A child's profile; [AlertTarget.id] is the student id.
  parentChild,

  // Driver side.
  driverToday,

  /// A trip; [AlertTarget.id] is the trip id.
  driverTrip,
  driverRequests,
  driverPayments,
  driverSos,
  driverDocuments,
  driverAccount,
  driverRatings,
  driverStudents,
}

/// Where a notification leads, with the record it is about.
class AlertTarget {
  const AlertTarget(this.destination, {this.id, this.ticketRef});

  final AlertDestination destination;
  final int? id;

  /// A ticket reference such as `C-12` or `S-7`.
  final String? ticketRef;
}

/// Works out what a notification is about. Pure Dart.
///
/// The server says it in `refType` and `refId` (the "Notification links"
/// table of the client guide). Older notifications, and types this app
/// does not know yet, fall back to the notification's general type.
AlertTarget alertTarget(AppNotification item, UserRole? role) {
  final id = item.refId;
  final isDriver = role == UserRole.driver;

  // A ticket is the same for both roles: C-<id> or S-<id>.
  if (id != null && item.refType == 'COMPLAINT') {
    return AlertTarget(AlertDestination.ticket, ticketRef: 'C-$id');
  }
  if (id != null && item.refType == 'SERVICE_REQUEST') {
    return AlertTarget(AlertDestination.ticket, ticketRef: 'S-$id');
  }

  final byRecord = isDriver ? _driverRecord(item) : _parentRecord(item);
  if (byRecord != null) return byRecord;
  return AlertTarget(isDriver ? _driverType(item.type) : _parentType(item.type));
}

AlertTarget? _parentRecord(AppNotification item) {
  final id = item.refId;
  switch (item.refType) {
    case 'Trip' || 'Sos':
      return const AlertTarget(AlertDestination.parentTrack);
    case 'Invoice' || 'Payment' || 'Payout':
      return const AlertTarget(AlertDestination.parentPayments);
    case 'TransportRequest':
      return id == null
          ? const AlertTarget(AlertDestination.parentHome)
          : AlertTarget(AlertDestination.parentRequest, id: id);
    case 'Assignment':
      // The child's card on Home shows the driver and the seat.
      return const AlertTarget(AlertDestination.parentHome);
    case 'Absence':
      return const AlertTarget(AlertDestination.parentAbsences);
    case 'Student':
      return id == null
          ? const AlertTarget(AlertDestination.parentHome)
          : AlertTarget(AlertDestination.parentChild, id: id);
  }
  return null;
}

AlertDestination _parentType(NotificationType? type) => switch (type) {
  NotificationType.payment => AlertDestination.parentPayments,
  NotificationType.trip ||
  NotificationType.attendance ||
  NotificationType.emergency => AlertDestination.parentTrack,
  NotificationType.absence => AlertDestination.parentAbsences,
  NotificationType.request => AlertDestination.parentHome,
  NotificationType.support => AlertDestination.help,
  NotificationType.system ||
  NotificationType.verification ||
  null => AlertDestination.none,
};

AlertTarget? _driverRecord(AppNotification item) {
  final id = item.refId;
  switch (item.refType) {
    case 'Trip':
      return id == null
          ? const AlertTarget(AlertDestination.driverToday)
          : AlertTarget(AlertDestination.driverTrip, id: id);
    case 'Invoice' || 'Payment' || 'Payout':
      return const AlertTarget(AlertDestination.driverPayments);
    case 'TransportRequest' || 'Assignment':
      return const AlertTarget(AlertDestination.driverRequests);
    case 'Absence':
      return const AlertTarget(AlertDestination.driverToday);
    case 'Sos':
      return const AlertTarget(AlertDestination.driverSos);
    case 'Driver':
      // About the account itself: verification news leads to the
      // documents, anything else to the Account tab.
      return AlertTarget(
        item.type == NotificationType.verification
            ? AlertDestination.driverDocuments
            : AlertDestination.driverAccount,
      );
    case 'Rating':
      return const AlertTarget(AlertDestination.driverRatings);
    case 'Student':
      return const AlertTarget(AlertDestination.driverStudents);
  }
  return null;
}

AlertDestination _driverType(NotificationType? type) => switch (type) {
  NotificationType.trip ||
  NotificationType.attendance ||
  NotificationType.absence => AlertDestination.driverToday,
  NotificationType.payment => AlertDestination.driverPayments,
  NotificationType.request => AlertDestination.driverRequests,
  NotificationType.support => AlertDestination.help,
  NotificationType.emergency => AlertDestination.driverSos,
  NotificationType.verification => AlertDestination.driverDocuments,
  NotificationType.system || null => AlertDestination.none,
};
