import '../core/formatters/colombo_time.dart';
import '../models/attendance.dart';
import '../models/driver.dart';
import '../models/enums.dart';
import '../services/drivers_api.dart';
import '../services/tracking_api.dart';
import 'base_controller.dart';

/// What the calendar shows for one day.
enum DayMark {
  /// The child boarded at least one trip.
  travelled,

  /// The child was marked absent and did not travel.
  absent,

  /// A past day without any trip for the child (holiday, weekend).
  noTrip,

  /// Today or later: trips are planned but have not happened yet.
  upcoming,
}

/// The "Trip & attendance" calendar for one child, and the monthly driver
/// rating shown under it.
class AttendanceController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  AttendanceController({
    required this._api,
    required this._driversApi,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TrackingApi _api;
  final DriversApi _driversApi;
  final DateTime Function() _clock;

  int? studentId;
  late Month month = currentMonth;
  AttendanceMonth? data;
  Day? selectedDay;

  /// The review sent from this screen, shown as a thank-you card.
  Review? submittedReview;

  Day get today => ColomboTime.today(_clock());

  Month get currentMonth => Month(today.year, today.month);

  /// Future months have nothing to show.
  bool get canGoForward => month.compareTo(currentMonth) < 0;

  /// Opens the calendar for a child on the current month.
  Future<void> open(int forStudentId) {
    studentId = forStudentId;
    month = currentMonth;
    selectedDay = today;
    data = null;
    loaded = false;
    submittedReview = null;
    return load();
  }

  Future<void> showMonth(Month value) {
    month = value;
    selectedDay = value == currentMonth ? today : null;
    data = null;
    loaded = false;
    return load();
  }

  Future<void> load() async {
    final id = studentId;
    if (id == null) return;
    final requested = month;
    await runLoad(() async {
      final result = await _api.attendance(id, requested);
      if (requested == month && id == studentId) data = result;
    });
  }

  void selectDay(Day day) {
    selectedDay = day;
    notify();
  }

  List<AttendanceEntry> entriesFor(Day day) => [
    for (final entry in data?.entries ?? const <AttendanceEntry>[])
      if (entry.date == day) entry,
  ];

  AttendanceEntry? entryFor(Day day, TripType type) {
    for (final entry in entriesFor(day)) {
      if (entry.tripType == type) return entry;
    }
    return null;
  }

  /// Null for a day after today that has no trips yet.
  DayMark? markFor(Day day) {
    final entries = [
      for (final entry in entriesFor(day))
        if (entry.tripStatus != TripStatus.cancelled) entry,
    ];
    if (entries.any((entry) => entry.travelled)) return DayMark.travelled;
    if (entries.any((entry) => entry.status == AttendanceStatus.absent)) {
      return DayMark.absent;
    }
    if (entries.isNotEmpty && !day.isBefore(today)) return DayMark.upcoming;
    if (day.isBefore(today)) return DayMark.noTrip;
    return null;
  }

  /// Past days of the month on which the child had no trip.
  int get noTripDays {
    var count = 0;
    for (var d = 0; d < month.dayCount; d++) {
      if (markFor(month.firstDay.addDays(d)) == DayMark.noTrip) count++;
    }
    return count;
  }

  /// Rates the driver for the current month (1 to 5 stars). Rating again
  /// in the same month replaces the earlier rating.
  Future<ActionResult<Review>> rate({
    required int driverId,
    required int stars,
    String? feedback,
  }) => runAction(() async {
    final review = await _driversApi.rate(
      RatingInput(driverId: driverId, stars: stars, feedback: feedback),
    );
    submittedReview = review;
    return review;
  });
}
