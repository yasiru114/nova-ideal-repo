import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/location_controller.dart';
import '../../core/text/app_text.dart';
import 'status_chip.dart';

/// Explains why the device's position could not be used and what to do:
/// open the right settings page, try again, or carry on without it.
class LocationProblemCard extends StatelessWidget {
  const LocationProblemCard({
    super.key,
    required this.problem,
    required this.continueHint,
    this.onRetry,
  });

  final LocationProblem problem;

  /// How the user can continue without location, for example
  /// "You can still place the pin by hand: drag the map."
  final String continueHint;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final (String title, String message) = switch (problem) {
      LocationProblem.serviceOff => (
        context.tr('Location is switched off'),
        context.tr(
          'Turn on location in your phone settings to use your '
          'current position.',
        ),
      ),
      LocationProblem.denied => (
        context.tr('Location permission was not given'),
        context.tr(
          'NovaSys needs your permission to read your position. '
          'Tap Try again and choose Allow.',
        ),
      ),
      LocationProblem.deniedForever => (
        context.tr('Location permission is blocked'),
        context.tr(
          'Allow location for NovaSys in the app settings to use '
          'your current position.',
        ),
      ),
      LocationProblem.unavailable => (
        context.tr('We could not find your position'),
        context.tr(
          'The phone did not get a GPS fix. Move near a window '
          'or go outside and try again.',
        ),
      ),
    };
    // Only these two can be fixed from a settings page.
    final canOpenSettings =
        problem == LocationProblem.serviceOff ||
        problem == LocationProblem.deniedForever;
    return InfoBanner(
      tone: StatusTone.warning,
      icon: Icons.location_off_outlined,
      title: title,
      message: '$message $continueHint',
      action: Wrap(
        spacing: 4,
        children: [
          if (canOpenSettings)
            TextButton(
              onPressed: () =>
                  context.read<LocationController>().openSettings(problem),
              child: Text(context.tr('Open settings')),
            ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(context.tr('Try again')),
            ),
        ],
      ),
    );
  }
}
