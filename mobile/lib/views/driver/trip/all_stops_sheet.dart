import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/route_plan.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import '../widgets/phase_strip.dart';
import '../widgets/stop_timeline.dart';
import 'trip_actions.dart';

/// Opens the list of every stop of the running trip. Returns true when
/// the driver chose "End trip" there.
Future<bool> showAllStops(BuildContext context) async {
  final endTrip = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _AllStopsSheet(),
  );
  return endTrip ?? false;
}

/// The two parts of the trip and every stop in driving order with the
/// drive to it, to jump to one, plus the students who are not
/// travelling, where a "Not at stop" can still be taken back.
class _AllStopsSheet extends StatelessWidget {
  const _AllStopsSheet();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final trip = controller.trip;
    final theme = Theme.of(context).textTheme;
    if (trip == null) return const SizedBox.shrink();
    final offline = tripIsOffline(context);
    final notTravelling = trip.notTravelling;
    final plan = RoutePlan.ofTrip(trip);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        context.tr('All stops'),
                        style: theme.titleLarge,
                      ),
                    ),
                  ),
                  Text(
                    context.tr('{done} of {total} done', {
                      'done': trip.doneStops,
                      'total': trip.stops.length,
                    }),
                    style: theme.bodyMedium,
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                children: [
                  PhaseStrip(
                    tripType: plan.tripType,
                    current: plan.phase,
                    started: true,
                  ),
                  const SizedBox(height: 10),
                  RouteTotals(
                    plan: plan,
                    extra: [if (!plan.roadBased) const StraightLinesNotice()],
                  ),
                  const SizedBox(height: 8),
                  if (plan.stops.isEmpty)
                    Text(
                      context.tr('There are no stops left on this trip.'),
                      style: theme.bodyMedium,
                    ),
                  StopTimeline(
                    plan: plan,
                    headingTo: controller.targetStop?.key,
                    onTap: (chosen) {
                      for (final stop in trip.stops) {
                        if (stop.key == chosen.key) {
                          context.read<ActiveTripController>().focusStop(stop);
                        }
                      }
                      Navigator.of(context).pop(false);
                    },
                  ),
                  if (notTravelling.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SectionHeader(title: context.tr('Not travelling')),
                    for (final entry in notTravelling)
                      _NotTravellingTile(
                        entry: entry,
                        enabled: !offline && !controller.busy,
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: SecondaryButton(
                label: context.tr('End trip'),
                icon: Icons.flag_outlined,
                onPressed: offline
                    ? null
                    : () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotTravellingTile extends StatelessWidget {
  const _NotTravellingTile({required this.entry, required this.enabled});

  final RosterEntry entry;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final reason = (entry.absenceReason ?? '').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.studentName ?? '', style: theme.titleSmall),
                const SizedBox(height: 4),
                StatusChip(
                  label: entry.isAbsent
                      ? context.tr('Absent · reported by the parent')
                      : context.tr(Labels.rosterStatus(entry.status)),
                  tone: entry.isAbsent
                      ? StatusTone.neutral
                      : StatusTone.warning,
                ),
                if (reason.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(reason, style: theme.bodySmall),
                  ),
              ],
            ),
          ),
          // Only the driver's own "Not at stop" can be taken back.
          if (entry.isNoShow)
            OutlinedButton(
              onPressed: enabled
                  ? () => attemptOnTrip(
                      context,
                      context.read<ActiveTripController>().undo(
                        entry.studentId,
                      ),
                      failureTitle: context.tr('It could not be undone'),
                    )
                  : null,
              child: Text(context.tr('Undo')),
            ),
        ],
      ),
    );
  }
}
