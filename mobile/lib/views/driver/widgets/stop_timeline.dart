import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/route_plan.dart';
import '../../../models/trip_phase.dart';
import '../../common/app_card.dart';
import '../../common/status_chip.dart';
import 'counts.dart';
import 'health_note.dart';
import 'stop_badge.dart';

/// "5 stops", "16.0 km" and "About 48 min": the size of a route.
class RouteTotals extends StatelessWidget {
  const RouteTotals({super.key, required this.plan, this.extra = const []});

  final RoutePlan plan;

  /// More chips after the totals.
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final distance = plan.totalKm;
    final minutes = plan.minutes;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        StatusChip(
          label: stopCount(context, plan.stops.length),
          tone: StatusTone.info,
          icon: Icons.place_outlined,
        ),
        if (distance != null)
          StatusChip(
            label: Fmt.km(distance),
            tone: StatusTone.neutral,
            icon: Icons.straighten_rounded,
          ),
        if (minutes != null)
          StatusChip(
            label: context.tr('About {n} min', {'n': minutes}),
            tone: StatusTone.neutral,
            icon: Icons.schedule_rounded,
          ),
        ...extra,
      ],
    );
  }
}

/// "Road directions unavailable, showing straight lines": shown when the
/// server could not reach its road-routing service.
class StraightLinesNotice extends StatelessWidget {
  const StraightLinesNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return StatusChip(
      label: context.tr('Road directions unavailable, showing straight lines'),
      tone: StatusTone.warning,
      icon: Icons.timeline_rounded,
    );
  }
}

/// Every stop of a route in driving order, under the name of its part of
/// the trip, each with the drive that leads to it.
class StopTimeline extends StatelessWidget {
  const StopTimeline({
    super.key,
    required this.plan,
    this.headingTo,
    this.onTap,
  });

  final RoutePlan plan;

  /// The key of the stop the driver is heading to, on a trip in
  /// progress. It is marked "Now".
  final String? headingTo;

  /// Makes the stops tappable.
  final ValueChanged<PlannedStop>? onTap;

  @override
  Widget build(BuildContext context) {
    final unnamed = [
      for (final stop in plan.stops)
        if (stop.phase == null) stop,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final phase in TripPhase.values)
          if (plan.stopsOf(phase).isNotEmpty) ...[
            _PhaseTitle(
              number: phase.index + 1,
              label: context.tr(Labels.tripPhase(plan.tripType, phase)),
            ),
            for (final stop in plan.stopsOf(phase)) _tile(stop),
          ],
        for (final stop in unnamed) _tile(stop),
      ],
    );
  }

  Widget _tile(PlannedStop stop) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _StopTile(
      stop: stop,
      progress: stop.done
          ? StopProgress.done
          : (headingTo != null && stop.key == headingTo
                ? StopProgress.next
                : StopProgress.ahead),
      onTap: onTap == null ? null : () => onTap!(stop),
    ),
  );
}

class _PhaseTitle extends StatelessWidget {
  const _PhaseTitle({required this.number, required this.label});

  final int number;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          '$number · $label'.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: palette.textSecondary,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}

class _StopTile extends StatelessWidget {
  const _StopTile({
    required this.stop,
    required this.progress,
    required this.onTap,
  });

  final PlannedStop stop;
  final StopProgress progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final place = stop.atSchool ? context.tr('School') : context.tr('Home');
    final drive = _drive(context);
    // Words for the state too, never the colour alone.
    final state = switch (progress) {
      StopProgress.done => context.tr('Done'),
      StopProgress.next => context.tr('Now'),
      StopProgress.ahead => null,
    };
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor: progress == StopProgress.next ? palette.coral : null,
      onTap: onTap,
      semanticLabel: [
        context.tr('Stop {n}: {name}', {'n': stop.number, 'name': stop.name}),
        place,
        ...stop.people,
        ?drive,
        ?state,
        // The label replaces what the card shows, so the notes a driver
        // must not miss are read out with it.
        for (final note in stop.healthNotes)
          context.tr('Health note: {note}', {'note': note}),
      ].join(', '),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StopBadge(
            number: stop.number,
            atSchool: stop.atSchool,
            progress: progress,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stop.name, style: theme.titleSmall),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1, right: 5),
                      child: Icon(
                        stop.atSchool
                            ? Icons.school_rounded
                            : Icons.home_rounded,
                        size: 15,
                        color: palette.textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        [place, ...stop.people].join(' · '),
                        style: theme.bodySmall,
                      ),
                    ),
                  ],
                ),
                if (drive != null || state != null) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (state != null)
                        StatusChip(
                          label: state,
                          tone: progress == StopProgress.done
                              ? StatusTone.success
                              : StatusTone.warning,
                        ),
                      if (drive != null)
                        Text(
                          drive,
                          style: theme.bodySmall?.copyWith(
                            color: palette.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ],
                for (final note in stop.healthNotes)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: HealthNote(note: note),
                  ),
              ],
            ),
          ),
          if (onTap != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Icon(
                Icons.chevron_right_rounded,
                color: palette.textSecondary,
              ),
            ),
        ],
      ),
    );
  }

  /// "3.4 km · 8 min drive": the way here from the stop before.
  String? _drive(BuildContext context) {
    final km = stop.km;
    final minutes = stop.minutes;
    if (km == null) return null;
    return minutes == null
        ? context.tr('{distance} drive', {'distance': Fmt.km(km)})
        : context.tr('{distance} · {n} min drive', {
            'distance': Fmt.km(km),
            'n': minutes,
          });
  }
}
