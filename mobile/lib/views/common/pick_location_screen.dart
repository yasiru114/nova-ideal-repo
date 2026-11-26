import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/location_controller.dart';
import '../../core/routing/routes.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../models/geo_point.dart';
import 'app_map.dart';
import 'app_top_bar.dart';
import 'buttons.dart';
import 'location_help.dart';

/// Choose a point by dragging the map under a fixed pin. Returns the
/// chosen [GeoPoint] to the screen that opened it.
///
/// A parent uses it for a child's pickup point and a driver for the home
/// they start from; [purpose] chooses the words.
class PickLocationScreen extends StatefulWidget {
  const PickLocationScreen({
    super.key,
    this.initial,
    this.purpose = PickLocationPurpose.pickup,
  });

  final GeoPoint? initial;
  final PickLocationPurpose purpose;

  @override
  State<PickLocationScreen> createState() => _PickLocationScreenState();
}

class _PickLocationScreenState extends State<PickLocationScreen> {
  final AppMapController _map = AppMapController();
  late GeoPoint _center = widget.initial ?? GeoPoint.colombo;

  bool get _forDriver => widget.purpose == PickLocationPurpose.driverHome;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _goToMyLocation() async {
    final found = await context.read<LocationController>().locate();
    if (found == null || !mounted) return;
    setState(() => _center = found);
    _map.moveTo(found, zoom: 17);
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationController>();
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppTopBar(
        title: _forDriver
            ? context.tr('Your home point')
            : context.tr('Pickup point'),
        subtitle: context.tr('Drag the map to move the pin'),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                AppMap(
                  controller: _map,
                  center: _center,
                  zoom: widget.initial == null ? 13 : 16,
                  onCenterChanged: (point) => _center = point,
                  // Tapping a spot brings it under the pin.
                  onTap: _map.moveTo,
                  semanticLabel: _forDriver
                      ? context.tr(
                          'Map for choosing your home point. Drag it so '
                          'the pin is where you park the van.',
                        )
                      : context.tr(
                          'Map for choosing the pickup '
                          'point. Drag it so the pin is at your gate.',
                        ),
                ),
                // The pin stays in the middle; its tip marks the point.
                const IgnorePointer(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 46),
                    child: Icon(
                      Icons.location_on,
                      size: 46,
                      color: AppColors.coral,
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: SquareIconButton(
                    icon: Icons.my_location_rounded,
                    label: context.tr('Use my current location'),
                    onPressed: location.locating ? null : _goToMyLocation,
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: palette.card,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (location.problem != null) ...[
                      LocationProblemCard(
                        problem: location.problem!,
                        continueHint: context.tr(
                          'You can still place the '
                          'pin by hand: drag the map.',
                        ),
                        onRetry: _goToMyLocation,
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      _forDriver
                          ? context.tr(
                              'Put the pin where the van is parked '
                              'overnight. Routes and distances start here.',
                            )
                          : context.tr(
                              'Put the pin exactly where the van should '
                              'stop, for example at your gate.',
                            ),
                      style: theme.bodyMedium?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: context.tr('Use this point'),
                      icon: Icons.check_rounded,
                      onPressed: () => Navigator.of(context).pop(_center),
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
