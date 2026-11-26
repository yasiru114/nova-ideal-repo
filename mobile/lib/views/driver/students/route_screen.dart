import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_students_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/choices.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import '../widgets/route_overview.dart';

/// "My route": the planned route of the morning or the afternoon trip,
/// along the roads on the map and as a list in driving order.
class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, this.initial});

  /// The trip shown first; the morning one by default.
  final TripType? initial;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen>
    with LoadOnStart<RouteScreen> {
  late TripType _type = widget.initial ?? TripType.morning;

  @override
  void onStart() => context.read<DriverStudentsController>().load();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverStudentsController>();
    final route = controller.routeFor(_type);
    final plan = controller.planFor(_type);
    return AppPage(
      title: context.tr('My route'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: SegmentedTabs<TripType>(
              values: TripType.values,
              selected: _type,
              labelOf: (type) => context.tr(Labels.tripType(type)),
              onChanged: (type) => setState(() => _type = type),
            ),
          ),
          Expanded(
            child: AsyncBody(
              loading: controller.loading,
              loaded: controller.loaded,
              error: controller.error,
              onRetry: context.read<DriverStudentsController>().load,
              skeleton: const SkeletonList(count: 4, header: true),
              isEmpty: plan == null || plan.stops.isEmpty,
              empty: EmptyState(
                icon: Icons.route_outlined,
                title: context.tr('No route yet'),
                message: context.tr(
                  'Your route is planned once a student has a seat on '
                  'this trip and your home point is set.',
                ),
              ),
              // The other trip fades in; its key gives it a map of its own.
              builder: (context) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: RouteOverview(
                  key: ValueKey(_type),
                  plan: plan!,
                  chips: [
                    if (route?.manualOrder ?? false)
                      StatusChip(
                        label: context.tr('Order set by an admin'),
                        tone: StatusTone.warning,
                      ),
                  ],
                  below: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.tr(
                          'This is the planned route. On the day, the stop '
                          'of an absent student is left out.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
