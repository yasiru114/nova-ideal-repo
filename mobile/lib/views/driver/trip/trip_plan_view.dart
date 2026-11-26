import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../models/route_plan.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/status_chip.dart';
import '../widgets/route_overview.dart';
import 'roster_row.dart';

/// The plan of a trip that has not started: its route on the map, the two
/// parts of the trip, every stop in driving order and who is absent.
class TripPlanView extends StatelessWidget {
  const TripPlanView({super.key, required this.trip, this.notices = const []});

  final TripDetail trip;

  /// Shown above the list of stops ("No connection").
  final List<Widget> notices;

  @override
  Widget build(BuildContext context) {
    final start = trip.trip.scheduledStart;
    final absent = trip.notTravelling;
    return RouteOverview(
      plan: RoutePlan.ofTrip(trip),
      chips: [
        if (start != null)
          StatusChip(
            label: context.tr('Starts {time}', {'time': start.format()}),
            tone: StatusTone.neutral,
            icon: Icons.play_circle_outline_rounded,
          ),
      ],
      notices: [
        ...notices,
        if (trip.stops.isEmpty)
          InfoBanner(
            tone: StatusTone.neutral,
            message: context.tr(
              'There are no stops: every student of this trip is '
              'reported absent today.',
            ),
          ),
      ],
      below: [
        if (absent.isNotEmpty) ...[
          const SizedBox(height: 8),
          SectionHeader(title: context.tr('Absent today')),
          for (final entry in absent) RosterRow(entry: entry),
        ],
      ],
    );
  }
}
