import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../controllers/driver_today_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/enums.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import '../trip/trip_actions.dart';
import '../widgets/counts.dart';

/// One of today's trips on the Today tab: when it starts, who travels,
/// how long the route is, and the buttons that fit its state.
class TripCard extends StatelessWidget {
  const TripCard({super.key, required this.trip, required this.highlight});

  final TripSummary trip;

  /// The trip to deal with next is drawn as the deep-teal hero card.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final today = context.watch<DriverTodayController>();
    final busy = context.watch<ActiveTripController>().busy;
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final foreground = highlight ? palette.onHero : palette.text;
    final secondary = highlight
        ? palette.onHero.withValues(alpha: 0.8)
        : palette.textSecondary;
    final other = today.running;
    final blockedByOther = other != null && other.id != trip.id;
    final route = trip.isCompleted
        ? null
        : _route(context, today.details[trip.id]);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: highlight ? palette.hero : palette.card,
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
        border: highlight ? null : Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A Wrap, so a long status ("Starts in 1 h 12 min" in large
          // text) moves under the title instead of pushing it off the card.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  tripTitle(context, trip.tripType),
                  style: theme.titleMedium?.copyWith(color: foreground),
                ),
                _StateChip(trip: trip, minutes: today.minutesUntil(trip)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            trip.scheduledStart?.format() ?? '—',
            style: theme.displaySmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(_people(context), style: TextStyle(color: secondary)),
          if (route != null) ...[
            const SizedBox(height: 4),
            _RouteLine(text: route, color: foreground),
          ],
          if (trip.isCompleted) ...[
            const SizedBox(height: 4),
            Text(_summary(context), style: TextStyle(color: secondary)),
          ],
          const SizedBox(height: 14),
          _button(context, busy: busy, blockedByOther: blockedByOther),
          if (trip.isScheduled) ...[
            const SizedBox(height: 8),
            SecondaryButton(
              label: context.tr('View route'),
              icon: Icons.map_outlined,
              color: highlight ? palette.onHero : null,
              onPressed: () => Navigator.of(
                context,
              ).pushNamed(Routes.driverTripRoute, arguments: trip.id),
            ),
          ],
          if (trip.isScheduled && blockedByOther)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.tr('Finish the trip in progress before starting '
                    'this one.'),
                style: TextStyle(color: secondary, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  String _people(BuildContext context) {
    final parts = [
      studentCount(context, trip.totalStudents),
      schoolCount(context, trip.schools),
      if (trip.absent > 0) context.tr('{n} absent', {'n': trip.absent}),
    ];
    return parts.join(' · ');
  }

  /// "5 stops · 16.0 km · About 48 min", once the trip's route is loaded.
  String? _route(BuildContext context, TripDetail? detail) {
    if (detail == null) return null;
    final distance = detail.totalDistanceKm;
    final minutes = detail.estimatedMinutes;
    final parts = [
      stopCount(context, detail.stops.length),
      if (distance != null) Fmt.km(distance),
      if (minutes != null) context.tr('About {n} min', {'n': minutes}),
    ];
    return parts.join(' · ');
  }

  String _summary(BuildContext context) {
    final parts = [
      if (trip.completedAt != null)
        context.tr('Ended {time}', {'time': Fmt.time(trip.completedAt)}),
      context.tr('{n} dropped off', {'n': trip.droppedOff}),
      if (trip.noShow > 0) context.tr('{n} not at stop', {'n': trip.noShow}),
    ];
    return parts.join(' · ');
  }

  Widget _button(
    BuildContext context, {
    required bool busy,
    required bool blockedByOther,
  }) {
    final navigator = Navigator.of(context);
    void open() => navigator.pushNamed(Routes.driverTrip, arguments: trip.id);
    switch (trip.status) {
      case TripStatus.scheduled:
        return PrimaryButton(
          label: context.tr('Start trip'),
          icon: Icons.play_arrow_rounded,
          tone: ButtonTone.accent,
          busy: busy,
          onPressed: blockedByOther
              ? null
              : () async {
                  if (await confirmAndStartTrip(context, trip)) open();
                },
        );
      case TripStatus.inProgress:
        return PrimaryButton(
          label: context.tr('Continue trip'),
          icon: Icons.navigation_rounded,
          tone: ButtonTone.accent,
          onPressed: open,
        );
      case TripStatus.completed:
        return highlight
            ? PrimaryButton(label: context.tr('View summary'), onPressed: open)
            : SecondaryButton(
                label: context.tr('View summary'),
                onPressed: open,
              );
      case TripStatus.cancelled || null:
        return Text(
          context.tr('This trip was cancelled and will not run.'),
          style: TextStyle(
            color: highlight
                ? context.palette.onHero
                : context.palette.textSecondary,
          ),
        );
    }
  }
}

/// The size of the trip's route, with a small route icon in front.
class _RouteLine extends StatelessWidget {
  const _RouteLine({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2, right: 6),
          child: Icon(Icons.route_outlined, size: 16, color: color),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// The trip's state in words: "Starts in 12 min", "In progress" ...
class _StateChip extends StatelessWidget {
  const _StateChip({required this.trip, required this.minutes});

  final TripSummary trip;
  final int? minutes;

  @override
  Widget build(BuildContext context) {
    final (String label, StatusTone tone) = switch (trip.status) {
      TripStatus.inProgress => (context.tr('In progress'), StatusTone.success),
      TripStatus.completed => (context.tr('Completed'), StatusTone.neutral),
      TripStatus.cancelled => (context.tr('Cancelled'), StatusTone.danger),
      TripStatus.scheduled || null => _scheduled(context),
    };
    return StatusChip(label: label, tone: tone, dot: trip.isRunning);
  }

  (String, StatusTone) _scheduled(BuildContext context) {
    final left = minutes;
    if (left == null) return (context.tr('Scheduled'), StatusTone.neutral);
    if (left <= 0) return (context.tr('Time to start'), StatusTone.warning);
    if (left < 60) {
      return (
        context.tr('Starts in {n} min', {'n': left}),
        StatusTone.warning,
      );
    }
    return (
      context.tr('Starts in {h} h {m} min', {'h': left ~/ 60, 'm': left % 60}),
      StatusTone.info,
    );
  }
}
