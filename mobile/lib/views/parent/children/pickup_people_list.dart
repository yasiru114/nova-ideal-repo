import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/choices.dart';

/// One person allowed to receive the child, with a remove button.
class PickupPersonTile extends StatelessWidget {
  const PickupPersonTile({
    super.key,
    required this.name,
    this.relation,
    this.phone,
    this.onRemove,
  });

  final String name;
  final String? relation;
  final String? phone;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final details = [
      relation,
      phone,
    ].where((part) => (part ?? '').trim().isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            InitialsAvatar(name: name, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.titleSmall),
                  if (details.isNotEmpty) Text(details, style: theme.bodySmall),
                ],
              ),
            ),
            if (onRemove != null)
              IconButton(
                onPressed: onRemove,
                tooltip: context.tr('Remove {name}', {'name': name}),
                icon: Icon(Icons.close_rounded, color: palette.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}

/// The dashed "+ Add a person" button under the list.
class AddPersonButton extends StatelessWidget {
  const AddPersonButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
        child: CustomPaint(
          painter: _DashedBorder(color: palette.link),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, color: palette.link, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    context.tr('Add a person'),
                    style: TextStyle(
                      color: palette.link,
                      fontWeight: FontWeight.w700,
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

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppSizes.buttonRadius),
        ),
      );
    const dash = 6.0;
    const gap = 4.0;
    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => oldDelegate.color != color;
}
