import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../controllers/notifications_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/choices.dart';
import '../../common/dialogs.dart';

/// Asks before signing out, then ends the session.
Future<void> confirmSignOut(BuildContext context) async {
  final auth = context.read<AuthController>();
  final confirmed = await confirmDialog(
    context,
    title: context.tr('Sign out?'),
    message: context.tr('You will need your password to sign in again.'),
    confirmLabel: context.tr('Sign out'),
    danger: true,
  );
  if (confirmed) await auth.signOut();
}

/// The bell that opens the driver's alerts, with the unread count on it.
class BellButton extends StatelessWidget {
  const BellButton({super.key, this.color});

  /// The icon colour; the theme's by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationsController>().unreadCount;
    final label = unread == 0
        ? context.tr('Notifications')
        : context.tr('Notifications, {n} unread', {'n': unread});
    final icon = Icon(Icons.notifications_outlined, color: color);
    void openAlerts() => Navigator.of(context).pushNamed(Routes.driverAlerts);
    return Semantics(
      button: true,
      label: label,
      // Named here as well, so a screen reader can press the button.
      onTap: openAlerts,
      excludeSemantics: true,
      child: Tooltip(
        message: context.tr('Notifications'),
        excludeFromSemantics: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: openAlerts,
          child: SizedBox(
            width: AppSizes.tapTarget,
            height: AppSizes.tapTarget,
            child: Center(
              child: unread == 0
                  ? icon
                  : Badge(
                      label: Text(unread > 99 ? '99+' : '$unread'),
                      child: icon,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The top of the screens a driver sees before the tabs are unlocked
/// (verification, under review, suspended): who is signed in, the bell
/// and a way out.
class DriverHeader extends StatelessWidget {
  const DriverHeader({super.key, this.subtitle});

  /// A second line under the name, for example the number plate.
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Row(
      children: [
        InitialsAvatar(name: user?.fullName, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if ((subtitle ?? '').isNotEmpty)
                Text(subtitle!, style: theme.bodySmall),
              Text(
                user?.fullName ?? '',
                style: theme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const BellButton(),
        TextButton(
          onPressed: () => confirmSignOut(context),
          style: TextButton.styleFrom(foregroundColor: palette.link),
          child: Text(context.tr('Sign out')),
        ),
      ],
    );
  }
}
