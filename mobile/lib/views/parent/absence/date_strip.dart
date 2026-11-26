import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';

/// The row of coming school days on the Mark absent screen.
class DateStrip extends StatelessWidget {
  const DateStrip({
    super.key,
    required this.days,
    required this.selected,
    required this.today,
    required this.onSelected,
  });

  final List<Day> days;
  final Day selected;
  final Day today;
  final ValueChanged<Day> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final day in days) ...[
            _DayTile(
              day: day,
              selected: day == selected,
              isToday: day == today,
              onTap: () => onSelected(day),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final Day day;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = selected ? palette.onHero : palette.text;
    final small = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: selected ? palette.onHero : palette.textSecondary,
      letterSpacing: 0.4,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: isToday
          ? context.tr('Today, {date}', {'date': Fmt.weekdayDate(day)})
          : Fmt.weekdayDate(day),
      // Named here as well, so a screen reader can choose the day.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? palette.hero : palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? palette.hero : palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 58, minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    Fmt.weekdayShort(day.weekday).toUpperCase(),
                    style: small,
                  ),
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: foreground,
                    ),
                  ),
                  Text(
                    isToday
                        ? context.tr('Today').toUpperCase()
                        : Fmt.monthShort(day.month).toUpperCase(),
                    style: small,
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
