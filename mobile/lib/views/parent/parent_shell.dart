import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/children_controller.dart';
import '../../controllers/notifications_controller.dart';
import '../../controllers/parent_nav_controller.dart';
import '../../controllers/payments_controller.dart';
import '../../controllers/requests_controller.dart';
import '../../controllers/rules_controller.dart';
import '../../controllers/tracking_controller.dart';
import '../../core/text/app_text.dart';
import '../../models/app_notification.dart';
import '../../models/enums.dart';
import '../common/load_on_start.dart';
import 'account/account_tab.dart';
import 'alerts/alerts_tab.dart';
import 'home/home_tab.dart';
import 'payments/payments_tab.dart';
import 'track/track_tab.dart';

/// The signed-in parent side: five tabs under a bottom navigation bar.
///
/// It also starts the data every tab needs (children, rules, requests,
/// invoices, notifications) and keeps live tracking pointed at the child
/// that is selected.
class ParentShell extends StatefulWidget {
  const ParentShell({super.key});

  @override
  State<ParentShell> createState() => _ParentShellState();
}

class _ParentShellState extends State<ParentShell>
    with WidgetsBindingObserver, LoadOnStart<ParentShell> {
  late final ChildrenController _children;
  late final TrackingController _tracking;
  late final NotificationsController _notifications;

  // Tabs are built the first time they are opened, so the map does not
  // load its tiles until the parent looks at it.
  final Set<ParentTab> _opened = {ParentTab.home};
  int? _trackedChildId;

  @override
  void initState() {
    super.initState();
    _children = context.read<ChildrenController>();
    _tracking = context.read<TrackingController>();
    _notifications = context.read<NotificationsController>();
    _children.addListener(_followSelectedChild);
    _notifications.onLive = _onLiveNotification;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void onStart() {
    context.read<RulesController>().load();
    context.read<RequestsController>().load();
    context.read<PaymentsController>().load();
    _notifications.start();
    _children.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _children.removeListener(_followSelectedChild);
    _notifications.onLive = null;
    super.dispose();
  }

  /// Live tracking always follows the child chosen on Home or Track.
  void _followSelectedChild() {
    final child = _children.selected;
    final id = child != null && child.hasDriver ? child.id : null;
    if (id == _trackedChildId) return;
    _trackedChildId = id;
    if (id == null) {
      _tracking.clear();
    } else {
      _tracking.watch(id);
    }
  }

  /// A live notification means something changed on the server; reload
  /// the data it is about so the screens do not show old information.
  void _onLiveNotification(AppNotification notification) {
    if (!mounted) return;
    switch (notification.type) {
      case NotificationType.request:
        context.read<RequestsController>().load();
        // An accepted request gives the child a driver.
        _children.load();
      case NotificationType.payment:
        context.read<PaymentsController>().load();
      case NotificationType.trip ||
          NotificationType.attendance ||
          NotificationType.absence:
        _tracking.refresh();
      default:
        break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tracking.resume();
      // Alerts sent while the app was in the background were missed.
      _notifications.load();
    } else if (state == AppLifecycleState.paused) {
      _tracking.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<ParentNavController>();
    final unread = context.watch<NotificationsController>().unreadCount;
    _opened.add(nav.tab);
    return PopScope(
      // Back on another tab returns to Home first, like most apps.
      canPop: nav.tab == ParentTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.goTo(ParentTab.home);
      },
      child: Scaffold(
        body: IndexedStack(
          index: nav.tab.index,
          children: [
            for (final tab in ParentTab.values)
              _opened.contains(tab) ? _tabView(tab) : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: nav.tab.index,
          onDestinationSelected: (index) => nav.goTo(ParentTab.values[index]),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: context.tr('Home'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.map_outlined),
              selectedIcon: const Icon(Icons.map_rounded),
              label: context.tr('Track'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: const Icon(Icons.account_balance_wallet_rounded),
              label: context.tr('Payments'),
            ),
            NavigationDestination(
              icon: _AlertsIcon(unread: unread, selected: false),
              selectedIcon: _AlertsIcon(unread: unread, selected: true),
              label: context.tr('Alerts'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline_rounded),
              selectedIcon: const Icon(Icons.person_rounded),
              label: context.tr('Account'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabView(ParentTab tab) => switch (tab) {
    ParentTab.home => const HomeTab(),
    ParentTab.track => const TrackTab(),
    ParentTab.payments => const PaymentsTab(),
    ParentTab.alerts => const AlertsTab(),
    ParentTab.account => const AccountTab(),
  };
}

/// The bell with the number of unread alerts on it.
class _AlertsIcon extends StatelessWidget {
  const _AlertsIcon({required this.unread, required this.selected});

  final int unread;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      selected ? Icons.notifications_rounded : Icons.notifications_outlined,
    );
    if (unread == 0) return icon;
    return Semantics(
      label: context.tr('{n} unread', {'n': unread}),
      child: Badge(label: Text(unread > 99 ? '99+' : '$unread'), child: icon),
    );
  }
}
