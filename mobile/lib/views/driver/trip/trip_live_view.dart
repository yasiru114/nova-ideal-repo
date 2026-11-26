import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../controllers/trip_directions_controller.dart';
import '../../../controllers/trip_location_controller.dart';
import '../../../models/route_plan.dart';
import '../../../models/trip_detail.dart';
import '../../common/load_on_start.dart';
import '../widgets/stop_timeline.dart';
import 'navigation_banner.dart';
import 'sharing_pill.dart';
import 'stop_panel.dart';
import 'trip_map.dart';

/// A trip in progress, laid out like a navigation app: the next
/// manoeuvre on top, the map with the route in the middle, and over its
/// bottom the panel with the students of the current stop.
///
/// It is used in a vehicle, so it has few words, large buttons and the
/// SOS button always in the same corner.
class TripLiveView extends StatefulWidget {
  const TripLiveView({super.key, required this.trip});

  final TripDetail trip;

  @override
  State<TripLiveView> createState() => _TripLiveViewState();
}

class _TripLiveViewState extends State<TripLiveView>
    with LoadOnStart<TripLiveView> {
  /// While the van drives, the panel never takes more than this share
  /// of the room under the banner, so the map stays the main thing.
  static const double _panelShare = 0.62;

  /// Once the van has arrived the students matter more than the map:
  /// the panel may rise, so that two children show without scrolling.
  static const double _panelShareAtStop = 0.84;

  /// How far the map reaches under the top of the panel.
  static const double _overlap = 22;

  // Kept, because the controller cannot be looked up while closing.
  late final TripDirectionsController _guide;

  @override
  void initState() {
    super.initState();
    _guide = context.read<TripDirectionsController>();
  }

  /// Directions are asked for only while this screen is open.
  @override
  void onStart() => _guide.watch();

  @override
  void dispose() {
    _guide.unwatch();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final controller = context.watch<ActiveTripController>();
    final sharing = context.watch<TripLocationController>();
    final guide = context.watch<TripDirectionsController>();
    // The phone's own position is newer than the one the server stored.
    final fix = sharing.lastFix;
    // The van stands at the stop and somebody is still to get on or off.
    final current = controller.currentStop;
    final atStop =
        current != null &&
        !current.done &&
        controller.arrivedStopKey == current.key;
    return Scaffold(
      body: Column(
        children: [
          NavigationBanner(trip: trip),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => Column(
                children: [
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // The map runs on under the panel's round corners.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          bottom: -_overlap,
                          child: TripMap(
                            plan: RoutePlan.ofTrip(trip),
                            headingTo: controller.targetStop?.key,
                            roadAhead: guide.roadAhead,
                            vehicle: fix?.point ?? trip.trip.lastPoint,
                            heading: fix?.heading ?? trip.trip.lastHeading,
                            bottomInset: _overlap,
                          ),
                        ),
                        Positioned(
                          left: 10,
                          right: 10,
                          top: 10,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              const SharingPill(),
                              const DemoDriveButton(),
                              if (!guide.roadBased)
                                const StraightLinesNotice(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          box.maxHeight *
                          (atStop ? _panelShareAtStop : _panelShare),
                    ),
                    child: StopPanel(trip: trip),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
