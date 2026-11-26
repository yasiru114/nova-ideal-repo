import '../../models/enums.dart';
import '../../models/trip_phase.dart';

/// The label shown for each API value. Pure Dart, so controllers and
/// tests can use it too; views pass the result through `context.tr(...)`
/// like every other sentence.
class Labels {
  const Labels._();

  static String plan(TripPlan? plan) => switch (plan) {
    TripPlan.both => 'Both trips',
    TripPlan.morning => 'Morning only',
    TripPlan.afternoon => 'Afternoon only',
    null => 'Not set',
  };

  /// The scope of an absence.
  static String absenceScope(TripPlan? scope) => switch (scope) {
    TripPlan.both => 'Whole day',
    TripPlan.morning => 'Morning pickup',
    TripPlan.afternoon => 'Afternoon return',
    null => 'Not set',
  };

  static String tripType(TripType? type) => switch (type) {
    TripType.morning => 'Morning',
    TripType.afternoon => 'Afternoon',
    null => 'Trip',
  };

  static String attendance(AttendanceStatus? status) => switch (status) {
    AttendanceStatus.expected => 'Expected',
    AttendanceStatus.absent => 'Absent',
    AttendanceStatus.boarded => 'On the bus',
    AttendanceStatus.droppedOff => 'Dropped off',
    AttendanceStatus.noShow => 'Did not board',
    null => 'No trip',
  };

  static String requestStatus(RequestStatus? status) => switch (status) {
    RequestStatus.pending => 'Pending',
    RequestStatus.approved => 'Accepted',
    RequestStatus.rejected => 'Declined',
    RequestStatus.cancelled => 'Cancelled',
    null => 'Unknown',
  };

  static String invoiceStatus(InvoiceStatus? status) => switch (status) {
    InvoiceStatus.unpaid => 'Unpaid',
    InvoiceStatus.paid => 'Paid',
    InvoiceStatus.overdue => 'Overdue',
    InvoiceStatus.cancelled => 'Cancelled',
    null => 'Unknown',
  };

  static String paymentMethod(PaymentMethod? method) => switch (method) {
    PaymentMethod.card => 'Debit / credit card',
    PaymentMethod.onlineBanking => 'Online banking',
    PaymentMethod.mobileWallet => 'Mobile wallet',
    null => 'Unknown',
  };

  /// The short form used in the payment history ("Paid 18 Sep · card").
  static String paymentMethodShort(PaymentMethod? method) => switch (method) {
    PaymentMethod.card => 'card',
    PaymentMethod.onlineBanking => 'online banking',
    PaymentMethod.mobileWallet => 'mobile wallet',
    null => 'payment',
  };

  static String ticketStatus(TicketStatus? status) => switch (status) {
    TicketStatus.open => 'Open',
    TicketStatus.inProgress => 'In progress',
    TicketStatus.resolved => 'Resolved',
    TicketStatus.rejected => 'Rejected',
    TicketStatus.closed => 'Closed',
    null => 'Unknown',
  };

  static String ticketKind(TicketKind? kind) => switch (kind) {
    TicketKind.complaint => 'Complaint',
    TicketKind.serviceRequest => 'Service request',
    null => 'Ticket',
  };

  static String requestType(ServiceRequestType? type) => switch (type) {
    ServiceRequestType.pickupChange => 'Pickup change',
    ServiceRequestType.driverChange => 'Driver change',
    ServiceRequestType.scheduleChange => 'Schedule change',
    ServiceRequestType.driverLeave => 'Driver leave',
    ServiceRequestType.adminAssistance => 'Admin assistance',
    ServiceRequestType.other => 'Other',
    null => 'Other',
  };

  static String verification(VerificationStatus? status) => switch (status) {
    VerificationStatus.pendingDocuments => 'Documents needed',
    VerificationStatus.underReview => 'Under review',
    VerificationStatus.approved => 'Verified',
    VerificationStatus.rejected => 'Rejected',
    null => 'Unknown',
  };

  static String driverSort(DriverSort sort) => switch (sort) {
    DriverSort.nearest => 'Nearest',
    DriverSort.topRated => 'Top rated',
    DriverSort.lowestPrice => 'Lowest price',
  };

  static String role(UserRole? role) => switch (role) {
    UserRole.parent => 'Parent',
    UserRole.driver => 'Driver',
    UserRole.admin => 'Administrator',
    null => 'Unknown',
  };

  /// What the driver's document list shows next to a file. A file that
  /// nobody has checked yet is simply "Added".
  static String documentStatus(DocumentStatus? status) => switch (status) {
    DocumentStatus.pending => 'Added',
    DocumentStatus.approved => 'Approved',
    DocumentStatus.rejected => 'Rejected',
    null => 'Not added',
  };

  /// A short hint under each document, as on the design.
  static String documentHint(DocumentType? type) => switch (type) {
    DocumentType.drivingLicence => 'Front and back photo',
    DocumentType.nationalId => 'Front and back photo',
    DocumentType.policeClearance => 'Issued in the last 6 months',
    DocumentType.vehicleRegistration => 'Book or e-copy',
    DocumentType.vehicleInsurance => 'Current certificate',
    null => 'PDF, JPG or PNG',
  };

  /// A student on the driver's trip screen, in the fewest words.
  static String rosterStatus(AttendanceStatus? status) => switch (status) {
    AttendanceStatus.expected => 'Waiting',
    AttendanceStatus.absent => 'Absent',
    AttendanceStatus.boarded => 'On board',
    AttendanceStatus.droppedOff => 'Dropped off',
    AttendanceStatus.noShow => 'Not at stop',
    null => 'Unknown',
  };

  static String tripStatus(TripStatus? status) => switch (status) {
    TripStatus.scheduled => 'Scheduled',
    TripStatus.inProgress => 'In progress',
    TripStatus.completed => 'Completed',
    TripStatus.cancelled => 'Cancelled',
    null => 'Unknown',
  };

  static String sosType(SosType? type) => switch (type) {
    SosType.accident => 'Accident',
    SosType.breakdown => 'Breakdown',
    SosType.childUnwell => 'Child unwell',
    SosType.securityThreat => 'Security threat',
    SosType.other => 'Other emergency',
    null => 'Emergency',
  };

  static String sosStatus(SosStatus? status) => switch (status) {
    SosStatus.active => 'SOS active',
    SosStatus.acknowledged => 'Help is on the way',
    SosStatus.resolved => 'Resolved',
    SosStatus.cancelled => 'Cancelled',
    null => 'Unknown',
  };

  static String payoutStatus(PayoutStatus? status) => switch (status) {
    PayoutStatus.scheduled => 'Scheduled',
    PayoutStatus.paid => 'Paid',
    null => 'Unknown',
  };

  /// What happens in each part of a trip. Morning: homes, then schools.
  /// Afternoon: schools, then homes.
  static String tripPhase(TripType? trip, TripPhase phase) {
    final morning = trip != TripType.afternoon;
    return switch (phase) {
      TripPhase.collecting =>
        morning ? 'Pick up at homes' : 'Collect at schools',
      TripPhase.delivering => morning ? 'Drop at schools' : 'Drop at homes',
    };
  }
}
