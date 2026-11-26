import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../controllers/trip_directions_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/buttons.dart';
import '../widgets/phase_strip.dart';
import '../widgets/stop_badge.dart';
import 'directions_sheet.dart';
import 'maneuver_icon.dart';
import 'sos_button.dart';

/// The top of a running trip, like a navigation app: the next manoeuvre
/// with its arrow and the distance to it, and under it the stop the
/// driver is heading to with the distance and the minutes left. At the
/// stop it shrinks to "Arrived" and what to do there.
class NavigationBanner extends StatelessWidget {
  const NavigationBanner({super.key, required this.trip});

  final TripDetail trip;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final guide = context.watch<TripDirectionsController>();
    final controller = context.watch<ActiveTripController>();
    final target = controller.targetStop;
    final step = guide.maneuver;
    final arrived = target != null && controller.arrivedStopKey == target.key;

    final IconData icon;
    final String headline;
    final String instruction;
    var driving = false;
    if (target == null) {
      icon = Icons.flag_rounded;
      headline = context.tr('All done');
      instruction = context.tr('Every stop is done. End the trip below.');
    } else if (arrived) {
      icon = Icons.place_rounded;
      headline = context.tr('Arrived');
      instruction = guide.summary ?? target.name ?? '';
    } else if (step != null) {
      icon = maneuverIcon(step);
      headline = Fmt.distance(guide.metersToManeuver);
      instruction = step.instruction ?? '';
      driving = true;
    } else {
      // No directions yet (or none could be loaded): the planned road.
      icon = Icons.navigation_rounded;
      headline = Fmt.distance(guide.metersToStop);
      instruction = context.tr('Head to {stop}', {'stop': target.name ?? ''});
      driving = headline.isNotEmpty;
    }
    // Read out as one sentence: "In 300 m: Turn right onto Nawala Road".
    final spoken = driving
        ? context.tr('In {distance}: {instruction}', {
            'distance': headline,
            'instruction': instruction,
          })
        : [headline, instruction].where((part) => part.isNotEmpty).join('. ');

    return Material(
      color: palette.hero,
      child: SafeArea(
        bottom: false,
        // The banner is large print already. Capping the user's text size
        // keeps it from covering the map on a small phone.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SquareIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      label: context.tr('Back'),
                      background: Colors.white.withValues(alpha: 0.14),
                      foreground: Colors.white,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _Maneuver(
                        icon: icon,
                        headline: headline,
                        spoken: spoken,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SosButton(tripId: trip.id),
                  ],
                ),
                if (instruction.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 0, 0),
                    child: ExcludeSemantics(
                      child: Text(
                        instruction,
                        key: const Key('nav-instruction'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.onHero,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ),
                // At the stop there is nothing left to drive: the banner
                // shrinks and leaves the room to the students below.
                if (target != null && !arrived) ...[
                  const SizedBox(height: 10),
                  _NextStop(
                    stop: target,
                    number: controller.numberOf(target),
                    total: trip.stops.length,
                    title: guide.summary ?? target.name ?? '',
                    meters: guide.metersToStop,
                    minutes: guide.minutesToStop,
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
                  child: PhaseLine(
                    tripType: trip.trip.tripType,
                    current: trip.phase,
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

/// The arrow and the distance to the manoeuvre.
class _Maneuver extends StatelessWidget {
  const _Maneuver({
    required this.icon,
    required this.headline,
    required this.spoken,
  });

  final IconData icon;
  final String headline;

  /// The whole instruction as a screen reader says it.
  final String spoken;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      liveRegion: true,
      header: true,
      label: spoken,
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 36, color: palette.onHero),
          ),
          const SizedBox(width: 10),
          Expanded(
            // Scales down rather than wrapping: it is a single number.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                headline,
                key: const Key('nav-distance'),
                maxLines: 1,
                style: TextStyle(
                  color: palette.onHero,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The stop being driven to, how far and how long it still is, and the
/// button that opens the step-by-step directions.
class _NextStop extends StatelessWidget {
  const _NextStop({
    required this.stop,
    required this.number,
    required this.total,
    required this.title,
    required this.meters,
    required this.minutes,
  });

  final Stop stop;
  final int number;
  final int total;
  final String title;
  final double? meters;
  final int? minutes;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final facts = [
      context.tr('Stop {n} of {total}', {'n': number, 'total': total}),
      if (meters != null) Fmt.distance(meters),
      if (minutes != null) context.tr('{n} min', {'n': minutes!}),
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          StopBadge(
            number: number,
            atSchool: stop.isSchool,
            progress: StopProgress.next,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  key: const Key('nav-stop'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.onHero,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                Text(
                  facts,
                  key: const Key('nav-remaining'),
                  style: TextStyle(
                    color: palette.onHero.withValues(alpha: 0.9),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _DirectionsButton(onPressed: () => showDirections(context)),
        ],
      ),
    );
  }
}

/// "Directions": an icon with the word under it, large enough to hit
/// without aiming.
class _DirectionsButton extends StatelessWidget {
  const _DirectionsButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = context.tr('Directions');
    return Semantics(
      button: true,
      label: context.tr('Directions to the next stop, step by step'),
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.format_list_bulleted_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
