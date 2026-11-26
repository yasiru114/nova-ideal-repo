import '../../models/billing.dart';
import '../../models/enums.dart';
import '../../models/geo_point.dart';

/// The name of every screen that is opened with `Navigator.pushNamed`.
/// The comment after each name says what `arguments` it expects;
/// `app_router.dart` turns the name and arguments into the screen.
class Routes {
  const Routes._();

  /// The auth gate: splash, welcome or the signed-in shell.
  static const String root = '/';

  // Signing in and registering.
  static const String role = '/auth/role';
  static const String register = '/auth/register'; // UserRole
  static const String signIn = '/auth/sign-in';

  // Parent: children.
  static const String children = '/children';
  static const String childAdd = '/children/add';
  static const String childEdit = '/children/edit'; // int studentId
  static const String childProfile = '/children/profile'; // int studentId
  static const String pickLocation = '/pick-location'; // PickLocationArgs

  // Parent: finding a driver.
  static const String findDriver = '/drivers'; // int studentId
  static const String driverProfile = '/drivers/profile'; // DriverArgs
  static const String requestSeat = '/requests/new'; // DriverArgs
  static const String requestStatus = '/requests/status'; // int requestId
  static const String requests = '/requests';

  // Parent: absences.
  static const String markAbsent = '/absences/new'; // int? studentId
  static const String absenceRecorded = '/absences/recorded'; // int absenceId
  static const String absences = '/absences';

  // Parent: payments.
  static const String checkout = '/payments/checkout'; // int invoiceId
  static const String paymentResult = '/payments/result'; // PaymentResultArgs
  static const String receipt = '/payments/receipt'; // int paymentId

  // Parent: trip history.
  static const String attendance = '/attendance'; // int studentId

  // Driver: account, verification and setup.
  static const String driverAlerts = '/driver/alerts';
  static const String driverDocuments = '/driver/documents';
  static const String driverSetup = '/driver/setup';
  static const String driverVehicle = '/driver/vehicle';
  static const String driverPriceRoute = '/driver/price-route';
  static const String driverBank = '/driver/bank';
  static const String driverRatings = '/driver/ratings';

  // Driver: students, route and trips.
  static const String driverStudents = '/driver/students';
  static const String driverRoute = '/driver/route'; // TripType? first tab
  static const String driverTrip = '/driver/trip'; // int tripId
  static const String driverTripRoute = '/driver/trip/route'; // int tripId
  static const String driverSchoolDropOff = '/driver/trip/school'; // TripStopArgs
  static const String driverHandover = '/driver/trip/handover'; // HandoverArgs
  static const String driverSos = '/driver/sos'; // int tripId
  static const String driverSosStatus = '/driver/sos/status';

  // Driver: payments and leave.
  static const String driverPayments = '/driver/payments';
  static const String driverLeave = '/driver/leave';
  static const String driverLeaveStatus = '/driver/leave/status'; // String ref

  // Shared by parents and drivers.
  static const String help = '/help';
  static const String ticketNew = '/help/tickets/new'; // TicketFormArgs
  static const String ticketDetail = '/help/tickets/detail'; // String ref
  static const String assistant = '/help/assistant';
  static const String editProfile = '/account/profile';
  static const String changePassword = '/account/password';
  static const String notificationSettings = '/account/notifications';
  static const String terms = '/legal/terms';
  static const String privacy = '/legal/privacy';

  /// Every name above. Used to tell a real screen from a mistyped web
  /// address; add new names here too.
  static const Set<String> all = {
    root,
    role,
    register,
    signIn,
    children,
    childAdd,
    childEdit,
    childProfile,
    pickLocation,
    findDriver,
    driverProfile,
    requestSeat,
    requestStatus,
    requests,
    markAbsent,
    absenceRecorded,
    absences,
    checkout,
    paymentResult,
    receipt,
    attendance,
    driverAlerts,
    driverDocuments,
    driverSetup,
    driverVehicle,
    driverPriceRoute,
    driverBank,
    driverRatings,
    driverStudents,
    driverRoute,
    driverTrip,
    driverTripRoute,
    driverSchoolDropOff,
    driverHandover,
    driverSos,
    driverSosStatus,
    driverPayments,
    driverLeave,
    driverLeaveStatus,
    help,
    ticketNew,
    ticketDetail,
    assistant,
    editProfile,
    changePassword,
    notificationSettings,
    terms,
    privacy,
  };
}

/// Arguments of [Routes.driverProfile] and [Routes.requestSeat].
class DriverArgs {
  const DriverArgs({required this.driverId, required this.studentId});

  final int driverId;

  /// The child the seat is for; distances and the fee depend on it.
  final int studentId;
}

/// What the point chosen on [Routes.pickLocation] is for; it decides the
/// words on the screen.
enum PickLocationPurpose {
  /// Where the van stops for a child (parent).
  pickup,

  /// Where the driver starts from each morning (driver).
  driverHome,
}

/// Arguments of [Routes.pickLocation]. The screen returns a [GeoPoint].
class PickLocationArgs {
  const PickLocationArgs({
    this.initial,
    this.purpose = PickLocationPurpose.pickup,
  });

  /// Where the pin starts, if a point was chosen before.
  final GeoPoint? initial;
  final PickLocationPurpose purpose;
}

/// Arguments of [Routes.driverSchoolDropOff]: a school stop of a trip.
class TripStopArgs {
  const TripStopArgs({required this.tripId, required this.stopKey});

  final int tripId;

  /// The stop's key in the trip, for example `S:2`.
  final String stopKey;
}

/// Arguments of [Routes.driverHandover]: one child being handed over at
/// home on an afternoon trip.
class HandoverArgs {
  const HandoverArgs({required this.tripId, required this.studentId});

  final int tripId;
  final int studentId;
}

/// Arguments of [Routes.ticketNew].
class TicketFormArgs {
  const TicketFormArgs({
    required this.kind,
    this.requestType,
    this.category,
    this.subject,
    this.message,
  });

  final TicketKind kind;

  /// Pre-selected type of a service request.
  final ServiceRequestType? requestType;

  /// Pre-selected category of a complaint.
  final String? category;
  final String? subject;
  final String? message;
}

/// Arguments of [Routes.paymentResult].
class PaymentResultArgs {
  const PaymentResultArgs({required this.payment, required this.invoiceId});

  /// The attempt that was just made: confirmed or failed.
  final Payment payment;

  /// The invoice it was for, so "Try again" can reopen the checkout.
  final int invoiceId;
}
