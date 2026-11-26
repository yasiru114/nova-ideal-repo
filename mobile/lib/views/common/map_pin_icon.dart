import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/geo_point.dart';

/// What a marker stands for; it decides the icon and colour.
enum MapPinKind {
  /// The school van, position fresh.
  bus,

  /// The school van at its last known position (greyed).
  busLastKnown,
  home,
  school,

  /// A place the user is choosing.
  pin,

  /// Where a driver's route begins.
  start,

  /// A stop on a driver's route that is still ahead, showing its number.
  stop,

  /// The stop the driver is heading to: larger and coral.
  stopNext,

  /// A stop that is finished: grey, with a tick.
  stopDone,
}

/// One marker on the map.
class MapPin {
  const MapPin({
    required this.point,
    required this.kind,
    this.label,
    this.number,
    this.atSchool = false,
    this.heading,
    this.turns = false,
  });

  final GeoPoint point;
  final MapPinKind kind;

  /// Read by screen readers ("School van", "Home").
  final String? label;

  /// The position in the route, drawn inside a stop pin.
  final int? number;

  /// A stop at a school is drawn square with a school badge; a stop at a
  /// home is round with a house badge.
  final bool atSchool;

  /// Degrees from north the van is facing, when known.
  final double? heading;

  /// Draws the van as an arrow that turns with [heading] (the driver's
  /// own map). Otherwise it is the bus icon.
  final bool turns;
}

/// Draws one [MapPin].
class MapPinIcon extends StatelessWidget {
  const MapPinIcon({super.key, required this.pin, this.heading});

  /// The square every marker is drawn in.
  static const double box = 56;

  final MapPin pin;

  /// The direction to turn a van to; see [MapPin.turns].
  final double? heading;

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (pin.kind) {
      MapPinKind.pin => const Icon(
        Icons.location_on,
        size: 46,
        color: AppColors.coral,
      ),
      MapPinKind.bus || MapPinKind.busLastKnown => _van(context),
      MapPinKind.stop ||
      MapPinKind.stopNext ||
      MapPinKind.stopDone => _StopBadge(pin: pin),
      MapPinKind.home => const _Disc(
        color: AppColors.coral,
        icon: Icons.home_rounded,
      ),
      MapPinKind.school => const _Disc(
        color: AppColors.deepTeal,
        icon: Icons.school_rounded,
      ),
      MapPinKind.start => const _Disc(
        color: Colors.white,
        icon: Icons.flag_rounded,
        iconColor: AppColors.deepTeal,
        size: 32,
      ),
    };
    return Semantics(
      label: pin.label,
      // The label says what the marker is; the number drawn in a stop
      // pin would only be read a second time.
      excludeSemantics: true,
      child: Center(child: icon),
    );
  }

  Widget _van(BuildContext context) {
    final color = pin.kind == MapPinKind.bus
        ? AppColors.primaryTeal
        : context.palette.neutral;
    final direction = heading;
    if (!pin.turns || direction == null) {
      return _Disc(color: color, icon: Icons.directions_bus_rounded, size: 44);
    }
    return _Disc(
      color: color,
      size: 44,
      child: Transform.rotate(
        angle: direction * math.pi / 180,
        child: const Icon(
          Icons.navigation_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
    );
  }
}

/// A filled circle with a white rim and an icon: the van, a home, a
/// school, the start.
class _Disc extends StatelessWidget {
  const _Disc({
    required this.color,
    this.icon,
    this.iconColor = Colors.white,
    this.size = 36,
    this.child,
  });

  final Color color;
  final IconData? icon;
  final Color iconColor;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: _shadow,
      ),
      child: child ?? Icon(icon, color: iconColor, size: size * 0.5),
    );
  }
}

const List<BoxShadow> _shadow = [
  BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2)),
];

/// A stop of a driver's route: its number in driving order, round for a
/// home and square for a school, with a small badge that says which (or
/// a tick once the stop is done).
class _StopBadge extends StatelessWidget {
  const _StopBadge({required this.pin});

  final MapPin pin;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final next = pin.kind == MapPinKind.stopNext;
    final done = pin.kind == MapPinKind.stopDone;
    final color = done
        ? palette.neutral
        : next
        ? AppColors.coral
        : (pin.atSchool ? AppColors.deepTeal : AppColors.primaryTeal);
    final size = next ? 44.0 : 34.0;
    return SizedBox(
      width: MapPinIcon.box,
      height: MapPinIcon.box,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // A soft ring makes the next stop easy to find at a glance.
          if (next)
            Container(
              width: MapPinIcon.box,
              height: MapPinIcon.box,
              decoration: BoxDecoration(
                color: AppColors.coral.withValues(alpha: 0.22),
                shape: BoxShape.circle,
              ),
            ),
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(
                pin.atSchool ? size * 0.26 : size / 2,
              ),
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: _shadow,
            ),
            child: Text(
              '${pin.number ?? ''}',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: Colors.white,
                fontSize: next ? 18 : 14,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
          Positioned(
            right: (MapPinIcon.box - size) / 2 - 6,
            top: (MapPinIcon.box - size) / 2 - 6,
            child: Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: done ? palette.success : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: _shadow,
              ),
              child: Icon(
                done
                    ? Icons.check_rounded
                    : (pin.atSchool
                          ? Icons.school_rounded
                          : Icons.home_rounded),
                size: 13,
                color: done ? Colors.white : color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
