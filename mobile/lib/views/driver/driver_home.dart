import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/driver_nav_controller.dart';
import '../../controllers/driver_requests_controller.dart';
import '../../core/text/app_text.dart';
import 'account/driver_account_tab.dart';
import 'payments/driver_payments_view.dart';
import 'requests/driver_requests_tab.dart';
import 'today/today_tab.dart';

/// The four tabs of a verified driver under a bottom navigation bar.
class DriverHome extends StatefulWidget {
  const DriverHome({super.key});

  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  // Tabs are built the first time they are opened.
  final Set<DriverTab> _opened = {DriverTab.today};

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<DriverNavController>();
    final pending = context.watch<DriverRequestsController>().pendingCount;
    _opened.add(nav.tab);
    return PopScope(
      // Back on another tab returns to Today first, like most apps.
      canPop: nav.tab == DriverTab.today,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.goTo(DriverTab.today);
      },
      child: Scaffold(
        body: IndexedStack(
          index: nav.tab.index,
          children: [
            for (final tab in DriverTab.values)
              _opened.contains(tab) ? _tabView(tab) : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: nav.tab.index,
          onDestinationSelected: (index) => nav.goTo(DriverTab.values[index]),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.today_outlined),
              selectedIcon: const Icon(Icons.today_rounded),
              label: context.tr('Today'),
            ),
            NavigationDestination(
              icon: _RequestsIcon(pending: pending, selected: false),
              selectedIcon: _RequestsIcon(pending: pending, selected: true),
              label: context.tr('Requests'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: const Icon(Icons.account_balance_wallet_rounded),
              label: context.tr('Payments'),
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

  Widget _tabView(DriverTab tab) => switch (tab) {
    DriverTab.today => const TodayTab(),
    DriverTab.requests => const DriverRequestsTab(),
    DriverTab.payments => const SafeArea(
      bottom: false,
      child: DriverPaymentsView(),
    ),
    DriverTab.account => const DriverAccountTab(),
  };
}

/// The Requests icon with the number of requests waiting for an answer.
class _RequestsIcon extends StatelessWidget {
  const _RequestsIcon({required this.pending, required this.selected});

  final int pending;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      selected ? Icons.person_add_alt_1_rounded : Icons.person_add_alt_outlined,
    );
    if (pending == 0) return icon;
    return Semantics(
      label: context.tr('{n} new', {'n': pending}),
      child: Badge(
        label: Text(pending > 99 ? '99+' : '$pending'),
        child: icon,
      ),
    );
  }
}
