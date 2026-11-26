import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/core/formatters/formatters.dart';

void main() {
  group('money (LKR)', () {
    test('groups thousands and always shows cents', () {
      expect(Fmt.money(10560), 'LKR 10,560.00');
      expect(Fmt.money(5760.5), 'LKR 5,760.50');
      expect(Fmt.money(999), 'LKR 999.00');
      expect(Fmt.money(1234567.891), 'LKR 1,234,567.89');
      expect(Fmt.money(0), 'LKR 0.00');
      expect(Fmt.money(null), 'LKR 0.00');
    });

    test('short form drops cents only when there are none', () {
      expect(Fmt.moneyShort(10560), 'LKR 10,560');
      expect(Fmt.moneyShort(10560.0), 'LKR 10,560');
      expect(Fmt.moneyShort(3456.5), 'LKR 3,456.50');
    });

    test('negative amounts keep their sign', () {
      expect(Fmt.money(-1500), 'LKR -1,500.00');
      expect(Fmt.amount(1500), '1,500.00');
    });
  });

  group('dates', () {
    test('calendar dates', () {
      expect(Fmt.date(const Day(2016, 3, 14)), '14 Mar 2016');
      expect(Fmt.dayMonth(const Day(2026, 10, 22)), '22 Oct');
      expect(Fmt.weekdayDate(const Day(2026, 10, 19)), 'Monday, 19 October');
      expect(Fmt.shortWeekdayDate(const Day(2026, 10, 19)), 'Mon 19 Oct');
      expect(Fmt.date(null), '');
    });

    test('months from a Month or from the text the API sends', () {
      expect(Fmt.month('2026-11'), 'November 2026');
      expect(Fmt.month(const Month(2026, 1)), 'January 2026');
      expect(Fmt.month('rubbish'), 'rubbish');
      expect(Fmt.month(null), '');
    });
  });

  group('times are shown in Asia/Colombo (UTC+05:30)', () {
    test('a morning pickup', () {
      // 01:22 UTC is 06:52 in Colombo.
      expect(Fmt.time(DateTime.utc(2026, 11, 25, 1, 22)), '06:52');
    });

    test('late evening UTC is already the next day in Colombo', () {
      final instant = DateTime.utc(2026, 11, 24, 18, 44);
      expect(Fmt.time(instant), '00:14');
      expect(Fmt.dateTime(instant), '25 Nov 2026 · 00:14');
      expect(ColomboTime.dayOf(instant), const Day(2026, 11, 25));
    });

    test('the phone\'s own time zone does not matter', () {
      // The same instant written with another offset.
      final utc = DateTime.utc(2026, 10, 8, 5, 12);
      final sameInstant = DateTime.parse('2026-10-08T14:12:00+09:00');
      expect(Fmt.time(utc), '10:42');
      expect(Fmt.time(sameInstant), '10:42');
      expect(Fmt.time(utc.toLocal()), '10:42');
    });

    test('list times: time today, weekday this week, date before that', () {
      final now = DateTime.utc(2026, 11, 25, 6); // 11:30 in Colombo.
      expect(Fmt.listTime(DateTime.utc(2026, 11, 25, 1), now: now), '06:30');
      expect(Fmt.listTime(DateTime.utc(2026, 11, 23, 4), now: now), 'Mon');
      expect(Fmt.listTime(DateTime.utc(2026, 11, 10, 4), now: now), '10 Nov');
      expect(Fmt.listTime(null, now: now), '');
    });
  });

  group('small helpers', () {
    test('distance and rating', () {
      expect(Fmt.km(0.42), '0.4 km');
      expect(Fmt.km(null), '');
      expect(Fmt.rating(4.66), '4.7');
      expect(Fmt.rating(5), '5.0');
    });

    test('initials and first name', () {
      expect(Fmt.initials('Nadeesha Perera'), 'NP');
      expect(Fmt.initials('  ruwan  '), 'R');
      expect(Fmt.initials('Kamala de Silva Dissanayake'), 'KD');
      expect(Fmt.initials(''), '?');
      expect(Fmt.initials(null), '?');
      expect(Fmt.firstName('Sanuli Perera'), 'Sanuli');
      expect(Fmt.firstName(null), '');
    });
  });

  group('Day, Month and ClockTime', () {
    test('parse and print the API formats', () {
      expect(Day.tryParse('2026-03-05'), const Day(2026, 3, 5));
      expect(const Day(2026, 3, 5).toIso(), '2026-03-05');
      expect(Day.tryParse('05/03/2026'), isNull);
      expect(Day.tryParse(null), isNull);
      expect(Month.tryParse('2026-11')?.toIso(), '2026-11');
      expect(Month.tryParse('2026-13'), isNull);
      expect(ClockTime.tryParse('06:00:00'), const ClockTime(6, 0));
      expect(const ClockTime(13, 5).format(), '13:05');
      expect(const ClockTime(13, 5).toIso(), '13:05:00');
    });

    test('date arithmetic crosses months and years', () {
      expect(const Day(2026, 12, 31).addDays(1), const Day(2027, 1, 1));
      expect(const Day(2028, 2, 28).addDays(1), const Day(2028, 2, 29));
      expect(
        const Day(2026, 12, 2).differenceInDays(const Day(2026, 11, 25)),
        7,
      );
      expect(const Day(2026, 11, 28).isWeekend, isTrue); // Saturday
      expect(const Day(2026, 11, 27).isWeekend, isFalse); // Friday
      expect(const Day(2026, 11, 23).weekday, DateTime.monday);
    });

    test('months know their length and neighbours', () {
      expect(const Month(2028, 2).dayCount, 29);
      expect(const Month(2026, 2).dayCount, 28);
      expect(const Month(2026, 1).previous, const Month(2025, 12));
      expect(const Month(2026, 12).next, const Month(2027, 1));
      expect(const Month(2026, 11).contains(const Day(2026, 11, 30)), isTrue);
      expect(const Month(2026, 11).contains(const Day(2026, 12, 1)), isFalse);
    });

    test('a Colombo wall-clock time becomes the right instant', () {
      // 06:00 in Colombo is 00:30 UTC.
      expect(
        ColomboTime.instantOf(const Day(2026, 11, 26), const ClockTime(6, 0)),
        DateTime.utc(2026, 11, 26, 0, 30),
      );
      expect(
        ColomboTime.clockOf(DateTime.utc(2026, 11, 26, 0, 30)),
        const ClockTime(6, 0),
      );
      expect(
        ColomboTime.today(DateTime.utc(2026, 11, 25, 18, 29)),
        const Day(2026, 11, 25),
      );
      expect(
        ColomboTime.today(DateTime.utc(2026, 11, 25, 18, 30)),
        const Day(2026, 11, 26),
      );
    });
  });
}
