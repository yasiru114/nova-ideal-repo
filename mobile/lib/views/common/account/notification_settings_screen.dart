import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../app_card.dart';
import '../app_top_bar.dart';
import '../status_chip.dart';

/// Explains how this version notifies the user. There is nothing to switch
/// here yet, and the screen says so instead of showing switches that do
/// nothing.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: context.tr('Notifications'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _Channel(
                  icon: Icons.notifications_active_outlined,
                  title: context.tr('In the app'),
                  detail: context.tr(
                    'Alerts arrive live while the app is '
                    'open and are kept under Alerts.',
                  ),
                  state: context.tr('On'),
                  tone: StatusTone.success,
                ),
                Divider(height: 1, color: context.palette.border),
                _Channel(
                  icon: Icons.phonelink_ring_outlined,
                  title: context.tr('Push notifications'),
                  detail: context.tr(
                    'Alerts while the app is closed are not '
                    'part of this version.',
                  ),
                  state: context.tr('Not available'),
                  tone: StatusTone.neutral,
                ),
                Divider(height: 1, color: context.palette.border),
                _Channel(
                  icon: Icons.sms_outlined,
                  title: context.tr('SMS'),
                  detail: context.tr(
                    'Text messages are not part of this '
                    'version.',
                  ),
                  state: context.tr('Not available'),
                  tone: StatusTone.neutral,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          InfoBanner(
            tone: StatusTone.info,
            title: context.tr('What you are told about'),
            message: context.tr(
              'Trip start, pickup and drop-off, the van '
              'getting close, absences, seat requests, invoices and '
              'payments, replies from support, and emergencies.',
            ),
          ),
        ],
      ),
    );
  }
}

class _Channel extends StatelessWidget {
  const _Channel({
    required this.icon,
    required this.title,
    required this.detail,
    required this.state,
    required this.tone,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String state;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: context.palette.link),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.titleSmall),
                const SizedBox(height: 2),
                Text(detail, style: theme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(label: state, tone: tone),
        ],
      ),
    );
  }
}
