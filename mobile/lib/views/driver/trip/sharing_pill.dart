import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/trip_location_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/location_help.dart';
import '../../common/status_chip.dart';

/// The pill on the trip map that says whether the van's position is
/// reaching parents: "Sharing location · GPS ±8 m", or what is wrong.
class SharingPill extends StatelessWidget {
  const SharingPill({super.key});

  @override
  Widget build(BuildContext context) {
    final sharing = context.watch<TripLocationController>();
    final accuracy = sharing.lastFix?.accuracy?.round();
    final (String label, StatusTone tone, IconData icon) = switch (sharing
        .status) {
      SharingStatus.sharing => (
        accuracy == null
            ? context.tr('Sharing location')
            : context.tr('Sharing location · GPS ±{n} m', {'n': accuracy}),
        StatusTone.success,
        Icons.my_location_rounded,
      ),
      SharingStatus.weakSignal => (
        context.tr('Weak GPS signal · ±{n} m', {'n': accuracy ?? 0}),
        StatusTone.warning,
        Icons.gps_not_fixed_rounded,
      ),
      SharingStatus.starting => (
        context.tr('Finding your position…'),
        StatusTone.neutral,
        Icons.gps_not_fixed_rounded,
      ),
      SharingStatus.waitingForFix => (
        context.tr('No GPS position yet'),
        StatusTone.warning,
        Icons.gps_off_rounded,
      ),
      SharingStatus.blocked => (
        context.tr('Location is not shared'),
        StatusTone.danger,
        Icons.location_off_rounded,
      ),
      SharingStatus.notSending => (
        context.tr('Location is not being sent'),
        StatusTone.danger,
        Icons.cloud_off_rounded,
      ),
      SharingStatus.simulated => (
        context.tr('Demo: simulated position'),
        StatusTone.warning,
        Icons.science_outlined,
      ),
      SharingStatus.off => (
        context.tr('Location sharing is off'),
        StatusTone.neutral,
        Icons.location_disabled_rounded,
      ),
    };
    final palette = context.palette;
    final colors = toneColors(palette, tone);
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.foreground),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: colors.foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: colors.foreground,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Demo: simulate driving": moves a pretend van along the roads of the
/// route so the system can be shown on a laptop. Real GPS is off while
/// it runs.
class DemoDriveButton extends StatelessWidget {
  const DemoDriveButton({super.key});

  @override
  Widget build(BuildContext context) {
    final sharing = context.watch<TripLocationController>();
    final palette = context.palette;
    final on = sharing.simulating;
    return Material(
      color: on ? palette.warningSoft : palette.card,
      shape: StadiumBorder(
        side: BorderSide(color: on ? palette.warning : palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: InkWell(
        onTap: () {
          final controller = context.read<TripLocationController>();
          if (on) {
            controller.stopSimulation();
          } else {
            controller.startSimulation(
              from: context.read<DriverProfileController>().profile?.homePoint,
            );
          }
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  on ? Icons.stop_circle_outlined : Icons.science_outlined,
                  size: 18,
                  color: on ? palette.warning : palette.link,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    on
                        ? context.tr('Stop the demo drive')
                        : context.tr('Demo: simulate driving'),
                    style: TextStyle(
                      color: on ? palette.warning : palette.link,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What is wrong with location sharing and how to fix it, shown above the
/// students on the trip screen. Empty while everything works.
class SharingNotice extends StatelessWidget {
  const SharingNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final notice = _notice(context);
    // No gap is left behind while there is nothing to say.
    return notice == null
        ? const SizedBox.shrink()
        : Padding(padding: const EdgeInsets.only(bottom: 10), child: notice);
  }

  Widget? _notice(BuildContext context) {
    final sharing = context.watch<TripLocationController>();
    final retry = context.read<TripLocationController>().retry;
    // Location only feeds the parents' map; attendance never depends on it.
    final byHand = context.tr(
      'You can still run the trip by hand: tap the buttons at each stop.',
    );
    switch (sharing.status) {
      case SharingStatus.simulated:
        return InfoBanner(
          tone: StatusTone.warning,
          icon: Icons.science_outlined,
          title: context.tr('The position is simulated'),
          message: context.tr(
            'This is a demo drive. Parents and admins see the van move '
            'along the roads, but it is not where you really are. Real '
            'GPS is off until you stop the demo.',
          ),
        );
      case SharingStatus.blocked:
        final problem = sharing.problem;
        if (problem == null) return null;
        return LocationProblemCard(
          problem: problem,
          continueHint: byHand,
          onRetry: retry,
        );
      case SharingStatus.waitingForFix:
        final wait = context.tr(
          'Parents cannot see the van until the phone finds its position. '
          'Move near a window or go outside.',
        );
        return InfoBanner(
          tone: StatusTone.warning,
          icon: Icons.gps_off_rounded,
          title: context.tr('No GPS position yet'),
          message: '$wait $byHand',
          action: TextButton(
            onPressed: retry,
            child: Text(context.tr('Try again')),
          ),
        );
      case SharingStatus.weakSignal:
        return InfoBanner(
          tone: StatusTone.warning,
          icon: Icons.gps_not_fixed_rounded,
          title: context.tr('Weak GPS signal'),
          message: context.tr(
            'The position parents see may be off, and arrival at a stop '
            'may not be detected. Tap the buttons yourself at each stop.',
          ),
        );
      case SharingStatus.notSending:
        // No connection has its own banner, with Retry, above this one.
        if (sharing.sendError?.isConnectivity ?? true) return null;
        final keepsTrying = context.tr(
          'The server did not accept your position, so parents see the '
          'last one that arrived. The app tries again every few seconds.',
        );
        return InfoBanner(
          tone: StatusTone.warning,
          icon: Icons.cloud_off_rounded,
          title: context.tr('Location is not being sent'),
          message: '$keepsTrying $byHand',
        );
      case SharingStatus.off || SharingStatus.starting || SharingStatus.sharing:
        return null;
    }
  }
}
