import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../widgets/driver_header.dart';

/// Shown instead of the tabs while an administrator has suspended the
/// account: why, what it means, and what the driver can still do. The
/// server refuses trips and requests; this screen explains it.
class SuspendedScreen extends StatelessWidget {
  const SuspendedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<DriverProfileController>().profile;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final suspendedAt = profile?.suspendedAt;
    final reason = (profile?.suspensionReason ?? '').trim();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: context.read<DriverProfileController>().refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              DriverHeader(subtitle: profile?.vehicle?.registrationNo),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: palette.dangerSoft,
                  borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                  border: Border.all(color: palette.danger),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.block_rounded, size: 36, color: palette.danger),
                    const SizedBox(height: 10),
                    Semantics(
                      header: true,
                      child: Text(
                        context.tr('Your account is suspended'),
                        style: theme.titleLarge?.copyWith(
                          color: palette.danger,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      suspendedAt == null
                          ? context.tr('Suspended by a NovaSys admin')
                          : context.tr(
                              'Suspended by a NovaSys admin on {date}',
                              {
                                'date': Fmt.date(
                                  ColomboTime.dayOf(suspendedAt),
                                ),
                              },
                            ),
                      style: theme.bodyMedium?.copyWith(color: palette.danger),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(title: context.tr('Reason'), caps: true),
                    Text(
                      reason.isEmpty
                          ? context.tr(
                              'No reason was given. Contact support to '
                              'find out more.',
                            )
                          : reason,
                      style: theme.bodyLarge,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(
                      title: context.tr('While suspended'),
                      caps: true,
                    ),
                    _Point(
                      icon: Icons.do_not_disturb_on_outlined,
                      text: context.tr(
                        "You can't start trips or accept requests",
                      ),
                    ),
                    _Point(
                      icon: Icons.airport_shuttle_outlined,
                      text: context.tr(
                        'Your students ride with a standby driver',
                      ),
                    ),
                    _Point(
                      icon: Icons.payments_outlined,
                      text: context.tr(
                        'Payments already collected are still paid to you',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Pull down to check again after an admin lifts the '
                  'suspension.',
                ),
                style: theme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              label: context.tr('Contact support'),
              icon: Icons.support_agent_rounded,
              onPressed: () => Navigator.of(context).pushNamed(Routes.help),
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              label: context.tr('View my documents'),
              icon: Icons.description_outlined,
              onPressed: () =>
                  Navigator.of(context).pushNamed(Routes.driverDocuments),
            ),
            const SizedBox(height: 2),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pushNamed(Routes.driverPayments),
              child: Text(context.tr('View my payments')),
            ),
          ],
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: palette.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
