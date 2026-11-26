import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import 'trip_actions.dart';
import 'trip_plan_view.dart';

/// A trip of today that has not started: its plan, and "Start trip".
class TripNotStartedView extends StatelessWidget {
  const TripNotStartedView({super.key, required this.trip});

  final TripDetail trip;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final summary = trip.trip;
    return AppPage(
      title: tripTitle(context, summary.tripType),
      subtitle: summary.tripDate == null
          ? null
          : Fmt.weekdayDate(summary.tripDate!),
      bottomBar: PrimaryButton(
        label: context.tr('Start trip'),
        icon: Icons.play_arrow_rounded,
        tone: ButtonTone.accent,
        busy: controller.busy,
        onPressed: () => confirmAndStartTrip(context, summary),
      ),
      body: TripPlanView(
        trip: trip,
        notices: [
          if (controller.connectionLost)
            InfoBanner(
              tone: StatusTone.warning,
              icon: Icons.wifi_off_rounded,
              message: context.tr(
                'No connection. This plan may be out of date.',
              ),
              action: TextButton(
                onPressed: controller.refresh,
                child: Text(context.tr('Retry')),
              ),
            ),
        ],
      ),
    );
  }
}
