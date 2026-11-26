import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/driver_ratings_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/load_on_start.dart';
import '../../common/review_tile.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../widgets/counts.dart';

/// "My ratings": the average, how many parents gave each number of
/// stars, and what they wrote.
class RatingsScreen extends StatefulWidget {
  const RatingsScreen({super.key});

  @override
  State<RatingsScreen> createState() => _RatingsScreenState();
}

class _RatingsScreenState extends State<RatingsScreen>
    with LoadOnStart<RatingsScreen> {
  @override
  void onStart() => context.read<DriverRatingsController>().load();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverRatingsController>();
    final reviews = controller.reviews;
    return AppPage(
      title: context.tr('My ratings'),
      body: AsyncBody(
        loading: controller.loading,
        loaded: controller.loaded,
        error: controller.error,
        onRetry: context.read<DriverRatingsController>().load,
        skeleton: const SkeletonList(count: 4, lines: 3, avatar: false),
        isEmpty: reviews.isEmpty,
        empty: EmptyState(
          icon: Icons.star_outline_rounded,
          title: context.tr('No ratings yet'),
          message: context.tr(
            'Parents can rate you once a month. Their ratings and '
            'comments appear here.',
          ),
        ),
        builder: (context) => RefreshIndicator(
          onRefresh: context.read<DriverRatingsController>().load,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            itemCount: reviews.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => index == 0
                ? _Summary(counts: controller.starCounts, total: reviews.length)
                : ReviewTile(review: reviews[index - 1]),
          ),
        ),
      ),
    );
  }
}

/// The average on the left and one bar per number of stars on the right.
class _Summary extends StatelessWidget {
  const _Summary({required this.counts, required this.total});

  /// How many reviews gave each number of stars.
  final Map<int, int> counts;
  final int total;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final profile = context.watch<DriverProfileController>().profile;
    // The server's average counts every rating; the list may be shorter.
    final sum = counts.entries.fold<int>(0, (all, e) => all + e.key * e.value);
    final average = profile?.ratingAverage ?? (total == 0 ? 0 : sum / total);
    final count = profile == null || profile.ratingCount == 0
        ? total
        : profile.ratingCount;
    return AppCard(
      child: Row(
        children: [
          Semantics(
            label: [
              context.tr('Average {rating} out of 5', {
                'rating': Fmt.rating(average),
              }),
              ratingCount(context, count),
            ].join(', '),
            excludeSemantics: true,
            child: Column(
              children: [
                Text(
                  Fmt.rating(average),
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: palette.text,
                  ),
                ),
                StarRow(filled: average.round()),
                const SizedBox(height: 4),
                Text(ratingCount(context, count), style: theme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              children: [
                for (final MapEntry(key: stars, value: howMany)
                    in counts.entries)
                  _StarBar(stars: stars, count: howMany, total: total),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "5 ★ ▇▇▇▇▇▇ 2".
class _StarBar extends StatelessWidget {
  const _StarBar({
    required this.stars,
    required this.count,
    required this.total,
  });

  final int stars;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return Semantics(
      label: stars == 1
          ? context.tr('1 star: {n}', {'n': count})
          : context.tr('{stars} stars: {n}', {'stars': stars, 'n': count}),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(width: 12, child: Text('$stars', style: theme.bodySmall)),
            Icon(Icons.star_rounded, size: 14, color: palette.warning),
            const SizedBox(width: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : count / total,
                  minHeight: 8,
                  backgroundColor: palette.field,
                  color: palette.warning,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 20,
              child: Text(
                '$count',
                textAlign: TextAlign.end,
                style: theme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
