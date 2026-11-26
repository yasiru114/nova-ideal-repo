import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/app_settings_controller.dart';
import '../../../controllers/auth_controller.dart';
import '../../../controllers/driver_profile_controller.dart';
import '../../../core/config/app_config.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/app_card.dart';
import '../../common/choices.dart';
import '../payments/payouts_list.dart';
import '../widgets/driver_header.dart';

/// The driver's Account tab: profile, the van and the price, documents,
/// the payout account, settings, help and sign out.
class DriverAccountTab extends StatelessWidget {
  const DriverAccountTab({super.key});

  static const _themeLabels = {
    ThemeChoice.system: 'System',
    ThemeChoice.light: 'Light',
    ThemeChoice.dark: 'Dark',
  };

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final profile = context.watch<DriverProfileController>().profile;
    final settings = context.watch<AppSettingsController>();
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final navigator = Navigator.of(context);
    final divider = Divider(height: 1, indent: 52, color: palette.border);
    final bank = (profile?.bankName ?? '').trim();
    final rating = profile == null || profile.ratingCount == 0
        ? context.tr('No ratings yet')
        : '${Fmt.rating(profile.ratingAverage)} ★ (${profile.ratingCount})';
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        children: [
          Semantics(
            header: true,
            child: Text(context.tr('Account'), style: theme.headlineSmall),
          ),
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
                          context.tr(
                            profile?.isApproved ?? false
                                ? 'Verified driver'
                                : Labels.role(user?.role),
                          ),
                        ].whereType<String>().join(' · '),
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
                // At most a third of the screen, so "Edit" in large text
                // wraps and the name keeps its room.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width / 3,
                  ),
                  child: TextButton(
                    onPressed: () => navigator.pushNamed(Routes.editProfile),
                    child: Text(context.tr('Edit')),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SectionHeader(title: context.tr('My work'), caps: true),
                ),
                NavRow(
                  icon: Icons.airport_shuttle_outlined,
                  title: context.tr('My vehicle'),
                  value:
                      profile?.vehicle?.registrationNo ??
                      context.tr('Not added'),
                  onTap: () => navigator.pushNamed(Routes.driverVehicle),
                ),
                divider,
                NavRow(
                  icon: Icons.route_outlined,
                  title: context.tr('Price & route'),
                  value: profile?.pricePerKm == null
                      ? context.tr('Not set')
                      : context.tr('{amount}/km', {
                          'amount': Fmt.moneyShort(profile!.pricePerKm),
                        }),
                  onTap: () => navigator.pushNamed(Routes.driverPriceRoute),
                ),
                divider,
                NavRow(
                  icon: Icons.verified_user_outlined,
                  title: context.tr('Documents'),
                  value: context.tr(
                    Labels.verification(profile?.verificationStatus),
                  ),
                  onTap: () => navigator.pushNamed(Routes.driverDocuments),
                ),
                divider,
                NavRow(
                  icon: Icons.account_balance_outlined,
                  title: context.tr('Payout bank'),
                  value: bank.isEmpty
                      ? context.tr('Not added')
                      : '$bank ${maskedAccount(profile?.bankAccountNo)}',
                  onTap: () => navigator.pushNamed(Routes.driverBank),
                ),
                divider,
                NavRow(
                  icon: Icons.groups_outlined,
                  title: context.tr('My students'),
                  onTap: () => navigator.pushNamed(Routes.driverStudents),
                ),
                divider,
                NavRow(
                  icon: Icons.map_outlined,
                  title: context.tr('My route'),
                  onTap: () => navigator.pushNamed(Routes.driverRoute),
                ),
                divider,
                NavRow(
                  icon: Icons.star_outline_rounded,
                  title: context.tr('My ratings'),
                  value: rating,
                  onTap: () => navigator.pushNamed(Routes.driverRatings),
                ),
                divider,
                NavRow(
                  icon: Icons.event_busy_outlined,
                  title: context.tr("I can't drive"),
                  onTap: () => navigator.pushNamed(Routes.driverLeave),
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
              onPressed: () => confirmSignOut(context),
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
