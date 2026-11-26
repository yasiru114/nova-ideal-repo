import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../models/tracking.dart';
import '../../common/buttons.dart';
import 'all_stops_sheet.dart';
import 'trip_actions.dart';

/// The way onwards (the next stop, or End trip) and, beside it, the
/// button that opens the list of all stops.
class StopPanelFooter extends StatelessWidget {
  const StopPanelFooter({super.key, required this.stop, required this.offline});

  /// The stop the panel shows; null when every stop is done.
  final Stop? stop;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final next = controller.stopAfterCurrent;
    final finishedHere = stop == null || stop!.done;
    final Widget onwards;
    if (next != null) {
      final label = context.tr('Next stop · {name}', {'name': next.name ?? ''});
      final go = context.read<ActiveTripController>().continueToNext;
      // Filled once this stop is finished; outlined while leaving it
      // would skip somebody.
      onwards = finishedHere
          ? PrimaryButton(
              label: label,
              icon: Icons.arrow_forward_rounded,
              onPressed: go,
            )
          : SecondaryButton(
              label: label,
              icon: Icons.arrow_forward_rounded,
              onPressed: go,
            );
    } else {
      Future<void> end() => confirmAndEndTrip(context);
      onwards = finishedHere
          ? PrimaryButton(
              label: context.tr('End trip'),
              icon: Icons.flag_rounded,
              tone: ButtonTone.accent,
              busy: controller.busy && controller.busyStudentId == null,
              onPressed: offline ? null : end,
            )
          : SecondaryButton(
              label: context.tr('End trip'),
              icon: Icons.flag_outlined,
              onPressed: offline ? null : end,
            );
    }
    // "All stops" is an icon and not words: written out it squeezed the
    // main button until its label could not be read.
    return Row(
      children: [
        Expanded(child: onwards),
        const SizedBox(width: 8),
        SquareIconButton(
          icon: Icons.format_list_numbered_rounded,
          label: context.tr('All stops'),
          onPressed: () async {
            if (await showAllStops(context) && context.mounted) {
              await confirmAndEndTrip(context);
            }
          },
        ),
      ],
    );
  }
}
