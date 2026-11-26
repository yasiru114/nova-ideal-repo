import '../core/errors/api_exception.dart';
import '../core/formatters/colombo_time.dart';
import '../models/earnings.dart';
import '../services/driver_earnings_api.dart';
import 'base_controller.dart';

/// The driver's Payments tab: each student's fee for a month, and the
/// payouts NovaSys has made.
class DriverEarningsController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  DriverEarningsController({required this._api, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DriverEarningsApi _api;
  final DateTime Function() _clock;

  final Map<Month, Earnings> _byMonth = {};
  Month? _month;

  /// Today in Colombo, for "overdue by 3 days".
  Day get today => ColomboTime.today(_clock());

  Month get currentMonth => Month(today.year, today.month);

  /// The month on screen.
  Month get month => _month ?? currentMonth;

  /// The fees and payouts of [month], once loaded.
  Earnings? get earnings => _byMonth[month];

  /// This month's figures, for the "Unpaid fees" counter on Today.
  Earnings? get thisMonth => _byMonth[currentMonth];

  /// Months ahead have no fees yet, so the switcher stops at this month.
  bool get canGoNext => month.compareTo(currentMonth) < 0;

  /// Loads the month on screen.
  Future<void> load() {
    final wanted = month;
    return runLoad(() async {
      _byMonth[wanted] = await _api.earnings(wanted);
    });
  }

  /// Shows another month, loading it when it has not been seen yet.
  Future<void> showMonth(Month value) async {
    if (value.compareTo(currentMonth) > 0) return;
    _month = value;
    if (_byMonth.containsKey(value)) {
      // Seen before: show it at once, even when the month that was on
      // screen had failed to load.
      loaded = true;
      error = null;
      notify();
      // Still reload quietly: a parent may have paid since.
      await _refresh(value);
      return;
    }
    loaded = false;
    await load();
  }

  Future<void> previousMonth() => showMonth(month.previous);

  Future<void> nextMonth() => showMonth(month.next);

  /// Loads this month's figures without changing the month on screen.
  Future<void> loadThisMonth() => _refresh(currentMonth);

  Future<void> _refresh(Month value) async {
    try {
      _byMonth[value] = await _api.earnings(value);
      if (value == month) {
        loaded = true;
        error = null;
      }
    } on ApiException {
      // The figures on screen stay; pull to refresh shows the error.
    }
    notify();
  }
}
