import 'package:material_ui/material_ui.dart';

import '../../../controllers/driver_today_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/app_card.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';

/// "Absent today": the students a parent reported absent, so the driver
/// knows before setting off which stops to skip.
class AbsentTodayCard extends StatelessWidget {
  const AbsentTodayCard({super.key, required this.absentees});

  final List<AbsentToday> absentees;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    context.tr('Absent today'),
                    style: theme.titleMedium,
                  ),
                ),
              ),
              if (absentees.isNotEmpty)
                StatusChip(
                  label: context.tr('{n} reported by parents', {
                    'n': absentees.length,
                  }),
                  tone: StatusTone.warning,
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (absentees.isEmpty)
            Text(
              context.tr('Nobody is reported absent. Everyone is expected.'),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
          for (final absent in absentees)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InitialsAvatar(name: absent.entry.studentName, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          absent.entry.studentName ?? '',
                          style: theme.titleSmall,
                        ),
                        Text(
                          [
                            for (final type in absent.trips)
                              context.tr(Labels.tripType(type)),
                          ].join(' + '),
                          style: theme.bodySmall,
                        ),
                        if ((absent.entry.absenceReason ?? '').isNotEmpty)
                          Text(
                            absent.entry.absenceReason!,
                            style: theme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
