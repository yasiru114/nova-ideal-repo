import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/app_settings_controller.dart';
import '../../../controllers/auth_controller.dart';
import '../../../controllers/children_controller.dart';
import '../../../core/config/app_config.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student.dart';
import '../../common/app_card.dart';
import '../../common/choices.dart';
import '../../common/dialogs.dart';

/// The Account tab: profile, children, settings, help and sign out.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  static const _themeLabels = {
    ThemeChoice.system: 'System',
    ThemeChoice.light: 'Light',
    ThemeChoice.dark: 'Dark',
  };

  Future<void> _signOut(BuildContext context) async {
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

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final settings = context.watch<AppSettingsController>();
    final children = context.watch<ChildrenController>().children;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final navigator = Navigator.of(context);
    final divider = Divider(height: 1, indent: 52, color: palette.border);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        children: [
          Text(context.tr('Account'), style: theme.headlineSmall),
          const SizedBox(height: 12),
          AppCard(
            child: Row(
              children: [
                InitialsAvatar(name: user?.fullName, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user?.fullName ?? '', style: theme.titleMedium),
                      Text(
                        [
                          user?.phone,
                          context.tr(Labels.role(user?.role)),
                        ].whereType<String>().join(' · '),
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => navigator.pushNamed(Routes.editProfile),
                  child: Text(context.tr('Edit')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.fromLTRB(0, 6, 0, 4),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 4),
                  child: SectionHeader(
                    title: context.tr('My children'),
                    caps: true,
                    actionLabel: context.tr('+ Add child'),
                    onAction: () => navigator.pushNamed(Routes.childAdd),
                  ),
                ),
                if (children.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.tr('No children yet'),
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                  ),
                for (final child in children) _ChildRow(child: child),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                NavRow(
                  icon: Icons.settings_outlined,
                  title: context.tr('Account settings'),
                  onTap: () => navigator.pushNamed(Routes.editProfile),
                ),
                divider,
                NavRow(
                  icon: Icons.lock_outline_rounded,
                  title: context.tr('Change password'),
                  onTap: () => navigator.pushNamed(Routes.changePassword),
                ),
                divider,
                NavRow(
                  icon: Icons.event_seat_outlined,
                  title: context.tr('My seat requests'),
                  onTap: () => navigator.pushNamed(Routes.requests),
                ),
                divider,
                NavRow(
                  icon: Icons.event_busy_outlined,
                  title: context.tr('Absences'),
                  onTap: () => navigator.pushNamed(Routes.absences),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                NavRow(
                  icon: Icons.notifications_none_rounded,
                  title: context.tr('Notifications'),
                  value: context.tr('In the app'),
                  onTap: () => navigator.pushNamed(Routes.notificationSettings),
                ),
                divider,
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.dark_mode_outlined,
                            size: 22,
                            color: palette.link,
                          ),
                          const SizedBox(width: 14),
                          Text(
                            context.tr('Theme'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SegmentedTabs<ThemeChoice>(
                        values: ThemeChoice.values,
                        selected: settings.theme,
                        labelOf: (choice) => context.tr(_themeLabels[choice]!),
                        onChanged: context
                            .read<AppSettingsController>()
                            .setTheme,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                NavRow(
                  icon: Icons.support_agent_rounded,
                  title: context.tr('Help & support'),
                  onTap: () => navigator.pushNamed(Routes.help),
                ),
                divider,
                NavRow(
                  icon: Icons.description_outlined,
                  title: context.tr('Terms & conditions'),
                  onTap: () => navigator.pushNamed(Routes.terms),
                ),
                divider,
                NavRow(
                  icon: Icons.shield_outlined,
                  title: context.tr('Privacy policy'),
                  onTap: () => navigator.pushNamed(Routes.privacy),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => _signOut(context),
              style: TextButton.styleFrom(foregroundColor: palette.danger),
              icon: const Icon(Icons.logout_rounded, size: 20),
              label: Text(context.tr('Sign out')),
            ),
          ),
          Center(
            child: Text(
              context.tr('NovaSys version {version}', {
                'version': AppConfig.appVersion,
              }),
              style: theme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChildRow extends StatelessWidget {
  const _ChildRow({required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final driver = child.assignment?.driverName;
    return InkWell(
      onTap: () =>
          Navigator.of(context)
              .pushNamed(Routes.childProfile, arguments: child.id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              InitialsAvatar(name: child.fullName, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(child.firstName, style: theme.titleSmall),
                    Text(
                      [
                        if ((child.grade ?? '').isNotEmpty) child.grade!,
                        driver ?? context.tr('No driver yet'),
                      ].join(' · '),
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
