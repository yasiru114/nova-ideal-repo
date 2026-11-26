import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/driver.dart';
import '../../common/app_card.dart';
import '../../common/status_chip.dart';

/// "★ 4.8 (126)" or "New · no reviews".
class RatingChip extends StatelessWidget {
  const RatingChip({super.key, required this.driver});

  final DriverCard driver;

  @override
  Widget build(BuildContext context) {
    if (!driver.hasReviews) {
      return StatusChip(
        label: context.tr('New · no reviews'),
        tone: StatusTone.neutral,
      );
    }
    return Semantics(
      label: context.tr('Rated {rating} out of 5 from {count} reviews', {
        'rating': Fmt.rating(driver.ratingAverage),
        'count': driver.ratingCount,
      }),
      excludeSemantics: true,
      child: StatusChip(
        label: '${Fmt.rating(driver.ratingAverage)} (${driver.ratingCount})',
        tone: StatusTone.warning,
        icon: Icons.star_rounded,
      ),
    );
  }
}

/// "4 seats left" in green, amber when few are left, red "Full".
class SeatsChip extends StatelessWidget {
  const SeatsChip({super.key, required this.driver});

  final DriverCard driver;

  @override
  Widget build(BuildContext context) {
    final seats = driver.seatsLeft ?? 0;
    if (driver.isFull) {
      return StatusChip(label: context.tr('Full'), tone: StatusTone.danger);
    }
    return StatusChip(
      label: seats == 1
          ? context.tr('1 seat left')
          : context.tr('{n} seats left', {'n': seats}),
      tone: seats <= 2 ? StatusTone.warning : StatusTone.success,
    );
  }
}

/// One driver in the search results.
class DriverTile extends StatelessWidget {
  const DriverTile({super.key, required this.driver, required this.onTap});

  final DriverCard driver;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final vehicle = driver.vehicle;
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: palette.soft,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Icon(
                  Icons.airport_shuttle_rounded,
                  size: 34,
                  color: palette.onSoft,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    [
                      vehicle?.model,
                      vehicle?.registrationNo,
                    ].whereType<String>().join(' · '),
                    style: TextStyle(
                      color: palette.onSoft,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                RatingChip(driver: driver),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(driver.fullName, style: theme.titleMedium),
                    ),
                    const SizedBox(width: 6),
                    Semantics(
                      label: context.tr('Verified driver'),
                      child: Icon(
                        Icons.verified_rounded,
                        size: 18,
                        color: palette.link,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (driver.distanceKm != null)
                      StatusChip(
                        label: context.tr('{distance} away', {
                          'distance': Fmt.km(driver.distanceKm),
                        }),
                        icon: Icons.place_outlined,
                        tone: StatusTone.info,
                      ),
                    SeatsChip(driver: driver),
                    if (driver.pricePerKm != null)
                      StatusChip(
                        label: context.tr('{price}/km', {
                          'price': Fmt.moneyShort(driver.pricePerKm),
                        }),
                      ),
                  ],
                ),
                if (driver.estimatedMonthlyFee != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('Estimated monthly fee'),
                          style: theme.bodySmall,
                        ),
                      ),
                      Text(
                        Fmt.moneyShort(driver.estimatedMonthlyFee),
                        style: theme.titleMedium,
                      ),
                    ],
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
