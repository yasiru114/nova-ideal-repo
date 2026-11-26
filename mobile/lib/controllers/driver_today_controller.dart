import '../core/errors/api_exception.dart';
import '../core/formatters/colombo_time.dart';
import '../models/enums.dart';
import '../models/tracking.dart';
import '../models/trip_detail.dart';
import '../services/driver_trips_api.dart';
import 'base_controller.dart';

/// A student a parent reported absent today, and for which trips.
class AbsentToday {
  const AbsentToday({required this.entry, required this.trips});

  final RosterEntry entry;

  /// Morning, afternoon or both, in that order.
  final List<TripType> trips;
}

/// The driver's Today tab: today's trips and who will not travel.
class DriverTodayController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  DriverTodayController({required this._api, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DriverTripsApi _api;
  final DateTime Function() _clock;

  /// The morning trip first, as the server sends them.
  List<TripSummary> trips = [];

  /// Each trip's students, by trip id. Loaded for the "Absent today" list.
  Map<int, TripDetail> details = {};

  /// Why the students of the trips could not be loaded, or null. The trip
  /// cards still show; only the absence list is missing.
  ApiException? rosterError;

  Day get today => ColomboTime.today(_clock());

  DateTime get now => _clock();

  /// The trip that is in progress, if any. Only one can run at a time.
  TripSummary? get running {
    for (final trip in trips) {
      if (trip.isRunning) return trip;
    }
    return null;
  }

  /// When [trip] is planned to start, as an instant.
  DateTime? startOf(TripSummary trip) {
    final day = trip.tripDate;
    final time = trip.scheduledStart;
    return day == null || time == null
        ? null
        : ColomboTime.instantOf(day, time);
  }

  /// Minutes until [trip] starts; negative once the time has passed.
  int? minutesUntil(TripSummary trip) =>
      startOf(trip)?.difference(_clock()).inMinutes;

  /// Students reported absent by a parent, one entry per student.
  List<AbsentToday> get absentees {
    final byStudent = <int, AbsentToday>{};
    for (final trip in trips) {
      final type = trip.tripType;
      final detail = details[trip.id];
      if (detail == null || type == null) continue;
      for (final entry in detail.roster) {
        if (!entry.isAbsent) continue;
        final before = byStudent[entry.studentId];
        byStudent[entry.studentId] = AbsentToday(
          entry: before?.entry ?? entry,
          trips: [...?before?.trips, type],
        );
      }
    }
    return byStudent.values.toList();
  }

  Future<void> load() => runLoad(_fetch);

  /// Reloads quietly, keeping what is on screen.
  Future<void> refresh() async {
    if (!loaded) return load();
    try {
      await _fetch();
      error = null;
    } on ApiException {
      // Keep the last list; pull to refresh shows the error.
    }
    notify();
  }

  Future<void> _fetch() async {
    trips = await _api.today();
    await _loadRosters();
  }

  Future<void> _loadRosters() async {
    rosterError = null;
    final loaded = <int, TripDetail>{};
    for (final trip in trips) {
      try {
        loaded[trip.id] = await _api.trip(trip.id);
      } on ApiException catch (e) {
        rosterError = e;
        final previous = details[trip.id];
        if (previous != null) loaded[trip.id] = previous;
      }
    }
    details = loaded;
  }

  /// Takes over a trip another screen just received (after Start, Board,
  /// End trip ...), so the cards never show an older state.
  void applyDetail(TripDetail detail) {
    details = {...details, detail.id: detail};
    trips = [
      for (final trip in trips)
        if (trip.id == detail.id) detail.trip else trip,
    ];
    notify();
  }
}
