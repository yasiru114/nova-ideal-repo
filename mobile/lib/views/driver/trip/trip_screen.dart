import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../models/enums.dart';
import '../../common/app_top_bar.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import 'trip_live_view.dart';
import 'trip_not_started_view.dart';
import 'trip_summary_view.dart';

/// One of the driver's trips. What it shows follows the trip's status:
/// not started yet (the plan), in progress (the map and the current
/// stop), or the summary once it has ended.
class TripScreen extends StatefulWidget {
  const TripScreen({super.key, required this.tripId});

  final int tripId;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> with LoadOnStart<TripScreen> {
  @override
  void onStart() => context.read<ActiveTripController>().open(widget.tripId);

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final trip = controller.tripId == widget.tripId ? controller.trip : null;
    if (trip == null) {
      final error = controller.error;
      return AppPage(
        title: context.tr('Trip'),
        body: error != null && !controller.loading
            ? ScrollableFill(
                child: ErrorState(
                  error: error,
                  onRetry: () => context.read<ActiveTripController>().open(
                    widget.tripId,
                  ),
                ),
              )
            : const SkeletonList(count: 3, header: true),
      );
    }
    return switch (trip.trip.status) {
      TripStatus.inProgress => TripLiveView(trip: trip),
      TripStatus.completed => TripSummaryView(trip: trip),
      TripStatus.scheduled => TripNotStartedView(trip: trip),
      TripStatus.cancelled || null => AppPage(
        title: context.tr('Trip'),
        body: ScrollableFill(
          child: EmptyState(
            icon: Icons.event_busy_outlined,
            title: context.tr('This trip was cancelled'),
            message: context.tr('It will not run. Nothing needs to be done.'),
            actionLabel: context.tr('Back to today'),
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ),
      ),
    };
  }
}
