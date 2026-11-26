import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/trip_directions_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/directions.dart';
import '../../common/status_chip.dart';
import '../widgets/stop_timeline.dart';
import 'maneuver_icon.dart';

/// Opens the directions to the stop the driver is heading to, step by
/// step. The list stays current while it is open.
Future<void> showDirections(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => const _DirectionsSheet(),
);

class _DirectionsSheet extends StatelessWidget {
  const _DirectionsSheet();

  @override
  Widget build(BuildContext context) {
    final guide = context.watch<TripDirectionsController>();
    final theme = Theme.of(context).textTheme;
    final target = guide.target;
    final steps = guide.stepsAhead;
    final left = [
      if (guide.metersToStop != null) Fmt.distance(guide.metersToStop),
      if (guide.minutesToStop != null)
        context.tr('{n} min', {'n': guide.minutesToStop!}),
    ].join(' · ');
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Semantics(
              header: true,
              child: Text(context.tr('Directions'), style: theme.titleLarge),
            ),
            if (target != null) ...[
              const SizedBox(height: 2),
              Text(
                guide.summary ??
                    context.tr('Head to {stop}', {'stop': target.name ?? ''}),
                style: theme.bodyLarge,
              ),
              if (left.isNotEmpty)
                Text(
                  left,
                  style: theme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
            if (!guide.roadBased)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StraightLinesNotice(),
                ),
              ),
            const SizedBox(height: 12),
            if (target == null)
              InfoBanner(
                tone: StatusTone.success,
                title: context.tr('Every stop is done'),
                message: context.tr('There is nowhere left to drive to.'),
              )
            else if (steps.isEmpty)
              InfoBanner(
                tone: StatusTone.warning,
                icon: Icons.alt_route_rounded,
                title: context.tr('Step-by-step directions are not available'),
                message: guide.error?.isConnectivity ?? false
                    ? context.tr(
                        'There is no connection. Follow the road shown on '
                        'the map; the directions come back by themselves.',
                      )
                    : context.tr(
                        'Follow the road shown on the map. The app keeps '
                        'asking for directions while you drive.',
                      ),
              )
            else
              for (final (index, step) in steps.indexed)
                _StepRow(
                  step: step,
                  // The first one is the road being driven: what counts
                  // is how much of it is left.
                  meters: index == 0 && steps.length > 1
                      ? guide.metersToManeuver
                      : step.distanceMeters,
                  last: index == steps.length - 1,
                ),
          ],
        ),
      ),
    );
  }
}

/// One instruction with its arrow and how long the driver then stays on
/// that road.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.meters,
    required this.last,
  });

  final DirectionStep step;
  final double? meters;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final distance = meters;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: step.isArrival ? palette.coralSoft : palette.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  maneuverIcon(step),
                  size: 26,
                  color: step.isArrival ? palette.coral : palette.onSoft,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(step.instruction ?? '', style: theme.titleSmall),
                    if (!step.isArrival && distance != null && distance > 0)
                      Text(
                        context.tr('for {distance}', {
                          'distance': Fmt.distance(distance),
                        }),
                        style: theme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!last) Divider(height: 1, indent: 56, color: palette.border),
      ],
    );
  }
}
