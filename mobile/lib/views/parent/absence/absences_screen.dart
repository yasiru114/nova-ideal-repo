import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/absences_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../models/absence.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/buttons.dart';
import '../../common/load_on_start.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'absence_recorded_screen.dart';
import 'absence_text.dart';

/// Upcoming and past absences, with "Restore trip" where still allowed.
class AbsencesScreen extends StatefulWidget {
  const AbsencesScreen({super.key});

  @override
  State<AbsencesScreen> createState() => _AbsencesScreenState();
}

class _AbsencesScreenState extends State<AbsencesScreen>
    with LoadOnStart<AbsencesScreen> {
  @override
  void onStart() => context.read<AbsencesController>().load();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AbsencesController>();
    final upcoming = controller.upcoming;
    final past = controller.past;
    return AppPage(
      title: context.tr('Absences'),
      bottomBar: PrimaryButton(
        label: context.tr('Mark absent'),
        icon: Icons.event_busy_rounded,
        onPressed: () => Navigator.of(context).pushNamed(Routes.markAbsent),
      ),
      body: AsyncBody(
        loading: controller.loading,
        loaded: controller.loaded,
        error: controller.error,
        onRetry: context.read<AbsencesController>().load,
        isEmpty: controller.absences.isEmpty,
        empty: EmptyState(
          icon: Icons.event_available_outlined,
          title: context.tr('No absences'),
          message: context.tr(
            'When your child will not travel, mark the '
            'trip absent so the driver does not wait.',
          ),
        ),
        builder: (context) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (upcoming.isNotEmpty) ...[
              SectionHeader(title: context.tr('Upcoming'), caps: true),
              for (final absence in upcoming) ...[
                const SizedBox(height: 8),
                _AbsenceCard(absence: absence, busy: controller.busy),
              ],
              const SizedBox(height: 18),
            ],
            if (past.isNotEmpty) ...[
              SectionHeader(title: context.tr('Earlier'), caps: true),
              for (final absence in past) ...[
                const SizedBox(height: 8),
                _AbsenceCard(absence: absence, busy: controller.busy),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _AbsenceCard extends StatelessWidget {
  const _AbsenceCard({required this.absence, required this.busy});

  final Absence absence;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final reason = (absence.reason ?? '').trim();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  AbsenceText.summary(context, absence),
                  style: theme.titleSmall,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                label: absence.isActive
                    ? context.tr('Absent')
                    : context.tr('Restored'),
                tone: absence.isActive
                    ? StatusTone.warning
                    : StatusTone.neutral,
              ),
            ],
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(reason, style: theme.bodySmall),
          ],
          if (absence.isActive && absence.canCancel) ...[
            const SizedBox(height: 10),
            SecondaryButton(
              label: context.tr('Restore trip'),
              icon: Icons.undo_rounded,
              onPressed: busy ? null : () => restoreTrip(context, absence),
            ),
          ],
        ],
      ),
    );
  }
}
