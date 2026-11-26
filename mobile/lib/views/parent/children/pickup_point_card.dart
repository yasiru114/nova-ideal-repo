import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/location_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/geo_point.dart';
import '../../../models/school.dart';
import '../../common/app_map.dart';
import '../../common/buttons.dart';
import '../../common/location_help.dart';

/// The pickup point on the child form: a small map of the chosen point,
/// or two ways to choose one (the phone's position, or by hand on a map).
class PickupPointCard extends StatelessWidget {
  const PickupPointCard({
    super.key,
    required this.point,
    required this.onChanged,
    this.school,
    this.problem,
  });

  final GeoPoint? point;
  final ValueChanged<GeoPoint> onChanged;

  /// The map opens near the school when no point has been chosen yet.
  final School? school;

  /// Shown in red under the card ("Choose the pickup point on the map").
  final String? problem;

  Future<void> _useMyLocation(BuildContext context) async {
    final found = await context.read<LocationController>().locate();
    if (found != null) onChanged(found);
  }

  Future<void> _chooseOnMap(BuildContext context) async {
    context.read<LocationController>().clearProblem();
    final picked = await Navigator.of(context).pushNamed(
      Routes.pickLocation,
      arguments: PickLocationArgs(initial: point ?? school?.location),
    );
    if (picked is GeoPoint) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationController>();
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final chosen = point;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('Pickup point'),
          style: theme.labelLarge?.copyWith(color: palette.text),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(AppSizes.cardRadius),
            border: Border.all(
              color: problem == null ? palette.border : palette.danger,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (chosen != null)
                SizedBox(
                  height: 150,
                  // The key makes the preview move when the point changes.
                  child: AppMap(
                    key: ValueKey(chosen),
                    center: chosen,
                    zoom: 16,
                    interactive: false,
                    pins: [MapPin(point: chosen, kind: MapPinKind.pin)],
                    semanticLabel: context.tr('Map of the pickup point'),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.pin_drop_outlined,
                        color: palette.textSecondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.tr(
                            'No pickup point chosen yet. The van '
                            'stops exactly where you put the pin.',
                          ),
                          style: theme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    SecondaryButton(
                      label: context.tr('Use my current location'),
                      icon: Icons.my_location_rounded,
                      busy: location.locating,
                      onPressed: () => _useMyLocation(context),
                    ),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: chosen == null
                          ? context.tr('Choose on map')
                          : context.tr('Move the pin'),
                      icon: Icons.map_outlined,
                      onPressed: () => _chooseOnMap(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 6),
            child: Text(
              problem!,
              style: TextStyle(color: palette.danger, fontSize: 12.5),
            ),
          ),
        if (location.problem != null) ...[
          const SizedBox(height: 10),
          LocationProblemCard(
            problem: location.problem!,
            continueHint: context.tr(
              'You can still place the pin by hand: '
              'tap Choose on map.',
            ),
            onRetry: () => _useMyLocation(context),
          ),
        ],
      ],
    );
  }
}
