import 'package:material_ui/material_ui.dart';

import '../../core/formatters/formatters.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../models/driver.dart';
import 'app_card.dart';

/// Five stars, [filled] of them coloured. Read aloud as "4 out of 5".
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.filled, this.size = 16});

  final int filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: context.tr('{n} out of 5 stars', {'n': filled}),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(
              i <= filled ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: i <= filled ? palette.warning : palette.textSecondary,
            ),
        ],
      ),
    );
  }
}

/// One parent's review: on a driver's public profile, and in the list of
/// ratings a driver received.
class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final feedback = (review.feedback ?? '').trim();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StarRow(filled: review.stars),
              const Spacer(),
              Text(Fmt.month(review.ratingPeriod), style: theme.bodySmall),
            ],
          ),
          if (feedback.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('“$feedback”', style: theme.bodyMedium),
          ],
          if ((review.parentName ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(review.parentName!, style: theme.bodySmall),
          ],
        ],
      ),
    );
  }
}
