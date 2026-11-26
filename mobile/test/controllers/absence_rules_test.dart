import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/absence_rules.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/models/school.dart';

import '../support/fixtures.dart';

/// The instant at which a Colombo clock shows [hour]:[minute] on [day].
DateTime colombo(Day day, int hour, int minute) =>
    ColomboTime.instantOf(day, ClockTime(hour, minute));

void main() {
  // Cutoffs 06:00 and 11:00, as the live server sends them.
  final rules = AbsenceRules(ServerSettings.fromJson(fixtureMap('settings')));
  const wednesday = Day(2026, 11, 25);
  const thursday = Day(2026, 11, 26);

  AbsenceOption optionAt(
    TripPlan scope,
    DateTime now, {
    Day date = wednesday,
    TripPlan childPlan = TripPlan.both,
  }) => rules.option(scope, date: date, now: now, childPlan: childPlan);

  group('today', () {
    test('before 06:00 every trip can be reported', () {
      final now = colombo(wednesday, 5, 30);
      final options = rules.options(date: wednesday, now: now);
      expect(options.map((o) => o.scope), [
        TripPlan.morning,
        TripPlan.afternoon,
        TripPlan.both,
      ]);
      expect(options.every((o) => o.available), isTrue);
      expect(options[0].timeLeft, const Duration(minutes: 30));
      expect(options[1].timeLeft, const Duration(hours: 5, minutes: 30));
      // A whole day has to be in before the first trip's cutoff.
      expect(options[2].cutoff, const ClockTime(6, 0));
      expect(options[2].timeLeft, const Duration(minutes: 30));
    });

    test('one minute before the cutoff is still in time', () {
      final option = optionAt(TripPlan.morning, colombo(wednesday, 5, 59));
      expect(option.available, isTrue);
      expect(option.timeLeft, const Duration(minutes: 1));
    });

    test('at 06:00 exactly the morning is closed', () {
      final now = colombo(wednesday, 6, 0);
      expect(optionAt(TripPlan.morning, now).block, AbsenceBlock.cutoffPassed);
      expect(optionAt(TripPlan.both, now).block, AbsenceBlock.cutoffPassed);
      expect(optionAt(TripPlan.afternoon, now).available, isTrue);
    });

    test('between the cutoffs only the afternoon is open', () {
      final now = colombo(wednesday, 9, 15);
      expect(optionAt(TripPlan.morning, now).available, isFalse);
      expect(optionAt(TripPlan.both, now).available, isFalse);
      final afternoon = optionAt(TripPlan.afternoon, now);
      expect(afternoon.available, isTrue);
      expect(afternoon.cutoff, const ClockTime(11, 0));
      expect(afternoon.timeLeft, const Duration(hours: 1, minutes: 45));
    });

    test('from 11:00 nothing can be reported for today', () {
      final now = colombo(wednesday, 11, 0);
      final options = rules.options(date: wednesday, now: now);
      expect(
        options.every((o) => o.block == AbsenceBlock.cutoffPassed),
        isTrue,
      );
      expect(options.every((o) => o.timeLeft == null), isTrue);
    });
  });

  group('another day', () {
    test('tomorrow is open even late in the evening', () {
      final now = colombo(wednesday, 22, 0);
      final options = rules.options(date: thursday, now: now);
      expect(options.every((o) => o.available), isTrue);
      expect(options[0].timeLeft, const Duration(hours: 8));
    });

    test('a past day is closed', () {
      final now = colombo(thursday, 5, 0);
      final options = rules.options(date: wednesday, now: now);
      expect(options.every((o) => !o.available), isTrue);
    });

    test('the cutoff is judged in Colombo time, not in UTC', () {
      // 00:29 UTC on Thursday is 05:59 in Colombo: still in time.
      final justBefore = DateTime.utc(2026, 11, 26, 0, 29);
      expect(
        optionAt(TripPlan.morning, justBefore, date: thursday).available,
        isTrue,
      );
      // 00:30 UTC is 06:00 in Colombo: closed.
      final atCutoff = DateTime.utc(2026, 11, 26, 0, 30);
      expect(
        optionAt(TripPlan.morning, atCutoff, date: thursday).available,
        isFalse,
      );
    });
  });

  group('the child\'s plan', () {
    test('a morning-only child cannot be absent in the afternoon', () {
      final now = colombo(wednesday, 5, 0);
      final options = rules.options(
        date: wednesday,
        now: now,
        childPlan: TripPlan.morning,
      );
      expect(options[0].available, isTrue);
      expect(options[1].block, AbsenceBlock.notOnPlan);
      expect(options[2].block, AbsenceBlock.notOnPlan);
    });

    test('an afternoon-only child only has the afternoon', () {
      final now = colombo(wednesday, 5, 0);
      final options = rules.options(
        date: wednesday,
        now: now,
        childPlan: TripPlan.afternoon,
      );
      expect(options[0].block, AbsenceBlock.notOnPlan);
      expect(options[1].available, isTrue);
      expect(options[2].block, AbsenceBlock.notOnPlan);
    });

    test('"not on plan" wins over "cutoff passed"', () {
      final option = optionAt(
        TripPlan.afternoon,
        colombo(wednesday, 23, 0),
        childPlan: TripPlan.morning,
      );
      expect(option.block, AbsenceBlock.notOnPlan);
    });
  });

  group('days offered', () {
    test('five days starting today when weekend trips are on', () {
      final days = rules.upcomingDays(const Day(2026, 11, 27)); // Friday
      expect(days, const [
        Day(2026, 11, 27),
        Day(2026, 11, 28),
        Day(2026, 11, 29),
        Day(2026, 11, 30),
        Day(2026, 12, 1),
      ]);
    });

    test('weekends are skipped when weekend trips are off', () {
      const weekdaysOnly = AbsenceRules(ServerSettings(weekendTrips: false));
      final days = weekdaysOnly.upcomingDays(const Day(2026, 11, 27));
      expect(days, const [
        Day(2026, 11, 27),
        Day(2026, 11, 30),
        Day(2026, 12, 1),
        Day(2026, 12, 2),
        Day(2026, 12, 3),
      ]);
      expect(weekdaysOnly.isServiceDay(const Day(2026, 11, 28)), isFalse);
    });

    test('changed cutoffs from the server are used', () {
      const early = AbsenceRules(
        ServerSettings(
          morningAbsenceCutoff: ClockTime(5, 0),
          afternoonAbsenceCutoff: ClockTime(10, 30),
        ),
      );
      final now = colombo(wednesday, 5, 30);
      expect(
        early.option(TripPlan.morning, date: wednesday, now: now).available,
        isFalse,
      );
      expect(early.cutoffFor(TripType.afternoon), const ClockTime(10, 30));
    });
  });
}
