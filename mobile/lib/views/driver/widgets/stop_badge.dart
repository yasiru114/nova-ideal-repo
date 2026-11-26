import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// How far along a stop of a route is.
enum StopProgress {
  /// Still to come.
  ahead,

  /// The stop the driver is heading to.
  next,
  done,
}

/// The numbered badge of a stop in a list. Like the stop's pin on the
/// map it is round for a home and square for a school, coral for the
/// next stop and a grey tick once the stop is done.
class StopBadge extends StatelessWidget {
  const StopBadge({
    super.key,
    required this.number,
    this.atSchool = false,
    this.progress = StopProgress.ahead,
    this.size = 38,
  });

  final int number;
  final bool atSchool;
  final StopProgress progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (Color background, Color foreground) = switch (progress) {
      StopProgress.ahead => (palette.soft, palette.onSoft),
      StopProgress.next => (palette.coral, Colors.white),
      StopProgress.done => (palette.neutralSoft, palette.neutral),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(atSchool ? size * 0.26 : size / 2),
      ),
      child: progress == StopProgress.done
          ? Icon(Icons.check_rounded, size: size * 0.55, color: foreground)
          : Text(
              '$number',
              // The badge has a fixed size, so its number must not grow.
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w800,
                fontSize: size * 0.42,
                height: 1,
              ),
            ),
    );
  }
}
