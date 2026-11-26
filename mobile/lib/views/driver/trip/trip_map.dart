import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/geo_point.dart';
import '../../../models/route_plan.dart';
import '../../common/app_map.dart';
import '../../common/buttons.dart';
import '../widgets/route_map.dart';

/// The map of a running trip: the whole route along the roads, every
/// stop with its number, and the van.
///
/// It follows the van like a navigation app. Dragging the map stops
/// that; the two buttons bring back the van or show the whole route.
class TripMap extends StatefulWidget {
  const TripMap({
    super.key,
    required this.plan,
    required this.headingTo,
    required this.roadAhead,
    required this.vehicle,
    required this.heading,
    this.bottomInset = 0,
  });

  final RoutePlan plan;

  /// The key of the stop the driver is heading to.
  final String? headingTo;

  /// What is left of the road to that stop.
  final List<GeoPoint> roadAhead;

  /// Where the van is, when a position is known, and the direction it
  /// faces in degrees from north.
  final GeoPoint? vehicle;
  final double? heading;

  /// The height of the strip at the bottom that lies under the panel;
  /// nothing to read or tap is put there.
  final double bottomInset;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  final AppMapController _map = AppMapController();

  /// Room around the whole route: the pills at the top, the buttons and
  /// the panel at the bottom.
  EdgeInsets get _routePadding =>
      EdgeInsets.fromLTRB(44, 72, 44, 56 + widget.bottomInset);

  /// True while the map keeps the van in its middle.
  late bool _following = widget.vehicle != null;

  @override
  void didUpdateWidget(TripMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The first position has just arrived: go to the van.
    if (oldWidget.vehicle == null && widget.vehicle != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _follow();
      });
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _follow() {
    final vehicle = widget.vehicle;
    if (vehicle == null) return;
    _map.moveTo(vehicle, zoom: AppMap.followZoom);
    setState(() => _following = true);
  }

  void _showWholeRoute() {
    setState(() => _following = false);
    _map.fit([...widget.plan.points, ?widget.vehicle], padding: _routePadding);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final plan = widget.plan;
    final vehicle = widget.vehicle;
    return Stack(
      children: [
        AppMap(
          controller: _map,
          center: vehicle ?? plan.start ?? GeoPoint.colombo,
          zoom: AppMap.followZoom,
          // Without a position there is no van to follow: show it all.
          fitTo: vehicle == null ? plan.points : const [],
          fitPadding: _routePadding,
          lines: routeLines(
            plan,
            headingTo: widget.headingTo,
            roadAhead: widget.roadAhead,
          ),
          pins: routePins(context, plan, headingTo: widget.headingTo),
          vehicle: vehicle == null
              ? null
              : MapPin(
                  point: vehicle,
                  kind: MapPinKind.bus,
                  heading: widget.heading,
                  turns: true,
                  label: context.tr('Your van'),
                ),
          follow: _following,
          onMovedByHand: () {
            if (_following) setState(() => _following = false);
          },
          semanticLabel: context.tr(
            'Map of the trip with {n} stops and your van.',
            {'n': plan.stops.length},
          ),
          attributionPadding: EdgeInsets.fromLTRB(
            6,
            6,
            6,
            6 + widget.bottomInset,
          ),
        ),
        Positioned(
          right: 4,
          bottom: 4 + widget.bottomInset,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SquareIconButton(
                icon: Icons.zoom_out_map_rounded,
                label: context.tr('Show the whole route'),
                onPressed: _showWholeRoute,
              ),
              SquareIconButton(
                icon: _following
                    ? Icons.my_location_rounded
                    : Icons.location_searching_rounded,
                label: _following
                    ? context.tr('Following your van')
                    : context.tr('Follow your van'),
                background: _following ? palette.primary : null,
                foreground: _following ? Colors.white : null,
                onPressed: vehicle == null ? null : _follow,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
