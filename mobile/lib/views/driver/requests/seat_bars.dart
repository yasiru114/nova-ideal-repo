import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/driver_requests.dart';
import '../../../models/enums.dart';
import '../../common/app_card.dart';

/// "Seats reserved": how many of the vehicle's seats are taken on the
/// morning and on the afternoon trip.
class SeatBars extends StatelessWidget {
  const SeatBars({super.key, required this.seats, this.vehicleModel});

  final SeatSummary seats;
  final String? vehicleModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final model = (vehicleModel ?? '').trim();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            model.isEmpty
                ? context.tr('Seats reserved')
                : context.tr('Seats reserved · {vehicle} ({seats})', {
                    'vehicle': model,
                    'seats': seats.capacity,
                  }),
            style: theme.titleSmall,
          ),
          const SizedBox(height: 10),
          if (seats.capacity <= 0)
            Text(
              context.tr(
                'Add your vehicle and its number of seats to accept '
                'requests.',
              ),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            )
          else
            for (final type in TripType.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: _Bar(
                  label: context.tr(Labels.tripType(type)),
                  used: seats.used(type),
                  capacity: seats.capacity,
                ),
              ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.used, required this.capacity});

  final String label;
  final int used;
  final int capacity;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final full = used >= capacity;
    final count = full
        ? context.tr('{used} of {total} · full', {
            'used': used,
            'total': capacity,
          })
        : context.tr('{used} of {total}', {'used': used, 'total': capacity});
    return Semantics(
      label: '$label: $count',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: theme.bodyMedium)),
              Text(
                count,
                style: theme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: full ? palette.danger : palette.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: (used / capacity).clamp(0, 1).toDouble(),
              minHeight: 8,
              backgroundColor: palette.neutralSoft,
              color: full ? palette.danger : palette.primary,
            ),
          ),
        ],
      ),
    );
  }
}
