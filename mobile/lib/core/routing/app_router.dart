import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../views/auth/auth_gate.dart';
import '../../views/auth/register_screen.dart';
import '../../views/auth/role_screen.dart';
import '../../views/auth/sign_in_screen.dart';
import '../../views/common/account/change_password_screen.dart';
import '../../views/common/account/edit_profile_screen.dart';
import '../../views/common/account/legal_screen.dart';
import '../../views/common/account/notification_settings_screen.dart';
import '../../views/common/fallback_screens.dart';
import '../../views/common/pick_location_screen.dart';
import '../../views/common/support/assistant_chat_screen.dart';
import '../../views/common/support/help_screen.dart';
import '../../views/common/support/ticket_detail_screen.dart';
import '../../views/common/support/ticket_form_screen.dart';
import '../../views/driver/account/bank_screen.dart';
import '../../views/driver/account/price_route_screen.dart';
import '../../views/driver/account/vehicle_screen.dart';
import '../../views/driver/alerts/driver_alerts_screen.dart';
import '../../views/driver/leave/leave_screen.dart';
import '../../views/driver/leave/leave_status_screen.dart';
import '../../views/driver/payments/driver_payments_view.dart';
import '../../views/driver/ratings/ratings_screen.dart';
import '../../views/driver/setup/setup_screen.dart';
import '../../views/driver/sos/sos_screen.dart';
import '../../views/driver/sos/sos_status_screen.dart';
import '../../views/driver/students/route_screen.dart';
import '../../views/driver/students/students_screen.dart';
import '../../views/driver/trip/handover_screen.dart';
import '../../views/driver/trip/route_preview_screen.dart';
import '../../views/driver/trip/school_drop_off_screen.dart';
import '../../views/driver/trip/trip_screen.dart';
import '../../views/driver/verification/documents_screen.dart';
import '../../views/parent/absence/absence_recorded_screen.dart';
import '../../views/parent/absence/absences_screen.dart';
import '../../views/parent/absence/mark_absent_screen.dart';
import '../../views/parent/attendance/attendance_screen.dart';
import '../../views/parent/children/child_form_screen.dart';
import '../../views/parent/children/child_profile_screen.dart';
import '../../views/parent/children/children_screen.dart';
import '../../views/parent/drivers/driver_profile_screen.dart';
import '../../views/parent/drivers/find_driver_screen.dart';
import '../../views/parent/drivers/request_seat_screen.dart';
import '../../views/parent/drivers/request_status_screen.dart';
import '../../views/parent/drivers/requests_screen.dart';
import '../../views/parent/payments/checkout_screen.dart';
import '../../views/parent/payments/payment_result_screen.dart';
import '../../views/parent/payments/receipt_screen.dart';
import 'routes.dart';

/// Turns a route name and its arguments into a screen.
///
/// This is the one table of "name -> screen" in the app. A name that is
/// not listed, or arguments of the wrong type, lead to the not-found
/// screen instead of a crash.
class AppRouter {
  const AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final screen = _screenFor(settings.name, settings.arguments);
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => screen ?? const NotFoundScreen(),
    );
  }

  /// What is on screen when the app opens. In a browser the address bar
  /// may hold the name of a screen (a reloaded tab, a pasted link).
  /// Screens need a signed-in session and their arguments, so the app
  /// always starts at the gate; an address that is not a screen at all
  /// gets the not-found screen on top of it.
  static List<Route<dynamic>> onGenerateInitialRoutes(String initialRoute) => [
    onGenerateRoute(const RouteSettings(name: Routes.root)),
    if (!Routes.all.contains(initialRoute))
      onGenerateRoute(RouteSettings(name: initialRoute)),
  ];

  static Widget? _screenFor(String? name, Object? args) {
    switch (name) {
      case Routes.root:
        return const AuthGate();

      // Signing in and registering.
      case Routes.role:
        return const RoleScreen();
      case Routes.register:
        return args is UserRole ? RegisterScreen(role: args) : null;
      case Routes.signIn:
        return const SignInScreen();

      // Parent: children.
      case Routes.children:
        return const ChildrenScreen();
      case Routes.childAdd:
        return const ChildFormScreen();
      case Routes.childEdit:
        return args is int ? ChildFormScreen(studentId: args) : null;
      case Routes.childProfile:
        return args is int ? ChildProfileScreen(studentId: args) : null;
      case Routes.pickLocation:
        return args is PickLocationArgs
            ? PickLocationScreen(initial: args.initial, purpose: args.purpose)
            : const PickLocationScreen();

      // Parent: finding a driver.
      case Routes.findDriver:
        return args is int ? FindDriverScreen(studentId: args) : null;
      case Routes.driverProfile:
        return args is DriverArgs ? DriverProfileScreen(args: args) : null;
      case Routes.requestSeat:
        return args is DriverArgs ? RequestSeatScreen(args: args) : null;
      case Routes.requestStatus:
        return args is int ? RequestStatusScreen(requestId: args) : null;
      case Routes.requests:
        return const RequestsScreen();

      // Parent: absences.
      case Routes.markAbsent:
        return MarkAbsentScreen(studentId: args is int ? args : null);
      case Routes.absenceRecorded:
        return args is int ? AbsenceRecordedScreen(absenceId: args) : null;
      case Routes.absences:
        return const AbsencesScreen();

      // Parent: payments.
      case Routes.checkout:
        return args is int ? CheckoutScreen(invoiceId: args) : null;
      case Routes.paymentResult:
        return args is PaymentResultArgs
            ? PaymentResultScreen(args: args)
            : null;
      case Routes.receipt:
        return args is int ? ReceiptScreen(paymentId: args) : null;

      // Parent: trip history.
      case Routes.attendance:
        return args is int ? AttendanceScreen(studentId: args) : null;

      // Driver: account, verification and setup.
      case Routes.driverAlerts:
        return const DriverAlertsScreen();
      case Routes.driverDocuments:
        return const DocumentsScreen();
      case Routes.driverSetup:
        return const SetupScreen();
      case Routes.driverVehicle:
        return const VehicleScreen();
      case Routes.driverPriceRoute:
        return const PriceRouteScreen();
      case Routes.driverBank:
        return const BankScreen();
      case Routes.driverRatings:
        return const RatingsScreen();

      // Driver: students, route and trips.
      case Routes.driverStudents:
        return const StudentsScreen();
      case Routes.driverRoute:
        return RouteScreen(initial: args is TripType ? args : null);
      case Routes.driverTrip:
        return args is int ? TripScreen(tripId: args) : null;
      case Routes.driverTripRoute:
        return args is int ? RoutePreviewScreen(tripId: args) : null;
      case Routes.driverSchoolDropOff:
        return args is TripStopArgs ? SchoolDropOffScreen(args: args) : null;
      case Routes.driverHandover:
        return args is HandoverArgs ? HandoverScreen(args: args) : null;
      case Routes.driverSos:
        return args is int ? SosScreen(tripId: args) : null;
      case Routes.driverSosStatus:
        return const SosStatusScreen();

      // Driver: payments and leave.
      case Routes.driverPayments:
        return const DriverPaymentsScreen();
      case Routes.driverLeave:
        return const LeaveScreen();
      case Routes.driverLeaveStatus:
        return args is String ? LeaveStatusScreen(ticketRef: args) : null;

      // Shared by parents and drivers.
      case Routes.help:
        return const HelpScreen();
      case Routes.ticketNew:
        return args is TicketFormArgs ? TicketFormScreen(args: args) : null;
      case Routes.ticketDetail:
        return args is String ? TicketDetailScreen(ticketRef: args) : null;
      case Routes.assistant:
        return const AssistantChatScreen();
      case Routes.editProfile:
        return const EditProfileScreen();
      case Routes.changePassword:
        return const ChangePasswordScreen();
      case Routes.notificationSettings:
        return const NotificationSettingsScreen();
      case Routes.terms:
        return const LegalScreen(page: LegalPage.terms);
      case Routes.privacy:
        return const LegalScreen(page: LegalPage.privacy);
    }
    return null;
  }
}
