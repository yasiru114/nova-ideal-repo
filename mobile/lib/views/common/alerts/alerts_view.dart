import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/notifications_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/text/app_text.dart';
import '../../../models/app_notification.dart';
import '../app_card.dart';
import '../async_body.dart';
import '../buttons.dart';
import '../choices.dart';
import '../dialogs.dart';
import '../state_views.dart';
import 'alert_tile.dart';

/// Every notification, newest first, with filter chips. Shared by the
/// parent's Alerts tab and the driver's alerts screen.
///
/// Tapping a notification marks it as read and then calls [onOpen], which
/// each side supplies: it knows its own tabs and screens.
class AlertsView extends StatelessWidget {
  const AlertsView({super.key, required this.onOpen, this.showBack = false});

  final ValueChanged<AppNotification> onOpen;

  /// True when the list is a pushed screen and not a tab.
  final bool showBack;

  static const _filterLabels = {
    AlertFilter.all: 'All',
    AlertFilter.trips: 'Trips',
    AlertFilter.payments: 'Payments',
    AlertFilter.support: 'Support',
  };

  Future<void> _markAllRead(BuildContext context) async {
    final result = await context.read<NotificationsController>().markAllRead();
    if (!context.mounted) return;
    final error = result.error;
    if (error != null) showApiErrorSnack(context, error);
  }

  Future<void> _markRead(BuildContext context, AppNotification item) async {
    final error = await context.read<NotificationsController>().markRead(
      item.id,
    );
    if (error != null && context.mounted) showApiErrorSnack(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NotificationsController>();
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(showBack ? 10 : 20, 14, 12, 4),
            child: Row(
              children: [
                if (showBack) ...[
                  SquareIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: context.tr('Back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  // Side by side when both fit; with large text the
                  // button moves to a line of its own.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        context.tr('Notifications'),
                        style: theme.headlineSmall,
                      ),
                      TextButton(
                        onPressed:
                            controller.unreadCount == 0 || controller.busy
                            ? null
                            : () => _markAllRead(context),
                        child: Text(context.tr('Mark all read')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Row(
              children: [
                for (final filter in AlertFilter.values) ...[
                  ChoicePill(
                    label: context.tr(_filterLabels[filter]!),
                    selected: controller.filter == filter,
                    onTap: () => context
                        .read<NotificationsController>()
                        .setFilter(filter),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              loading: controller.loading,
              loaded: controller.loaded,
              error: controller.error,
              onRetry: context.read<NotificationsController>().load,
              isEmpty: controller.visible.isEmpty,
              empty: EmptyState(
                icon: Icons.notifications_none_rounded,
                title: controller.filter == AlertFilter.all
                    ? context.tr('No notifications yet')
                    : context.tr('Nothing here'),
                message: controller.filter == AlertFilter.all
                    ? context.tr(
                        'Trip updates, payment reminders and '
                        'replies from support appear here.',
                      )
                    : context.tr(
                        'There are no notifications of this kind. '
                        'Choose All to see everything.',
                      ),
              ),
              builder: (context) => _AlertList(
                items: controller.visible,
                onOpen: (item) {
                  _markRead(context, item);
                  onOpen(item);
                },
                onMarkRead: (item) => _markRead(context, item),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertList extends StatelessWidget {
  const _AlertList({
    required this.items,
    required this.onOpen,
    required this.onMarkRead,
  });

  final List<AppNotification> items;
  final ValueChanged<AppNotification> onOpen;
  final ValueChanged<AppNotification> onMarkRead;

  @override
  Widget build(BuildContext context) {
    final today = ColomboTime.today();
    bool isToday(AppNotification item) =>
        item.createdAt != null && ColomboTime.dayOf(item.createdAt!) == today;
    final recent = items.where(isToday).toList();
    final earlier = items.where((item) => !isToday(item)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        if (recent.isNotEmpty) ...[
          SectionHeader(title: context.tr('Today'), caps: true),
          for (final item in recent)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AlertTile(
                item: item,
                onTap: () => onOpen(item),
                onMarkRead: () => onMarkRead(item),
              ),
            ),
          const SizedBox(height: 16),
        ],
        if (earlier.isNotEmpty) ...[
          SectionHeader(title: context.tr('Earlier'), caps: true),
          for (final item in earlier)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AlertTile(
                item: item,
                onTap: () => onOpen(item),
                onMarkRead: () => onMarkRead(item),
              ),
            ),
        ],
      ],
    );
  }
}
