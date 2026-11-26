import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_today_controller.dart';
import '../../../core/text/app_text.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import 'trip_actions.dart';
import 'trip_plan_view.dart';

/// "View route" on a trip card: the plan of one of today's trips, to look
/// at before setting off.
///
/// It shows the trip the Today tab already holds and does not open it, so
/// nothing starts and a trip that is in progress is left alone.
class RoutePreviewScreen extends StatefulWidget {
  const RoutePreviewScreen({super.key, required this.tripId});

  final int tripId;

  @override
  State<RoutePreviewScreen> createState() => _RoutePreviewScreenState();
}

class _RoutePreviewScreenState extends State<RoutePreviewScreen>
    with LoadOnStart<RoutePreviewScreen> {
  // An absence reported since the Today tab loaded takes a stop away.
  @override
  void onStart() => context.read<DriverTodayController>().refresh();

  @override
  Widget build(BuildContext context) {
    final today = context.watch<DriverTodayController>();
    final trip = today.details[widget.tripId];
    final rosterError = today.rosterError;
    return AppPage(
      title: context.tr('Route preview'),
      subtitle: trip == null ? null : tripTitle(context, trip.trip.tripType),
      body: AsyncBody(
        loading: today.loading,
        loaded: today.loaded,
        error: today.error,
        onRetry: today.load,
        skeleton: const SkeletonList(count: 4, header: true),
        isEmpty: trip == null,
        empty: rosterError != null
            ? ErrorState(error: rosterError, onRetry: today.load)
            : EmptyState(
                icon: Icons.route_outlined,
                title: context.tr('No route to show'),
                message: context.tr(
                  'This trip is no longer one of today\'s trips.',
                ),
                actionLabel: context.tr('Back to today'),
                onAction: () => Navigator.of(context).maybePop(),
              ),
        builder: (_) => TripPlanView(trip: trip!),
      ),
    );
  }
}
