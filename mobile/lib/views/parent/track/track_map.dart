import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/tracking_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/geo_point.dart';
import '../../../models/student.dart';
import '../../common/app_map.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import 'tracking_text.dart';

/// The map of the Track tab: home, school and, while a trip runs, the van.
///
/// A fresh position is drawn as a teal van. An old one is drawn grey, as
/// the "last known" position, so it is never mistaken for a live one.
class TrackMap extends StatefulWidget {
  const TrackMap({super.key, required this.child});

  final Student child;

  @override
  State<TrackMap> createState() => _TrackMapState();
}

class _TrackMapState extends State<TrackMap> {
  final _map = AppMapController();
  bool _vanWasShown = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  // Extra room at the bottom because the sheet's rounded corners overlap
  // the map by [_overlap].
  static const _overlap = 20.0;
  static const _fitPadding = EdgeInsets.fromLTRB(48, 72, 48, 48 + _overlap);

  void _showWholeRoute(List<GeoPoint> points) =>
      _map.fit(points, padding: _fitPadding);

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TrackingController>();
    final tracking = controller.tracking;
    final signal = controller.signal;
    final home = tracking?.homeStop?.point ?? widget.child.pickupPoint;
    final school = tracking?.schoolStop?.point ?? widget.child.school?.location;
    final van = signal == null ? null : tracking?.lastLocation?.point;
    final pins = [
      if (school != null)
        MapPin(
          point: school,
          kind: MapPinKind.school,
          label: context.tr('School'),
        ),
      if (home != null)
        MapPin(point: home, kind: MapPinKind.home, label: context.tr('Home')),
    ];
    // The van is not one of the pins: the map lets it glide from each
    // position to the next instead of jumping.
    final vanPin = van == null
        ? null
        : MapPin(
            point: van,
            kind: signal == BusSignal.live
                ? MapPinKind.bus
                : MapPinKind.busLastKnown,
            label: signal == BusSignal.live
                ? context.tr('School van, live position')
                : context.tr('School van, last known position'),
          );
    final points = [for (final pin in pins) pin.point, ?van];

    // When the van first appears the map zooms out once to include it;
    // after that the user's own panning and zooming is left alone.
    if (van != null && !_vanWasShown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showWholeRoute(points);
      });
    }
    _vanWasShown = van != null;

    final (stateLabel, stateTone) = TrackingText.state(context, controller);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: -_overlap,
          child: AppMap(
            center: home ?? school ?? GeoPoint.colombo,
            fitTo: points,
            fitPadding: _fitPadding,
            pins: pins,
            vehicle: vanPin,
            controller: _map,
            semanticLabel: context.tr('Map of the trip'),
            attributionPadding: const EdgeInsets.fromLTRB(
              6,
              6,
              6,
              6 + _overlap,
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          left: 12,
          child: Align(
            alignment: Alignment.topRight,
            child: _MapPill(
              key: const Key('track-signal'),
              label: signal == null
                  ? stateLabel
                  : TrackingText.signalLabel(context, controller),
              tone: signal == null
                  ? stateTone
                  : TrackingText.signalTone(signal),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 12,
          child: SquareIconButton(
            icon: Icons.center_focus_strong_rounded,
            label: context.tr('Show the whole route'),
            onPressed: () => _showWholeRoute(points),
          ),
        ),
      ],
    );
  }
}

/// The floating pill on the map: "● Live · 8s ago", "● Updated 2 min ago"
/// or "● Location unavailable".
class _MapPill extends StatelessWidget {
  const _MapPill({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    final colors = toneColors(palette, tone);
    // Live sits on a plain card; the other states are tinted so the
    // difference shows at a glance and not only in the words.
    final background = tone == StatusTone.success
        ? palette.card
        : colors.background;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: background,
        elevation: 2,
        shadowColor: const Color(0x33000000),
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.foreground,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: tone == StatusTone.success
                        ? palette.text
                        : colors.foreground,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
