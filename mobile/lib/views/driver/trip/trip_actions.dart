import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../controllers/base_controller.dart';
import '../../../controllers/connectivity_controller.dart';
import '../../../controllers/trip_location_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../models/enums.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';

/// "Morning trip" or "Afternoon trip".
String tripTitle(BuildContext context, TripType? type) => switch (type) {
  TripType.morning => context.tr('Morning trip'),
  TripType.afternoon => context.tr('Afternoon trip'),
  null => context.tr('Trip'),
};

/// True while attendance cannot be recorded because the server cannot be
/// reached. The trip screens then switch their buttons off and say why,
/// instead of letting a tap disappear.
bool tripIsOffline(BuildContext context) {
  final trip = context.watch<ActiveTripController>();
  final connectivity = context.watch<ConnectivityController>();
  final sendError = context.watch<TripLocationController>().sendError;
  return trip.connectionLost ||
      connectivity.offline ||
      (sendError?.isConnectivity ?? false);
}

/// Waits for an action on the trip and, when it failed, says why in a
/// dialog titled [failureTitle]. Returns true when it succeeded.
Future<bool> attemptOnTrip(
  BuildContext context,
  Future<ActionResult<TripDetail>> action, {
  required String failureTitle,
}) async {
  final result = await action;
  if (!context.mounted) return false;
  final error = result.error;
  if (error == null) return result.ok;
  await messageDialog(
    context,
    title: failureTitle,
    message: error.isConnectivity
        ? context.tr(
            'There is no connection, so nothing was recorded. Try again '
            'when the connection is back.',
          )
        : context.errorMessage(error),
  );
  return false;
}

/// Asks, then starts [trip]. When the server refuses (another trip is
/// running, the account is suspended, it is not today's trip) its reason
/// is shown. Returns true when the trip is now in progress.
Future<bool> confirmAndStartTrip(BuildContext context, TripSummary trip) async {
  final controller = context.read<ActiveTripController>();
  final confirmed = await confirmDialog(
    context,
    title: context.tr('Start the trip?'),
    message: context.tr(
      'Parents are told that the van is on its way, and your location '
      'is shared with them until you end the trip.',
    ),
    confirmLabel: context.tr('Start trip'),
  );
  if (!confirmed || !context.mounted) return false;
  return attemptOnTrip(
    context,
    controller.start(trip.id),
    failureTitle: context.tr('The trip could not be started'),
  );
}

/// Asks, then ends the trip. The server refuses while a student is still
/// waiting or on board, and says how many; that message is shown.
Future<bool> confirmAndEndTrip(BuildContext context) async {
  final controller = context.read<ActiveTripController>();
  final confirmed = await confirmDialog(
    context,
    title: context.tr('End the trip?'),
    message: context.tr(
      'Parents are told that the trip has ended and your location is no '
      'longer shared.',
    ),
    confirmLabel: context.tr('End trip'),
  );
  if (!confirmed || !context.mounted) return false;
  return attemptOnTrip(
    context,
    controller.complete(),
    failureTitle: context.tr('The trip cannot end yet'),
  );
}
