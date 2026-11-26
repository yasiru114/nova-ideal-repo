import 'colombo_time.dart';

/// Text formatting for money, dates and times. Pure Dart.
///
/// Every time shown in the app is the time in Sri Lanka (Asia/Colombo),
/// whatever the phone's own time zone is, because that is where the bus is.
class Fmt {
  const Fmt._();

  static const List<String> monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String monthShort(int month) => monthNames[month - 1].substring(0, 3);

  static String weekdayShort(int weekday) =>
      weekdayNames[weekday - 1].substring(0, 3);

  /// `LKR 10,560.00`
  static String money(num? amount) => 'LKR ${_grouped(amount ?? 0, 2)}';

  /// `LKR 10,560` when there are no cents, otherwise the full amount.
  static String moneyShort(num? amount) {
    final value = amount ?? 0;
    final whole = value == value.roundToDouble();
    return 'LKR ${_grouped(value, whole ? 0 : 2)}';
  }

  /// `10,560.00`
  static String amount(num? value) => _grouped(value ?? 0, 2);

  /// `14 Mar 2016`
  static String date(Day? day) =>
      day == null ? '' : '${day.day} ${monthShort(day.month)} ${day.year}';

  /// `22 Oct`
  static String dayMonth(Day? day) =>
      day == null ? '' : '${day.day} ${monthShort(day.month)}';

  /// `Monday, 19 October`
  static String weekdayDate(Day day) =>
      '${weekdayNames[day.weekday - 1]}, ${day.day} '
      '${monthNames[day.month - 1]}';

  /// `Mon 19 Oct`
  static String shortWeekdayDate(Day day) =>
      '${weekdayShort(day.weekday)} ${day.day} ${monthShort(day.month)}';

  /// `October 2026` from a [Month] or a `YYYY-MM` string.
  static String month(Object? value) {
    final parsed = value is Month ? value : Month.tryParse(value);
    if (parsed == null) return value?.toString() ?? '';
    return '${monthNames[parsed.month - 1]} ${parsed.year}';
  }

  /// `06:52`, Colombo time.
  static String time(DateTime? instant) =>
      instant == null ? '' : ColomboTime.clockOf(instant).format();

  /// `19 Oct 2026 · 10:42`, Colombo time.
  static String dateTime(DateTime? instant) => instant == null
      ? ''
      : '${date(ColomboTime.dayOf(instant))} · ${time(instant)}';

  /// How a list shows when something happened: the time for today, the
  /// weekday within the last week, otherwise the date.
  static String listTime(DateTime? instant, {DateTime? now}) {
    if (instant == null) return '';
    final day = ColomboTime.dayOf(instant);
    final age = ColomboTime.today(now).differenceInDays(day);
    if (age <= 0) return time(instant);
    if (age < 7) return weekdayShort(day.weekday);
    return dayMonth(day);
  }

  /// `1.2 km`
  static String km(num? value) =>
      value == null ? '' : '${value.toStringAsFixed(1)} km';

  /// A distance on the road for a driver: `40 m`, `350 m`, `1.2 km`.
  /// Metres are rounded to tens so the number does not flicker.
  static String distance(num? meters) {
    if (meters == null) return '';
    if (meters >= 1000) return km(meters / 1000);
    return '${(meters / 10).round() * 10} m';
  }

  /// `4.7`
  static String rating(num? value) =>
      value == null ? '' : value.toStringAsFixed(1);

  /// First letters of the first two words: `Nadeesha Perera` gives `NP`.
  static String initials(String? name) {
    final words = (name ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    final letters = words.take(2).map((word) => word[0].toUpperCase());
    return letters.join();
  }

  /// `Nadeesha Perera` gives `Nadeesha`.
  static String firstName(String? name) {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) return '';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  static String _grouped(num value, int decimals) {
    final negative = value < 0;
    final fixed = value.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final digits = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
    return '${negative ? '-' : ''}$buffer$decimalPart';
  }
}
