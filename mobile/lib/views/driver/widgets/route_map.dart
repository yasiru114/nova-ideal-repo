import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../models/geo_point.dart';
import '../../../models/route_plan.dart';
import '../../common/app_map.dart';
import '../../common/buttons.dart';

/// The roads of [plan] as map lines: muted once driven, strong to the
/// stop the driver is heading to ([headingTo]) and lighter after it.
///
/// [roadAhead] is what is left of the road to that stop, from where the
/// vehicle is. The planned road to it lies underneath in the muted
/// colour, so the part behind the vehicle shows as driven.
List<MapLine> routeLines(
  RoutePlan plan, {
  String? headingTo,
  List<GeoPoint>? roadAhead,
}) {
  final later = <MapLine>[];
  final driven = <MapLine>[];
  MapLine? next;
  for (final stop in plan.stops) {
    if (stop.done) {
      driven.add(MapLine(points: stop.road, kind: MapLineKind.driven));
    } else if (headingTo != null && stop.key == headingTo) {
      driven.add(MapLine(points: stop.road, kind: MapLineKind.driven));
      next = MapLine(points: roadAhead ?? stop.road, kind: MapLineKind.next);
    } else {
      later.add(MapLine(points: stop.road));
    }
  }
  // Drawn in this order, so the strong line is on top.
  return [...later, ...driven, ?next];
}

/// Where [plan] starts and each of its stops as map pins, numbered in
/// driving order. The stop the driver is heading to is drawn last, on
/// top of the others.
List<MapPin> routePins(
  BuildContext context,
  RoutePlan plan, {
  String? headingTo,
}) {
  final start = plan.start;
  final pins = <MapPin>[
    if (start != null)
      MapPin(
        point: start,
        kind: MapPinKind.start,
        label: context.tr('Start of the route'),
      ),
  ];
  MapPin? next;
  for (final stop in plan.stops) {
    final point = stop.point;
    if (point == null) continue;
    final isNext = !stop.done && headingTo != null && stop.key == headingTo;
    final pin = MapPin(
      point: point,
      kind: stop.done
          ? MapPinKind.stopDone
          : (isNext ? MapPinKind.stopNext : MapPinKind.stop),
      number: stop.number,
      atSchool: stop.atSchool,
      label: context.tr('Stop {n}: {name}', {
        'n': stop.number,
        'name': stop.name,
      }),
    );
    if (isNext) {
      next = pin;
    } else {
      pins.add(pin);
    }
  }
  return [...pins, ?next];
}

/// A route on a map: its roads, its numbered stops and where it starts,
/// zoomed so that all of it shows.
class RouteMap extends StatefulWidget {
  const RouteMap({super.key, required this.plan, this.bottomInset = 0});

  final RoutePlan plan;

  /// The height of a panel lying over the bottom of the map. The route
  /// is framed in the part above it.
  final double bottomInset;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final AppMapController _map = AppMapController();

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  EdgeInsets get _padding =>
      EdgeInsets.fromLTRB(44, 64, 44, 44 + widget.bottomInset);

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final points = plan.points;
    return Stack(
      children: [
        AppMap(
          controller: _map,
          center: points.isEmpty ? GeoPoint.colombo : points.first,
          fitTo: points,
          fitPadding: _padding,
          lines: routeLines(plan),
          pins: routePins(context, plan),
          semanticLabel: context.tr(
            'Map of the route with {n} stops in driving order.',
            {'n': plan.stops.length},
          ),
          // The bottom of the map is under the list of stops.
          attributionAlignment: Alignment.topLeft,
        ),
        Positioned(
          top: 4,
          right: 4,
          child: SquareIconButton(
            icon: Icons.zoom_out_map_rounded,
            label: context.tr('Show the whole route'),
            onPressed: () => _map.fit(points, padding: _padding),
          ),
        ),
      ],
    );
  }
}
