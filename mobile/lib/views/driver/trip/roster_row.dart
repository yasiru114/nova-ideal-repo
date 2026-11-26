import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';

/// The colour used for each attendance status on the driver side.
StatusTone rosterTone(AttendanceStatus? status) => switch (status) {
  AttendanceStatus.boarded => StatusTone.info,
  AttendanceStatus.droppedOff => StatusTone.success,
  AttendanceStatus.noShow => StatusTone.warning,
  AttendanceStatus.absent || AttendanceStatus.expected || null =>
    StatusTone.neutral,
};

/// One student with what was recorded for them on a trip.
class RosterRow extends StatelessWidget {
  const RosterRow({super.key, required this.entry});

  final RosterEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final receivedBy = (entry.receivedBy ?? '').trim();
    final details = [
      if (entry.boardedAt != null)
        context.tr('Boarded {time}', {'time': Fmt.time(entry.boardedAt)}),
      if (entry.droppedAt != null)
        context.tr('Dropped off {time}', {'time': Fmt.time(entry.droppedAt)}),
      if (receivedBy.isNotEmpty)
        context.tr('Received by {name}', {'name': receivedBy}),
      if (entry.isAbsent && (entry.absenceReason ?? '').isNotEmpty)
        entry.absenceReason!,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InitialsAvatar(name: entry.studentName, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.studentName ?? '', style: theme.titleSmall),
                  if (details.isNotEmpty)
                    Text(details.join(' · '), style: theme.bodySmall),
                  const SizedBox(height: 6),
                  StatusChip(
                    label: context.tr(Labels.rosterStatus(entry.status)),
                    tone: rosterTone(entry.status),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
