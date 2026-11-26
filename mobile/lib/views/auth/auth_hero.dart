import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// The NovaSys mark: a coral rounded square with a white bus.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.coral,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Icon(
          Icons.directions_bus_rounded,
          color: Colors.white,
          size: size * 0.58,
        ),
      ),
    );
  }
}

/// The deep-teal illustration at the top of the welcome screens: soft
/// circles, a dotted route and the coral bus on its way to school.
class AuthHero extends StatelessWidget {
  const AuthHero({super.key, this.height = 260, this.child});

  final double height;

  /// Drawn on top of the illustration (the logo and the name).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.deepTeal),
            const ExcludeSemantics(child: CustomPaint(painter: _HeroPainter())),
            ?child,
          ],
        ),
      ),
    );
  }
}

class _HeroPainter extends CustomPainter {
  const _HeroPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Paint()..color = Colors.white.withValues(alpha: 0.06);
    canvas.drawCircle(
      Offset(size.width * 0.88, size.height * 0.12),
      size.width * 0.34,
      circle,
    );
    canvas.drawCircle(
      Offset(size.width * 0.06, size.height * 0.9),
      size.width * 0.3,
      circle,
    );

    // The route: a gentle curve from the home (left) to the school (right).
    final start = Offset(size.width * 0.14, size.height * 0.78);
    final end = Offset(size.width * 0.86, size.height * 0.58);
    final control = Offset(size.width * 0.5, size.height * 0.98);
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.55);
    const dots = 16;
    for (var i = 0; i <= dots; i++) {
      canvas.drawCircle(_curve(start, control, end, i / dots), 2.2, dot);
    }

    _stop(canvas, start, AppColors.softTeal);
    _stop(canvas, end, Colors.white);

    // The bus, two thirds of the way along.
    final bus = _curve(start, control, end, 0.62);
    canvas.drawCircle(bus, 17, Paint()..color = Colors.white);
    canvas.drawCircle(bus, 13.5, Paint()..color = AppColors.coral);
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: bus, width: 14, height: 10),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(body, Paint()..color = Colors.white);
  }

  void _stop(Canvas canvas, Offset at, Color color) {
    canvas.drawCircle(at, 9, Paint()..color = color.withValues(alpha: 0.3));
    canvas.drawCircle(at, 5, Paint()..color = color);
  }

  // A point on the quadratic curve from [a] to [c] bending towards [b].
  Offset _curve(Offset a, Offset b, Offset c, double t) {
    final u = 1 - t;
    return a * (u * u) + b * (2 * u * t) + c * (t * t);
  }

  @override
  bool shouldRepaint(_HeroPainter oldDelegate) => false;
}
