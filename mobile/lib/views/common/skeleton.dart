import 'package:material_ui/material_ui.dart';

import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// A grey placeholder block that gently pulses while data is loading.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
    upperBound: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // People who switch animations off in the system settings get a
    // steady block instead of a pulsing one.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _pulse,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: context.palette.neutralSoft,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// A placeholder shaped like one list card.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.lines = 2, this.avatar = true});

  final int lines;
  final bool avatar;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (avatar) ...[
            const SkeletonBox(width: 44, height: 44, radius: 22),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FractionallySizedBox(
                  widthFactor: 0.6,
                  child: SkeletonBox(height: 14),
                ),
                for (var i = 1; i < lines; i++) ...[
                  const SizedBox(height: 10),
                  FractionallySizedBox(
                    widthFactor: i.isEven ? 0.5 : 0.9,
                    child: const SkeletonBox(height: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The loading state of a list screen: a few placeholder cards.
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.count = 4,
    this.lines = 2,
    this.avatar = true,
    this.header = false,
  });

  final int count;
  final int lines;
  final bool avatar;

  /// Adds a taller block on top, for screens that start with a hero card.
  final bool header;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.tr('Loading'),
      child: ExcludeSemantics(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          children: [
            if (header) ...[
              const SkeletonBox(height: 140, radius: AppSizes.cardRadius),
              const SizedBox(height: 16),
            ],
            for (var i = 0; i < count; i++) ...[
              SkeletonCard(lines: lines, avatar: avatar),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}
