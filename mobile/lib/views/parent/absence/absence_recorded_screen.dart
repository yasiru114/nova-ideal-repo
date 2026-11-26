import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/absences_controller.dart';
import '../../../controllers/children_controller.dart';
import '../../../controllers/parent_nav_controller.dart';
import '../../../controllers/tracking_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/absence.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/dialogs.dart';
import '../../common/fallback_screens.dart';
import '../../common/status_chip.dart';
import 'absence_text.dart';

/// Asks before withdrawing an absence, then withdraws it. Shared by the
/// confirmation screen and the absence list. Returns true when restored.
Future<bool> restoreTrip(BuildContext context, Absence absence) async {
  final absences = context.read<AbsencesController>();
  final tracking = context.read<TrackingController>();
  final confirmed = await confirmDialog(
    context,
    title: context.tr('Restore this trip?'),
    message: context.tr(
      '{name} will be expected on the van again and the '
      'driver is told.',
      {'name': Fmt.firstName(absence.studentName)},
    ),
    confirmLabel: context.tr('Restore trip'),
    cancelLabel: context.tr('Keep absence'),
  );
  if (!confirmed) return false;
  final result = await absences.withdraw(absence.id);
  tracking.refresh();
  if (!context.mounted) return result.ok;
  final error = result.error;
  if (error != null) {
    showApiErrorSnack(context, error);
  } else if (result.ok) {
    showSuccessSnack(context, context.tr('Trip restored'));
  }
  return result.ok;
}

/// The confirmation after reporting an absence, with "Restore trip" while
/// the server still allows the absence to be withdrawn.
class AbsenceRecordedScreen extends StatelessWidget {
  const AbsenceRecordedScreen({super.key, required this.absenceId});

  final int absenceId;

  void _backToHome(BuildContext context) {
    context.read<ParentNavController>().goTo(ParentTab.home);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AbsencesController>();
    final absence = controller.byId(absenceId);
    if (absence == null) {
      return NotFoundScreen(
        message: context.tr('This absence could not be found.'),
      );
    }
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final restored = !absence.isActive;
    final child = context.watch<ChildrenController>().byId(
      absence.studentId ?? -1,
    );
    final driver = Fmt.firstName(child?.assignment?.driverName);
    return AppPage(
      title: context.tr('Mark absent'),
      bottomBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton(
            label: context.tr('Back to home'),
            onPressed: () => _backToHome(context),
          ),
          if (absence.isActive && absence.canCancel) ...[
            const SizedBox(height: 10),
            SecondaryButton(
              label: context.tr('Restore trip'),
              busy: controller.busy,
              onPressed: () => restoreTrip(context, absence),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
        children: [
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: restored ? palette.successSoft : palette.coralSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                restored
                    ? Icons.event_available_rounded
                    : Icons.event_busy_rounded,
                size: 34,
                color: restored ? palette.success : palette.coral,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            restored
                ? context.tr('Trip restored')
                : context.tr('Absence recorded'),
            textAlign: TextAlign.center,
            style: theme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            AbsenceText.summary(context, absence),
            textAlign: TextAlign.center,
            style: theme.bodyLarge?.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            restored
                ? context.tr('{name} travels as usual.', {
                    'name': Fmt.firstName(absence.studentName),
                  })
                : driver.isEmpty
                ? context.tr('The driver has been notified.')
                : context.tr('Driver {name} has been notified.', {
                    'name': driver,
                  }),
            textAlign: TextAlign.center,
            style: theme.bodyLarge?.copyWith(color: palette.textSecondary),
          ),
          if ((absence.reason ?? '').isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              context.tr('Reason: {reason}', {'reason': absence.reason}),
              textAlign: TextAlign.center,
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
          ],
          const SizedBox(height: 18),
          if (!restored)
            InfoBanner(
              tone: StatusTone.neutral,
              message: absence.canCancel
                  ? context.tr(
                      'You can restore this until the cutoff time. '
                      'After that, contact support for changes.',
                    )
                  : context.tr(
                      'The cutoff time has passed, so this absence '
                      'can no longer be changed in the app. Contact support '
                      'for changes.',
                    ),
            ),
        ],
      ),
    );
  }
}
