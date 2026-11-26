import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../controllers/sos_controller.dart';
import '../../../controllers/trip_location_controller.dart';
import '../../../core/config/app_config.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../common/buttons.dart';
import '../../common/call_button.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../trip/trip_actions.dart';
import '../widgets/counts.dart';
import 'hold_button.dart';
import 'sos_colors.dart';

/// The emergency screen: choose what is happening, then hold the SOS
/// button for three seconds. Holding prevents an alert by accident.
///
/// The colours are the same in the light and the dark theme: a dark red
/// screen that cannot be mistaken for any other.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key, required this.tripId});

  final int tripId;

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  static const Color _background = SosColors.background;
  static const Color _tile = SosColors.tile;

  static const List<(SosType, IconData)> _types = [
    (SosType.accident, Icons.car_crash_outlined),
    (SosType.breakdown, Icons.build_outlined),
    (SosType.childUnwell, Icons.sick_outlined),
    (SosType.securityThreat, Icons.shield_outlined),
  ];

  SosType? _type;

  Future<void> _send() async {
    final type = _type;
    if (type == null) return;
    final navigator = Navigator.of(context);
    final sharing = context.read<TripLocationController>();
    final trip = context.read<ActiveTripController>().trip;
    // A simulated position is still the one admins see on their map.
    final point = sharing.lastFix?.point ?? trip?.trip.lastPoint;
    final result = await context.read<SosController>().raise(
      tripId: widget.tripId,
      type: type,
      point: point,
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      await messageDialog(
        context,
        title: context.tr('The alert was NOT sent'),
        message:
            '${context.errorMessage(error)}\n\n'
            '${context.tr('If anyone is hurt, call 1990 now.')}',
      );
    } else if (result.ok) {
      navigator.pushReplacementNamed(Routes.driverSosStatus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sos = context.watch<SosController>();
    final controller = context.watch<ActiveTripController>();
    final trip = controller.tripId == widget.tripId ? controller.trip : null;
    final theme = Theme.of(context).textTheme;
    const white = Colors.white;
    final faded = white.withValues(alpha: 0.8);
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  SquareIconButton(
                    icon: Icons.close_rounded,
                    label: context.tr('Close without sending'),
                    background: white.withValues(alpha: 0.14),
                    foreground: white,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      trip == null
                          ? context.tr('Trip')
                          : '${tripTitle(context, trip.trip.tripType)} · '
                                '${onBoardCount(context, trip.onBoard.length)}',
                      style: TextStyle(color: faded, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  Text(
                    context.tr('Emergency').toUpperCase(),
                    style: theme.labelMedium?.copyWith(
                      color: faded,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Semantics(
                    header: true,
                    child: Text(
                      context.tr("What's happening?"),
                      style: theme.headlineSmall?.copyWith(color: white),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (var row = 0; row < 2; row++) ...[
                    if (row > 0) const SizedBox(height: 10),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var column = 0; column < 2; column++) ...[
                            if (column > 0) const SizedBox(width: 10),
                            Expanded(
                              child: _TypeTile(
                                type: _types[row * 2 + column].$1,
                                icon: _types[row * 2 + column].$2,
                                selected:
                                    _type == _types[row * 2 + column].$1,
                                color: _tile,
                                onTap: sos.busy
                                    ? null
                                    : () => setState(
                                        () => _type =
                                            _types[row * 2 + column].$1,
                                      ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Center(
                    child: HoldButton(
                      duration: AppConfig.sosHold,
                      enabled: _type != null && !sos.busy,
                      busy: sos.busy,
                      onHeld: _send,
                      semanticLabel: _type == null
                          ? context.tr(
                              'SOS. Choose what is happening first.',
                            )
                          : context.tr(
                              'Send SOS. Hold for 3 seconds, or press and '
                              'hold with a screen reader.',
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    sos.busy
                        ? context.tr('Sending…')
                        : _type == null
                        ? context.tr('Choose what is happening first')
                        : context.tr('Hold for 3 seconds'),
                    textAlign: TextAlign.center,
                    style: theme.titleMedium?.copyWith(color: white),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.tr(
                      'Sends your live location, trip and student list to '
                      'NovaSys admins. It does not call emergency services.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: faded, fontSize: 13, height: 1.35),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => placeCall(context, '1990'),
                      style: TextButton.styleFrom(foregroundColor: white),
                      icon: const Icon(Icons.call_rounded, size: 18),
                      label: Text(context.tr('Anyone hurt? Call 1990')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.type,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final SosType type;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: Material(
        color: selected ? Colors.white : color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: Colors.white.withValues(alpha: selected ? 1 : 0.25),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Icon(
                        icon,
                        size: 28,
                        color: selected ? AppColors.danger : Colors.white,
                      ),
                      const Spacer(),
                      if (selected)
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.danger,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(Labels.sosType(type)),
                    style: TextStyle(
                      color: selected ? AppColors.danger : Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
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
