import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import 'roster_row.dart';
import 'trip_actions.dart';

/// A trip that has ended: when, how many travelled, and each student's
/// final record.
class TripSummaryView extends StatelessWidget {
  const TripSummaryView({super.key, required this.trip});

  final TripDetail trip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final summary = trip.trip;
    return AppPage(
      title: context.tr('Trip summary'),
      subtitle: tripTitle(context, summary.tripType),
      bottomBar: PrimaryButton(
        label: context.tr('Back to today'),
        onPressed: () =>
            Navigator.of(context).popUntil((route) => route.isFirst),
      ),
      body: RefreshIndicator(
        onRefresh: context.read<ActiveTripController>().refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: palette.successSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 40,
                  color: palette.success,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              context.tr('Trip completed'),
              style: theme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (summary.startedAt != null)
                  context.tr('Started {time}', {
                    'time': Fmt.time(summary.startedAt),
                  }),
                if (summary.completedAt != null)
                  context.tr('Ended {time}', {
                    'time': Fmt.time(summary.completedAt),
                  }),
              ].join(' · '),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              context.tr(
                'Parents have been told. Your location is no longer '
                'shared.',
              ),
              style: theme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Count(
                    value: summary.droppedOff,
                    label: context.tr('Dropped off'),
                    tone: StatusTone.success,
                  ),
                  const SizedBox(width: 10),
                  _Count(
                    value: summary.absent,
                    label: context.tr('Absent'),
                    tone: StatusTone.neutral,
                  ),
                  const SizedBox(width: 10),
                  _Count(
                    value: summary.noShow,
                    label: context.tr('Not at stop'),
                    tone: StatusTone.warning,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: context.tr('Students')),
            if (trip.roster.isEmpty)
              Text(
                context.tr('No students were on this trip.'),
                style: theme.bodyMedium,
              ),
            for (final entry in trip.roster) RosterRow(entry: entry),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.tone});

  final int value;
  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(context.palette, tone);
    return Expanded(
      child: Semantics(
        // Its own node, so a screen reader reads the three counts one by
        // one and not as a single run of words.
        container: true,
        label: '$label: $value',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(
                '$value',
                style: TextStyle(
                  color: colors.foreground,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.foreground,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
