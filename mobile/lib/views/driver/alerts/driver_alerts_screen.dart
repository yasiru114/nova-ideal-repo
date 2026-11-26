import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/alert_links.dart';
import '../../../controllers/driver_nav_controller.dart';
import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/notifications_controller.dart';
import '../../../controllers/support_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../models/app_notification.dart';
import '../../../models/enums.dart';
import '../../common/alerts/alerts_view.dart';
import '../../common/load_on_start.dart';

/// The driver's alerts, opened with the bell. The list itself is shared
/// with the parent side; this file says where each alert leads for a
/// driver.
class DriverAlertsScreen extends StatefulWidget {
  const DriverAlertsScreen({super.key});

  @override
  State<DriverAlertsScreen> createState() => _DriverAlertsScreenState();
}

class _DriverAlertsScreenState extends State<DriverAlertsScreen>
    with LoadOnStart<DriverAlertsScreen> {
  @override
  void onStart() {
    final notifications = context.read<NotificationsController>();
    if (!notifications.loaded && !notifications.loading) notifications.load();
  }

  /// Opens what the notification is about.
  void _open(AppNotification item) {
    final navigator = Navigator.of(context);
    final target = alertTarget(item, UserRole.driver);
    final stage = context.read<DriverProfileController>().stage;
    // The tabs only exist once the account is verified and not suspended.
    final hasTabs = stage == DriverStage.active;

    void showTab(DriverTab tab) {
      if (hasTabs) context.read<DriverNavController>().goTo(tab);
      navigator.popUntil((route) => route.isFirst);
    }

    switch (target.destination) {
      case AlertDestination.ticket:
        final ref = target.ticketRef!;
        final ticket = context.read<SupportController>().byRef(ref);
        // A leave request has its own status screen.
        final isLeave = ticket?.requestType == ServiceRequestType.driverLeave;
        navigator.pushNamed(
          isLeave ? Routes.driverLeaveStatus : Routes.ticketDetail,
          arguments: ref,
        );
      case AlertDestination.help:
        navigator.pushNamed(Routes.help);
      case AlertDestination.driverToday:
        showTab(DriverTab.today);
      case AlertDestination.driverTrip:
        if (hasTabs) {
          navigator.pushNamed(Routes.driverTrip, arguments: target.id);
        } else {
          showTab(DriverTab.today);
        }
      case AlertDestination.driverRequests:
        showTab(DriverTab.requests);
      case AlertDestination.driverPayments:
        // Payments stay open to a suspended driver, as a pushed screen.
        if (hasTabs) {
          showTab(DriverTab.payments);
        } else {
          navigator.pushNamed(Routes.driverPayments);
        }
      case AlertDestination.driverSos:
        navigator.pushNamed(Routes.driverSosStatus);
      case AlertDestination.driverDocuments:
        // Before approval the first screen already is the document list.
        if (stage == DriverStage.documents ||
            stage == DriverStage.underReview) {
          navigator.popUntil((route) => route.isFirst);
        } else {
          navigator.pushNamed(Routes.driverDocuments);
        }
      case AlertDestination.driverAccount:
        showTab(DriverTab.account);
      case AlertDestination.driverRatings:
        navigator.pushNamed(Routes.driverRatings);
      case AlertDestination.driverStudents:
        navigator.pushNamed(Routes.driverStudents);
      default:
        // Nothing to open: the alert has only been marked as read.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: AlertsView(onOpen: _open, showBack: true));
  }
}
