import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import '../widgets/driver_header.dart';

/// Shown once the documents are approved while the account is not
/// complete yet: one more step before the driver can take students.
class ApprovedScreen extends StatelessWidget {
  const ApprovedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverProfileController>();
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final done = controller.setupStepsDone;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: context.read<DriverProfileController>().refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              const DriverHeader(),
              const SizedBox(height: 14),
              InfoBanner(
                tone: StatusTone.success,
                icon: Icons.verified_rounded,
                title: context.tr("You're approved"),
                message: context.tr(
                  'Your documents are verified. One more step before you '
                  'can take students.',
                ),
              ),
              const SizedBox(height: 14),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Next: finish your account'),
                      style: theme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr(
                        'Vehicle details · price per km · schools you '
                        'serve · your home point',
                      ),
                      style: theme.bodyMedium?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // A screen reader reads the sentence under the bar,
                    // so the bar itself is left out.
                    ExcludeSemantics(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: done / 4,
                          minHeight: 8,
                          backgroundColor: palette.neutralSoft,
                          color: palette.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr('{done} of 4 steps done', {'done': done}),
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Parents can find you and send seat requests as soon as '
                  'these four steps are saved.',
                ),
                style: theme.bodySmall,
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
              label: context.tr('Complete account'),
              icon: Icons.arrow_forward_rounded,
              onPressed: () =>
                  Navigator.of(context).pushNamed(Routes.driverSetup),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: context.read<DriverProfileController>().postponeSetup,
              child: Text(context.tr('Finish later')),
            ),
          ],
        ),
      ),
    );
  }
}
