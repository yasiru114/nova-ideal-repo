import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/attendance_controller.dart';
import '../../../controllers/children_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/attendance.dart';
import '../../../models/enums.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/fallback_screens.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'month_calendar.dart';
import 'rate_driver_card.dart';

/// "Trip & attendance": a month of one child's trips, the times of the
/// selected day, and the monthly driver rating.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.studentId});

  final int studentId;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with LoadOnStart<AttendanceScreen> {
  @override
  void onStart() => context.read<AttendanceController>().open(widget.studentId);

  @override
  Widget build(BuildContext context) {
    final child = context.watch<ChildrenController>().byId(widget.studentId);
    if (child == null) {
      return NotFoundScreen(
        message: context.tr('This child is no longer on your account.'),
      );
    }
    final controller = context.watch<AttendanceController>();
    final ready = controller.studentId == child.id;
    final month = ready ? controller.month : controller.currentMonth;
    final assignment = child.assignment;
    final driverId = assignment?.driverId;
    return AppPage(
      title: context.tr('Trip & attendance'),
      subtitle: '${child.firstName} · ${Fmt.month(month)}',
      body: RefreshIndicator(
        onRefresh: context.read<AttendanceController>().load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            _MonthSwitcher(controller: controller, month: month),
            const SizedBox(height: 10),
            if (!ready || (controller.loading && controller.data == null))
              const _CalendarSkeleton()
            else if (controller.data == null && controller.error != null)
              ErrorState(
                error: controller.error!,
                onRetry: context.read<AttendanceController>().load,
              )
            else ...[
              _Counters(controller: controller),
              const SizedBox(height: 12),
              AppCard(
                padding: const EdgeInsets.all(10),
                child: MonthCalendar(
                  month: month,
                  today: controller.today,
                  selected: controller.selectedDay,
                  markFor: controller.markFor,
                  onSelected: context.read<AttendanceController>().selectDay,
                ),
              ),
              const SizedBox(height: 12),
              if (controller.selectedDay != null)
                _DayCard(controller: controller, day: controller.selectedDay!)
              else
                Text(
                  context.tr('Tap a day to see its trips.'),
                  style: TextStyle(color: context.palette.textSecondary),
                ),
              // The rating is for the current month, so it is offered there.
              if (driverId != null && month == controller.currentMonth) ...[
                const SizedBox(height: 12),
                RateDriverCard(
                  driverId: driverId,
                  driverName: assignment?.driverName,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({required this.controller, required this.month});

  final AttendanceController controller;
  final Month month;

  @override
  Widget build(BuildContext context) {
    final actions = context.read<AttendanceController>();
    return Row(
      children: [
        SquareIconButton(
          icon: Icons.chevron_left_rounded,
          label: context.tr('Previous month'),
          onPressed: () => actions.showMonth(month.previous),
        ),
        Expanded(
          child: Text(
            Fmt.month(month),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Opacity(
          opacity: controller.canGoForward ? 1 : 0.4,
          child: SquareIconButton(
            icon: Icons.chevron_right_rounded,
            label: context.tr('Next month'),
            onPressed: controller.canGoForward
                ? () => actions.showMonth(month.next)
                : null,
          ),
        ),
      ],
    );
  }
}

class _Counters extends StatelessWidget {
  const _Counters({required this.controller});

  final AttendanceController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final data = controller.data;
    return Row(
      children: [
        Expanded(
          child: _Counter(
            value: data?.daysTravelled ?? 0,
            label: context.tr('Days travelled'),
            color: palette.success,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Counter(
            value: data?.daysAbsent ?? 0,
            label: context.tr('Absent'),
            color: palette.coral,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Counter(
            value: controller.noTripDays,
            label: context.tr('No trip'),
            color: palette.text,
          ),
        ),
      ],
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.value,
    required this.label,
    required this.color,
  });

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: theme.titleLarge?.copyWith(color: color)),
          Text(label, style: theme.bodySmall),
        ],
      ),
    );
  }
}

/// The morning and afternoon trip of the selected day.
class _DayCard extends StatelessWidget {
  const _DayCard({required this.controller, required this.day});

  final AttendanceController controller;
  final Day day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(Fmt.weekdayDate(day), style: theme.titleSmall),
          const SizedBox(height: 8),
          for (final type in TripType.values)
            _TripRow(type: type, entry: controller.entryFor(day, type)),
        ],
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.type, required this.entry});

  final TripType type;
  final AttendanceEntry? entry;

  /// "Boarded 06:51 → school 07:25", "Absent · Sick", "No trip" ...
  String _describe(BuildContext context) {
    final e = entry;
    if (e == null) return context.tr('No trip');
    if (e.tripStatus == TripStatus.cancelled) {
      return context.tr('Trip cancelled');
    }
    switch (e.status) {
      case AttendanceStatus.boarded || AttendanceStatus.droppedOff:
        final boarded = Fmt.time(e.boardedAt);
        if (e.droppedAt == null) {
          return context.tr('Boarded {time}', {'time': boarded});
        }
        final dropped = Fmt.time(e.droppedAt);
        final text = type == TripType.morning
            ? context.tr('Boarded {from} → school {to}', {
                'from': boarded,
                'to': dropped,
              })
            : context.tr('Boarded {from} → home {to}', {
                'from': boarded,
                'to': dropped,
              });
        final receiver = (e.receivedBy ?? '').trim();
        return receiver.isEmpty
            ? text
            : '$text\n${context.tr('Received by {name}', {'name': receiver})}';
      case AttendanceStatus.absent:
        final reason = (e.absenceReason ?? '').trim();
        return reason.isEmpty
            ? context.tr('Marked absent')
            : '${context.tr('Marked absent')} · $reason';
      case AttendanceStatus.noShow:
        return context.tr('Was not at the stop');
      case AttendanceStatus.expected || null:
        return e.tripStatus == TripStatus.completed
            ? context.tr('No record for this trip')
            : context.tr('Planned');
    }
  }

  StatusTone _tone() => switch (entry?.status) {
    AttendanceStatus.droppedOff => StatusTone.success,
    AttendanceStatus.boarded => StatusTone.info,
    AttendanceStatus.absent => StatusTone.warning,
    AttendanceStatus.noShow => StatusTone.danger,
    _ => StatusTone.neutral,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final e = entry;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              context.tr(Labels.tripType(type)),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              _describe(context),
              style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (e != null &&
              e.status != null &&
              e.tripStatus != TripStatus.cancelled) ...[
            const SizedBox(width: 8),
            StatusChip(
              label: context.tr(Labels.attendance(e.status)),
              tone: _tone(),
            ),
          ],
        ],
      ),
    );
  }
}

class _CalendarSkeleton extends StatelessWidget {
  const _CalendarSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.tr('Loading'),
      child: const Column(
        children: [
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 62, radius: 16)),
              SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 62, radius: 16)),
              SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 62, radius: 16)),
            ],
          ),
          SizedBox(height: 12),
          SkeletonBox(height: 300, radius: 16),
          SizedBox(height: 12),
          SkeletonBox(height: 96, radius: 16),
        ],
      ),
    );
  }
}
