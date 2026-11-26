import 'package:flutter/widgets.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../core/text/app_text.dart';

/// How far away a due date is, in words: "in 3 days", "due today",
/// "overdue by 2 days".
String dueText(BuildContext context, Day? due, Day today) {
  if (due == null) return '';
  final days = due.differenceInDays(today);
  if (days > 1) return context.tr('in {n} days', {'n': days});
  if (days == 1) return context.tr('due tomorrow');
  if (days == 0) return context.tr('due today');
  if (days == -1) return context.tr('overdue by 1 day');
  return context.tr('overdue by {n} days', {'n': -days});
}

/// True once the due date has passed.
bool isPastDue(Day? due, Day today) => due != null && due.isBefore(today);
