import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_notification.dart';
import '../../../models/enums.dart';
import '../app_card.dart';
import '../status_chip.dart';

/// One notification: icon by type, title, message, time and a red dot
/// while it is unread. The title and message come from the server.
class AlertTile extends StatelessWidget {
  const AlertTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onMarkRead,
  });

  final AppNotification item;
  final VoidCallback onTap;
  final VoidCallback onMarkRead;

  static (IconData, StatusTone) _look(NotificationType? type) => switch (type) {
    NotificationType.trip => (Icons.directions_bus_rounded, StatusTone.info),
    NotificationType.attendance => (
      Icons.how_to_reg_rounded,
      StatusTone.success,
    ),
    NotificationType.absence => (Icons.event_busy_rounded, StatusTone.warning),
    NotificationType.payment => (Icons.receipt_long_rounded, StatusTone.info),
    NotificationType.request => (Icons.event_seat_rounded, StatusTone.success),
    NotificationType.support => (Icons.support_agent_rounded, StatusTone.info),
    NotificationType.emergency => (
      Icons.warning_amber_rounded,
      StatusTone.danger,
    ),
    NotificationType.verification => (
      Icons.verified_user_outlined,
      StatusTone.info,
    ),
    NotificationType.system ||
    null => (Icons.campaign_outlined, StatusTone.neutral),
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final (icon, tone) = _look(item.type);
    final colors = toneColors(palette, tone);
    final unread = !item.read;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: colors.foreground),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title ?? '',
                  style: theme.titleSmall?.copyWith(
                    fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                if ((item.message ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(item.message!, style: theme.bodySmall),
                ],
                if (unread)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: onMarkRead,
                      child: Text(context.tr('Mark as read')),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Fmt.listTime(item.createdAt), style: theme.bodySmall),
              if (unread) ...[
                const SizedBox(height: 6),
                Semantics(
                  label: context.tr('Unread'),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: palette.coral,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
