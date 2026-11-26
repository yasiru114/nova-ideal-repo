import 'package:flutter/widgets.dart';

import '../../../controllers/absence_rules.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/absence.dart';
import '../../../models/enums.dart';

/// The wording of the absence screens, kept in one place.
class AbsenceText {
  const AbsenceText._();

  /// "4 h 12 min" or "12 min".
  static String duration(BuildContext context, Duration left) {
    final hours = left.inHours;
    final minutes = left.inMinutes.remainder(60);
    if (hours == 0) return context.tr('{m} min', {'m': minutes});
    return context.tr('{h} h {m} min', {'h': hours, 'm': minutes});
  }

  /// The second line of a "Which trip?" option: the cutoff and how long is
  /// left, or why the option cannot be chosen.
  static String optionNote(
    BuildContext context,
    AbsenceOption option,
    String childName,
  ) {
    final cutoff = option.cutoff.format();
    switch (option.block) {
      case AbsenceBlock.notOnPlan:
        return context.tr('Not on {name}’s plan', {'name': childName});
      case AbsenceBlock.cutoffPassed:
        return option.scope == TripPlan.both
            ? context.tr('Not available after the morning cutoff')
            : context.tr('Cutoff {time} passed · ask support', {
                'time': cutoff,
              });
      case null:
        final left = option.timeLeft ?? Duration.zero;
        if (left.inHours >= 24) {
          return context.tr('Cutoff {time} on the day', {'time': cutoff});
        }
        return context.tr('Cutoff {time} · {left} left', {
          'time': cutoff,
          'left': duration(context, left),
        });
    }
  }

  /// "Sanuli · Mon 19 Oct · Afternoon return"
  static String summary(BuildContext context, Absence absence) => [
    Fmt.firstName(absence.studentName),
    if (absence.date != null) Fmt.shortWeekdayDate(absence.date!),
    if (absence.scope != null) context.tr(Labels.absenceScope(absence.scope!)),
  ].where((part) => part.isNotEmpty).join(' · ');
}
