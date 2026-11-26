/// The fixed sets of values the API uses. Each value keeps the exact text
/// the server sends (`wire`), so parsing and sending are one lookup.
library;

abstract interface class WireEnum {
  String get wire;
}

/// Finds the enum value for a server string; null when it is unknown, so
/// a value added to the backend later cannot crash an older app.
T? parseWire<T extends WireEnum>(List<T> values, Object? raw) {
  for (final value in values) {
    if (value.wire == raw) return value;
  }
  return null;
}

enum UserRole implements WireEnum {
  parent('PARENT'),
  driver('DRIVER'),
  admin('ADMIN');

  const UserRole(this.wire);
  @override
  final String wire;
}

enum AccountStatus implements WireEnum {
  active('ACTIVE'),
  disabled('DISABLED');

  const AccountStatus(this.wire);
  @override
  final String wire;
}

enum VerificationStatus implements WireEnum {
  pendingDocuments('PENDING_DOCUMENTS'),
  underReview('UNDER_REVIEW'),
  approved('APPROVED'),
  rejected('REJECTED');

  const VerificationStatus(this.wire);
  @override
  final String wire;
}

/// Which trips a subscription covers, and the scope of an absence.
enum TripPlan implements WireEnum {
  both('BOTH'),
  morning('MORNING'),
  afternoon('AFTERNOON');

  const TripPlan(this.wire);
  @override
  final String wire;

  bool includes(TripType type) =>
      this == TripPlan.both ||
      (this == TripPlan.morning && type == TripType.morning) ||
      (this == TripPlan.afternoon && type == TripType.afternoon);
}

enum TripType implements WireEnum {
  morning('MORNING'),
  afternoon('AFTERNOON');

  const TripType(this.wire);
  @override
  final String wire;
}

enum TripStatus implements WireEnum {
  scheduled('SCHEDULED'),
  inProgress('IN_PROGRESS'),
  completed('COMPLETED'),
  cancelled('CANCELLED');

  const TripStatus(this.wire);
  @override
  final String wire;
}

enum AttendanceStatus implements WireEnum {
  expected('EXPECTED'),
  absent('ABSENT'),
  boarded('BOARDED'),
  droppedOff('DROPPED_OFF'),
  noShow('NO_SHOW');

  const AttendanceStatus(this.wire);
  @override
  final String wire;
}

enum StopType implements WireEnum {
  start('START'),
  pickup('PICKUP'),
  school('SCHOOL'),
  dropoff('DROPOFF');

  const StopType(this.wire);
  @override
  final String wire;
}

enum RequestStatus implements WireEnum {
  pending('PENDING'),
  approved('APPROVED'),
  rejected('REJECTED'),
  cancelled('CANCELLED');

  const RequestStatus(this.wire);
  @override
  final String wire;
}

enum AbsenceStatus implements WireEnum {
  active('ACTIVE'),
  cancelled('CANCELLED');

  const AbsenceStatus(this.wire);
  @override
  final String wire;
}

enum InvoiceStatus implements WireEnum {
  unpaid('UNPAID'),
  paid('PAID'),
  overdue('OVERDUE'),
  cancelled('CANCELLED');

  const InvoiceStatus(this.wire);
  @override
  final String wire;
}

enum PaymentMethod implements WireEnum {
  card('CARD'),
  onlineBanking('ONLINE_BANKING'),
  mobileWallet('MOBILE_WALLET');

  const PaymentMethod(this.wire);
  @override
  final String wire;
}

enum PaymentStatus implements WireEnum {
  success('SUCCESS'),
  failed('FAILED');

  const PaymentStatus(this.wire);
  @override
  final String wire;
}

enum NotificationType implements WireEnum {
  trip('TRIP'),
  attendance('ATTENDANCE'),
  absence('ABSENCE'),
  payment('PAYMENT'),
  request('REQUEST'),
  support('SUPPORT'),
  emergency('EMERGENCY'),
  verification('VERIFICATION'),
  system('SYSTEM');

  const NotificationType(this.wire);
  @override
  final String wire;
}

enum TicketKind implements WireEnum {
  complaint('COMPLAINT'),
  serviceRequest('SERVICE_REQUEST');

  const TicketKind(this.wire);
  @override
  final String wire;
}

enum TicketStatus implements WireEnum {
  open('OPEN'),
  inProgress('IN_PROGRESS'),
  resolved('RESOLVED'),
  rejected('REJECTED'),
  closed('CLOSED');

  const TicketStatus(this.wire);
  @override
  final String wire;
}

enum ServiceRequestType implements WireEnum {
  pickupChange('PICKUP_CHANGE'),
  driverChange('DRIVER_CHANGE'),
  scheduleChange('SCHEDULE_CHANGE'),
  driverLeave('DRIVER_LEAVE'),
  adminAssistance('ADMIN_ASSISTANCE'),
  other('OTHER');

  const ServiceRequestType(this.wire);
  @override
  final String wire;
}

/// Sort order of the driver search.
enum DriverSort implements WireEnum {
  nearest('NEAREST'),
  topRated('TOP_RATED'),
  lowestPrice('LOWEST_PRICE');

  const DriverSort(this.wire);
  @override
  final String wire;
}

enum VehicleStatus implements WireEnum {
  active('ACTIVE'),
  inactive('INACTIVE'),
  maintenance('MAINTENANCE');

  const VehicleStatus(this.wire);
  @override
  final String wire;
}

/// The papers a driver uploads to be verified.
enum DocumentType implements WireEnum {
  drivingLicence('DRIVING_LICENCE'),
  nationalId('NATIONAL_ID'),
  policeClearance('POLICE_CLEARANCE'),
  vehicleRegistration('VEHICLE_REGISTRATION'),
  vehicleInsurance('VEHICLE_INSURANCE');

  const DocumentType(this.wire);
  @override
  final String wire;
}

/// What the administrator decided about one uploaded document.
enum DocumentStatus implements WireEnum {
  pending('PENDING'),
  approved('APPROVED'),
  rejected('REJECTED');

  const DocumentStatus(this.wire);
  @override
  final String wire;
}

enum AssignmentStatus implements WireEnum {
  active('ACTIVE'),
  ended('ENDED');

  const AssignmentStatus(this.wire);
  @override
  final String wire;
}

enum PayoutStatus implements WireEnum {
  scheduled('SCHEDULED'),
  paid('PAID');

  const PayoutStatus(this.wire);
  @override
  final String wire;
}

/// What is happening when a driver presses SOS.
enum SosType implements WireEnum {
  accident('ACCIDENT'),
  breakdown('BREAKDOWN'),
  childUnwell('CHILD_UNWELL'),
  securityThreat('SECURITY_THREAT'),
  other('OTHER');

  const SosType(this.wire);
  @override
  final String wire;
}

enum SosStatus implements WireEnum {
  active('ACTIVE'),
  acknowledged('ACKNOWLEDGED'),
  resolved('RESOLVED'),
  cancelled('CANCELLED');

  const SosStatus(this.wire);
  @override
  final String wire;
}

/// The events sent on `/topic/trips/{tripId}` and, for the driver only,
/// on `/topic/trips/{tripId}/driver`.
enum TripEventType implements WireEnum {
  location('LOCATION'),
  tripStatus('TRIP_STATUS'),
  attendance('ATTENDANCE'),
  rosterChanged('ROSTER_CHANGED'),
  arrivalPrompt('ARRIVAL_PROMPT'),
  sosRaised('SOS_RAISED'),
  sosUpdated('SOS_UPDATED');

  const TripEventType(this.wire);
  @override
  final String wire;
}
