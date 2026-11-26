import 'package:material_ui/material_ui.dart';

import '../../../controllers/attendance_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';

/// The words and colour for each kind of day on the calendar.
(String, Color) dayMarkLook(BuildContext context, DayMark mark) {
  final palette = context.palette;
  return switch (mark) {
    DayMark.travelled => (context.tr('Travelled'), palette.success),
    DayMark.absent => (context.tr('Absent'), palette.coral),
    DayMark.noTrip => (context.tr('No trip'), palette.neutral),
    DayMark.upcoming => (context.tr('Planned'), palette.link),
  };
}

/// A month as a grid of days, Monday first. Each day carries a coloured
/// dot for travelled, absent or no trip; the legend below names them.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.markFor,
    required this.onSelected,
  });

  final Month month;
  final Day today;
  final Day? selected;
  final DayMark? Function(Day day) markFor;
  final ValueChanged<Day> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final first = month.firstDay;
    final blanks = first.weekday - 1;
    final cells = blanks + month.dayCount;
    final rows = (cells / 7).ceil();
    return Column(
      children: [
        Row(
          children: [
            for (var weekday = 1; weekday <= 7; weekday++)
              Expanded(
                child: Center(
                  child: Text(
                    context.tr(Fmt.weekdayShort(weekday)),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < rows; row++)
          Row(
            children: [
              for (var column = 0; column < 7; column++)
                Expanded(child: _cell(context, row * 7 + column - blanks)),
            ],
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final mark in const [
              DayMark.travelled,
              DayMark.absent,
              DayMark.noTrip,
            ])
              _LegendDot(mark: mark),
          ],
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, int offset) {
    if (offset < 0 || offset >= month.dayCount) {
      return const SizedBox(height: 50);
    }
    final day = month.firstDay.addDays(offset);
    return _DayCell(
      day: day,
      mark: markFor(day),
      isToday: day == today,
      selected: day == selected,
      onTap: () => onSelected(day),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.mark,
    required this.isToday,
    required this.selected,
    required this.onTap,
  });

  final Day day;
  final DayMark? mark;
  final bool isToday;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final look = mark == null ? null : dayMarkLook(context, mark!);
    final Color background;
    final Color foreground;
    if (selected) {
      background = palette.hero;
      foreground = palette.onHero;
    } else if (isToday) {
      background = palette.soft;
      foreground = palette.onSoft;
    } else {
      background = Colors.transparent;
      foreground = mark == null ? palette.textSecondary : palette.text;
    }
    return Semantics(
      button: true,
      selected: selected,
      label: [
        Fmt.weekdayDate(day),
        if (isToday) context.tr('Today'),
        ?look?.$1,
      ].join(', '),
      // Named here as well, so a screen reader can choose the day.
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      // Planned days carry no dot: nothing happened yet.
                      color: look == null || mark == DayMark.upcoming
                          ? Colors.transparent
                          : look.$2,
                      shape: BoxShape.circle,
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.mark});

  final DayMark mark;

  @override
  Widget build(BuildContext context) {
    final (label, color) = dayMarkLook(context, mark);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
