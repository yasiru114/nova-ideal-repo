/// Date and time helpers for Asia/Colombo.
///
/// Sri Lanka has used UTC+05:30 all year round since 2006, so a fixed offset
/// is exact and no time-zone database is needed. Pure Dart.
library;

const Duration colomboOffset = Duration(hours: 5, minutes: 30);

/// A calendar date without a time, as the API sends it (`YYYY-MM-DD`).
class Day implements Comparable<Day> {
  const Day(this.year, this.month, this.day);

  /// Parses `YYYY-MM-DD`; returns null for anything else.
  static Day? tryParse(Object? value) {
    if (value is! String) return null;
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return Day(year, month, day);
  }

  final int year;
  final int month;
  final int day;

  // UTC is used only as a calculator here, so daylight saving on the
  // device can never shift a date.
  DateTime get _utc => DateTime.utc(year, month, day);

  /// 1 is Monday, 7 is Sunday.
  int get weekday => _utc.weekday;

  bool get isWeekend => weekday >= DateTime.saturday;

  Day addDays(int days) {
    final moved = _utc.add(Duration(days: days));
    return Day(moved.year, moved.month, moved.day);
  }

  int differenceInDays(Day other) => _utc.difference(other._utc).inDays;

  bool isBefore(Day other) => compareTo(other) < 0;

  bool isAfter(Day other) => compareTo(other) > 0;

  /// `YYYY-MM-DD`, the format the API expects.
  String toIso() =>
      '${year.toString().padLeft(4, '0')}-${_two(month)}-'
      '${_two(day)}';

  @override
  int compareTo(Day other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) =>
      other is Day &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIso();
}

/// A calendar month, as the API sends it (`YYYY-MM`).
class Month implements Comparable<Month> {
  const Month(this.year, this.month);

  static Month? tryParse(Object? value) {
    if (value is! String) return null;
    final parts = value.split('-');
    if (parts.length < 2) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) return null;
    return Month(year, month);
  }

  final int year;
  final int month;

  Day get firstDay => Day(year, month, 1);

  int get dayCount => DateTime.utc(year, month + 1, 0).day;

  Month get previous =>
      month == 1 ? Month(year - 1, 12) : Month(year, month - 1);

  Month get next => month == 12 ? Month(year + 1, 1) : Month(year, month + 1);

  bool contains(Day day) => day.year == year && day.month == month;

  String toIso() => '${year.toString().padLeft(4, '0')}-${_two(month)}';

  @override
  int compareTo(Month other) =>
      (year * 12 + month).compareTo(other.year * 12 + other.month);

  @override
  bool operator ==(Object other) =>
      other is Month && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => toIso();
}

/// A time of day, as the API sends it (`HH:mm:ss`).
class ClockTime implements Comparable<ClockTime> {
  const ClockTime(this.hour, this.minute);

  static ClockTime? tryParse(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return ClockTime(hour, minute);
  }

  final int hour;
  final int minute;

  int get minutesOfDay => hour * 60 + minute;

  /// `HH:mm`, the way times are shown everywhere in the app.
  String format() => '${_two(hour)}:${_two(minute)}';

  String toIso() => '${format()}:00';

  @override
  int compareTo(ClockTime other) => minutesOfDay.compareTo(other.minutesOfDay);

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => format();
}

/// Converts between instants (UTC, as the API sends them) and the wall
/// clock in Colombo.
class ColomboTime {
  const ColomboTime._();

  /// The Colombo wall clock for [instant]. The result is flagged as UTC
  /// only so that its fields are never adjusted by the device's time zone;
  /// read its year, month, day, hour and minute and nothing else.
  static DateTime wallClock(DateTime instant) =>
      instant.toUtc().add(colomboOffset);

  static Day dayOf(DateTime instant) {
    final local = wallClock(instant);
    return Day(local.year, local.month, local.day);
  }

  static ClockTime clockOf(DateTime instant) {
    final local = wallClock(instant);
    return ClockTime(local.hour, local.minute);
  }

  static Day today([DateTime? now]) => dayOf(now ?? DateTime.now());

  /// The instant at which the Colombo wall clock shows [time] on [day].
  static DateTime instantOf(Day day, ClockTime time) => DateTime.utc(
    day.year,
    day.month,
    day.day,
    time.hour,
    time.minute,
  ).subtract(colomboOffset);
}

String _two(int value) => value.toString().padLeft(2, '0');
