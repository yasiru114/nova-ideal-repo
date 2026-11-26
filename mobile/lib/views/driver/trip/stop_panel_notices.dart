import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../controllers/sos_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../common/status_chip.dart';

/// "Every stop is done": what is left is to end the trip.
class AllStopsDoneNotice extends StatelessWidget {
  const AllStopsDoneNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InfoBanner(
        tone: StatusTone.success,
        title: context.tr('Every stop is done'),
        message: context.tr(
          'End the trip to tell parents and stop sharing your location.',
        ),
      ),
    );
  }
}

/// "No connection": why the buttons are off, with Retry.
class TripOfflineNotice extends StatelessWidget {
  const TripOfflineNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        liveRegion: true,
        child: InfoBanner(
          tone: StatusTone.warning,
          icon: Icons.wifi_off_rounded,
          title: context.tr('No connection'),
          message: context.tr(
            'Attendance cannot be recorded right now, so the buttons are '
            'off. Nothing is sent later by itself: tap again when the '
            'connection is back.',
          ),
          action: TextButton(
            onPressed: context.read<ActiveTripController>().refresh,
            child: Text(context.tr('Retry')),
          ),
        ),
      ),
    );
  }
}

/// An SOS alert of this trip is open: the way back to its status. Empty
/// while there is none.
class TripSosNotice extends StatelessWidget {
  const TripSosNotice({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<SosController>().hasOpenAlert) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InfoBanner(
        tone: StatusTone.danger,
        icon: Icons.sos_rounded,
        title: context.tr('SOS is active'),
        message: context.tr('NovaSys admins have your location and trip.'),
        action: TextButton(
          onPressed: () =>
              Navigator.of(context).pushNamed(Routes.driverSosStatus),
          child: Text(context.tr('Open status')),
        ),
      ),
    );
  }
}
