import '../core/formatters/colombo_time.dart';
import '../models/enums.dart';
import '../models/school.dart';

/// Why a trip cannot be chosen on the Mark absent screen.
enum AbsenceBlock {
  /// The cutoff time for that trip has passed.
  cutoffPassed,

  /// The child's plan does not include that trip.
  notOnPlan,
}

/// One row of "Which trip?": morning pickup, afternoon return or whole day.
class AbsenceOption {
  const AbsenceOption({
    required this.scope,
    required this.cutoff,
    this.block,
    this.timeLeft,
  });

  final TripPlan scope;

  /// The cutoff that decides this option (the morning one for a whole day).
  final ClockTime cutoff;
  final AbsenceBlock? block;

  /// Time until the cutoff, when the option is still available.
  final Duration? timeLeft;

  bool get available => block == null;
}

/// The absence rules of the backend, repeated on the device so the screen
/// can show an option as unavailable before the parent taps it. The server
/// still has the final say. Pure Dart.
///
/// An absence can be reported until the morning cutoff (06:00) for the
/// morning trip and the afternoon cutoff (11:00) for the afternoon trip,
/// on the day itself, Colombo time. The times come from `GET /api/settings`.
class AbsenceRules {
  const AbsenceRules(this.settings);

  /// The server accepts absences up to this many days ahead.
  static const int maxDaysAhead = 60;

  final ServerSettings settings;

  /// Whether school transport runs on [day].
  bool isServiceDay(Day day) => settings.weekendTrips || !day.isWeekend;

  /// The next [count] days with school transport, starting from [today].
  List<Day> upcomingDays(Day today, {int count = 5}) {
    final days = <Day>[];
    var day = today;
    while (days.length < count && day.differenceInDays(today) <= maxDaysAhead) {
      if (isServiceDay(day)) days.add(day);
      day = day.addDays(1);
    }
    return days;
  }

  ClockTime cutoffFor(TripType type) => type == TripType.morning
      ? settings.morningAbsenceCutoff
      : settings.afternoonAbsenceCutoff;

  /// The three options for [date] as seen at the instant [now].
  /// [childPlan] is the child's subscription; a morning-only child cannot
  /// be marked absent for the afternoon.
  List<AbsenceOption> options({
    required Day date,
    required DateTime now,
    TripPlan childPlan = TripPlan.both,
  }) => [
    for (final scope in const [
      TripPlan.morning,
      TripPlan.afternoon,
      TripPlan.both,
    ])
      option(scope, date: date, now: now, childPlan: childPlan),
  ];

  AbsenceOption option(
    TripPlan scope, {
    required Day date,
    required DateTime now,
    TripPlan childPlan = TripPlan.both,
  }) {
    // A whole-day absence must be in before the first trip's cutoff.
    final firstTrip = scope == TripPlan.afternoon
        ? TripType.afternoon
        : TripType.morning;
    final cutoff = cutoffFor(firstTrip);
    if (scope != childPlan && childPlan != TripPlan.both) {
      return AbsenceOption(
        scope: scope,
        cutoff: cutoff,
        block: AbsenceBlock.notOnPlan,
      );
    }
    final deadline = ColomboTime.instantOf(date, cutoff);
    if (!now.isBefore(deadline)) {
      return AbsenceOption(
        scope: scope,
        cutoff: cutoff,
        block: AbsenceBlock.cutoffPassed,
      );
    }
    return AbsenceOption(
      scope: scope,
      cutoff: cutoff,
      timeLeft: deadline.difference(now),
    );
  }
}
