import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Where one step of a progress list stands.
enum StepProgress {
  /// Finished.
  done,

  /// Happening now.
  current,

  /// Not reached yet.
  waiting,

  /// Ended badly: declined, cancelled.
  failed,
}

/// One step of a vertical progress list: a round marker, a title and an
/// optional line of detail, joined to the next step by a line. Used for a
/// seat request, a leave request and an SOS alert.
///
/// The marker shows the state with an icon as well as a colour, so it can
/// be read without seeing colour.
class ProgressStep extends StatelessWidget {
  const ProgressStep({
    super.key,
    required this.title,
    required this.state,
    this.detail,
    this.last = false,
  });

  final String title;
  final String? detail;
  final StepProgress state;

  /// True for the final step, which has no line below it.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final (Color color, IconData icon) = switch (state) {
      StepProgress.done => (palette.success, Icons.check_rounded),
      StepProgress.current => (palette.warning, Icons.hourglass_top_rounded),
      StepProgress.waiting => (palette.neutral, Icons.circle_outlined),
      StepProgress.failed => (palette.danger, Icons.close_rounded),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              if (!last)
                Expanded(child: Container(width: 2, color: palette.border)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.titleSmall?.copyWith(
                      color: state == StepProgress.waiting
                          ? palette.textSecondary
                          : null,
                    ),
                  ),
                  if ((detail ?? '').isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(detail!, style: theme.bodySmall),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
