import 'package:material_ui/material_ui.dart';

import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../widgets/health_note.dart';

/// A school in the morning: how many get off here, and the way to the
/// drop-off checklist.
class SchoolGateCard extends StatelessWidget {
  const SchoolGateCard({
    super.key,
    required this.trip,
    required this.stop,
    required this.offline,
  });

  final TripDetail trip;
  final Stop stop;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final students = trip.studentsAt(stop);
    final onBoard = students.where((entry) => entry.isBoarded).toList();
    final dropped = students.where((entry) => entry.isDroppedOff).length;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            onBoard.isEmpty
                ? context.tr('Nobody on board gets off here')
                : context.tr('{n} on board for this school', {
                    'n': onBoard.length,
                  }),
            style: theme.titleMedium?.copyWith(fontSize: 17),
          ),
          if (onBoard.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                [for (final entry in onBoard) entry.firstName].join(', '),
                style: theme.bodyMedium,
              ),
            ),
          if (dropped > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                context.tr('{n} already dropped off', {'n': dropped}),
                style: theme.bodyMedium,
              ),
            ),
          for (final entry in onBoard)
            if (entry.hasHealthNote)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: HealthNote(note: entry.healthNote),
              ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: context.tr('Drop off at school'),
            icon: Icons.school_rounded,
            onPressed: onBoard.isEmpty || offline
                ? null
                : () => Navigator.of(context).pushNamed(
                    Routes.driverSchoolDropOff,
                    arguments: TripStopArgs(
                      tripId: trip.id,
                      stopKey: stop.key ?? '',
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
