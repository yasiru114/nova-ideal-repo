import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/alert_links.dart';
import '../../../controllers/parent_nav_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../models/app_notification.dart';
import '../../../models/enums.dart';
import '../../common/alerts/alerts_view.dart';

/// The parent's Alerts tab. The list itself is shared with the driver
/// side; this file only says where each kind of alert leads for a parent.
class AlertsTab extends StatelessWidget {
  const AlertsTab({super.key});

  /// Opens what the notification is about.
  void _open(BuildContext context, AppNotification item) {
    final nav = context.read<ParentNavController>();
    final navigator = Navigator.of(context);
    final target = alertTarget(item, UserRole.parent);
    switch (target.destination) {
      case AlertDestination.ticket:
        navigator.pushNamed(Routes.ticketDetail, arguments: target.ticketRef);
      case AlertDestination.help:
        navigator.pushNamed(Routes.help);
      case AlertDestination.parentHome:
        nav.goTo(ParentTab.home);
      case AlertDestination.parentTrack:
        nav.goTo(ParentTab.track);
      case AlertDestination.parentPayments:
        nav.goTo(ParentTab.payments);
      case AlertDestination.parentAbsences:
        navigator.pushNamed(Routes.absences);
      case AlertDestination.parentRequest:
        navigator.pushNamed(Routes.requestStatus, arguments: target.id);
      case AlertDestination.parentChild:
        navigator.pushNamed(Routes.childProfile, arguments: target.id);
      default:
        // Nothing to open: the alert has only been marked as read.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertsView(onOpen: (item) => _open(context, item));
  }
}
