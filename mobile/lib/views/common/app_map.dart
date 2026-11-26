import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/links_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../models/geo_point.dart';
import '../../models/road_path.dart';
import 'map_pin_icon.dart';

export 'map_pin_icon.dart' show MapPin, MapPinKind;

/// How a line on the map is drawn.
enum MapLineKind {
  /// A road that is driven later on the route.
  later,

  /// A road that was already driven.
  driven,

  /// The road to the next stop: the strongest line.
  next,
}

/// A line on the map, along the roads.
class MapLine {
  const MapLine({required this.points, this.kind = MapLineKind.later});

  final List<GeoPoint> points;
  final MapLineKind kind;
}

/// Lets a screen move the map after it has been built.
class AppMapController {
  final MapController _inner = MapController();
  bool _ready = false;

  /// Centres the map on [point].
  void moveTo(GeoPoint point, {double? zoom}) {
    if (!_ready) return;
    _inner.move(
      LatLng(point.latitude, point.longitude),
      zoom ?? _inner.camera.zoom,
    );
  }

  /// Zooms so that all [points] are visible.
  void fit(
    List<GeoPoint> points, {
    EdgeInsets padding = const EdgeInsets.all(56),
  }) {
    if (!_ready || points.isEmpty) return;
    if (points.length == 1) {
      moveTo(points.first, zoom: 15);
      return;
    }
    _inner.fitCamera(
      CameraFit.coordinates(
        coordinates: [
          for (final point in points) LatLng(point.latitude, point.longitude),
        ],
        padding: padding,
        maxZoom: 16,
      ),
    );
  }

  void dispose() => _inner.dispose();
}

/// The ONE place where a map package is used.
///
/// Every screen that shows a map uses this widget and the app's own
/// [GeoPoint], [MapPin], [MapLine] and [AppMapController] types, so the
/// map provider can be replaced (for example by Google Maps) by rewriting
/// this file only. It currently draws OpenStreetMap tiles with
/// flutter_map.
class AppMap extends StatefulWidget {
  const AppMap({
    super.key,
    required this.center,
    this.zoom = 14,
    this.pins = const [],
    this.lines = const [],
    this.vehicle,
    this.follow = false,
    this.fitTo = const [],
    this.fitPadding = const EdgeInsets.all(56),
    this.controller,
    this.onTap,
    this.onCenterChanged,
    this.onMovedByHand,
    this.interactive = true,
    this.semanticLabel,
    this.attributionAlignment = Alignment.bottomLeft,
    this.attributionPadding = const EdgeInsets.all(6),
  });

  /// Switched off in widget tests so they never download map tiles.
  @visibleForTesting
  static bool tilesEnabled = true;

  /// The zoom used while the map follows the vehicle.
  static const double followZoom = 16;

  /// Where the map opens when [fitTo] is empty.
  final GeoPoint center;
  final double zoom;
  final List<MapPin> pins;

  /// Roads, drawn in this order (the last one on top).
  final List<MapLine> lines;

  /// The van. Unlike [pins] it glides from one position to the next
  /// instead of jumping, and is always drawn on top.
  final MapPin? vehicle;

  /// Keeps the map centred on [vehicle] while it moves.
  final bool follow;

  /// When not empty the map opens zoomed to show all of these.
  final List<GeoPoint> fitTo;
  final EdgeInsets fitPadding;
  final AppMapController? controller;
  final ValueChanged<GeoPoint>? onTap;

  /// Called while the map moves (used to place a pin).
  final ValueChanged<GeoPoint>? onCenterChanged;

  /// Called when the user drags or zooms the map with a finger.
  final VoidCallback? onMovedByHand;
  final bool interactive;

  /// A sentence describing what the map shows, for screen readers.
  final String? semanticLabel;
  final Alignment attributionAlignment;
  final EdgeInsets attributionPadding;

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> with SingleTickerProviderStateMixin {
  /// A glide never takes longer than this, however late a position is.
  static const Duration _longestGlide = Duration(seconds: 6);
  static const Duration _shortestGlide = Duration(milliseconds: 300);

  /// A jump further than this is shown as a jump (the first position of
  /// a demo drive, a GPS correction), not as a flight across the map.
  static const double _farthestGlideMeters = 1500;

  late final AppMapController _controller =
      widget.controller ?? AppMapController();

  // The van glides from [_from] to [_to] while [_glide] runs from 0 to 1.
  late final AnimationController _glide;
  GeoPoint? _from;
  GeoPoint? _to;

  /// When the van's position last changed.
  DateTime? _movedAt;

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(vsync: this, value: 1)
      ..addListener(_followVehicle);
    _to = widget.vehicle?.point;
    if (_to != null) _movedAt = DateTime.now();
  }

  @override
  void didUpdateWidget(AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.vehicle?.point;
    final moved = next != _to;
    if (moved) _moveVehicle(next);
    if (moved || (widget.follow && !oldWidget.follow)) {
      // The map may only be moved once this build is over.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _followVehicle();
      });
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  /// Where the van is drawn right now: on its way from [_from] to [_to].
  GeoPoint? get _shown {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return to;
    return RoadPath.between(from, to, _glide.value);
  }

  void _moveVehicle(GeoPoint? next) {
    final shown = _shown;
    final now = DateTime.now();
    final since = _movedAt == null ? null : now.difference(_movedAt!);
    _movedAt = now;
    _to = next;
    final glides =
        shown != null &&
        next != null &&
        since != null &&
        !MediaQuery.disableAnimationsOf(context) &&
        shown.distanceTo(next) <= _farthestGlideMeters;
    if (!glides) {
      _from = null;
      _glide.value = 1;
      return;
    }
    // The glide lasts as long as the positions are apart in time, so the
    // van keeps moving steadily instead of rushing and then waiting.
    _from = shown;
    _glide.duration = since < _shortestGlide
        ? _shortestGlide
        : (since > _longestGlide ? _longestGlide : since);
    _glide.forward(from: 0);
  }

  /// Keeps the gliding van in the middle of the map, at the user's zoom.
  void _followVehicle() {
    final shown = _shown;
    if (widget.follow && shown != null) _controller.moveTo(shown);
  }

  LatLng _latLng(GeoPoint point) => LatLng(point.latitude, point.longitude);

  Polyline _polyline(MapLine line) {
    final (Color color, double width) = switch (line.kind) {
      MapLineKind.later => (AppColors.primaryTeal.withValues(alpha: 0.7), 5),
      MapLineKind.driven => (const Color(0xFF94A3B8), 5),
      MapLineKind.next => (AppColors.coral, 7),
    };
    return Polyline(
      points: [for (final point in line.points) _latLng(point)],
      strokeWidth: width,
      color: color,
      borderStrokeWidth: 2,
      borderColor: Colors.white,
      strokeCap: StrokeCap.round,
      strokeJoin: StrokeJoin.round,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fit = widget.fitTo.length > 1
        ? CameraFit.coordinates(
            coordinates: [for (final point in widget.fitTo) _latLng(point)],
            padding: widget.fitPadding,
            maxZoom: 16,
          )
        : null;
    final start = widget.fitTo.length == 1 ? widget.fitTo.first : widget.center;
    final vehicle = widget.vehicle;
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _controller._inner,
            options: MapOptions(
              initialCenter: _latLng(start),
              initialZoom: widget.zoom,
              initialCameraFit: fit,
              minZoom: 5,
              maxZoom: 18,
              backgroundColor: palette.neutralSoft,
              interactionOptions: InteractionOptions(
                // Rotation is off: north stays up, which is easier to read.
                flags: widget.interactive
                    ? InteractiveFlag.all & ~InteractiveFlag.rotate
                    : InteractiveFlag.none,
              ),
              onMapReady: () {
                _controller._ready = true;
                _followVehicle();
              },
              onTap: widget.onTap == null
                  ? null
                  : (_, point) => widget.onTap!(
                      GeoPoint(point.latitude, point.longitude),
                    ),
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) widget.onMovedByHand?.call();
                widget.onCenterChanged?.call(
                  GeoPoint(camera.center.latitude, camera.center.longitude),
                );
              },
            ),
            children: [
              if (AppMap.tilesEnabled)
                TileLayer(
                  urlTemplate: AppConfig.mapTileUrl,
                  userAgentPackageName: AppConfig.appPackageName,
                  maxNativeZoom: 19,
                ),
              PolylineLayer(
                polylines: [
                  for (final line in widget.lines)
                    if (line.points.length > 1) _polyline(line),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final pin in widget.pins)
                    Marker(
                      point: _latLng(pin.point),
                      width: MapPinIcon.box,
                      height: MapPinIcon.box,
                      // A place pin points at the spot with its tip.
                      alignment: pin.kind == MapPinKind.pin
                          ? Alignment.topCenter
                          : Alignment.center,
                      child: MapPinIcon(pin: pin),
                    ),
                ],
              ),
              if (vehicle != null)
                AnimatedBuilder(
                  animation: _glide,
                  builder: (context, _) => MarkerLayer(
                    markers: [
                      Marker(
                        point: _latLng(_shown ?? vehicle.point),
                        width: MapPinIcon.box,
                        height: MapPinIcon.box,
                        child: MapPinIcon(
                          pin: vehicle,
                          heading: vehicle.heading ?? _headingOfGlide,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          Align(
            alignment: widget.attributionAlignment,
            child: Padding(
              padding: widget.attributionPadding,
              child: const _MapAttribution(),
            ),
          ),
        ],
      ),
    );
  }

  /// The direction of the last move, for a van that turns with its
  /// heading but whose position came without one.
  double? get _headingOfGlide {
    final from = _from;
    final to = _to;
    if (from == null || to == null || from.distanceTo(to) < 3) return null;
    return from.bearingTo(to);
  }
}

/// The credit OpenStreetMap asks for, linking to its copyright page.
class _MapAttribution extends StatelessWidget {
  const _MapAttribution();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.read<LinksController?>()?.openWebPage(
          AppConfig.mapAttributionUrl,
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Text(
            '© OpenStreetMap contributors',
            style: TextStyle(
              fontSize: 10,
              color: Color(0xFF334155),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}