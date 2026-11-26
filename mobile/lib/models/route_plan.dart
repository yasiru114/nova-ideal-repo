import '../core/formatters/formatters.dart';
import 'assignment.dart';
import 'driver_route.dart';
import 'enums.dart';
import 'geo_point.dart';
import 'trip_detail.dart';
import 'trip_phase.dart';

/// One stop of a [RoutePlan].
class PlannedStop {
  const PlannedStop({
    required this.number,
    required this.name,
    this.key,
    this.phase,
    this.atSchool = false,
    this.point,
    this.road = const [],
    this.km,
    this.minutes,
    this.people = const [],
    this.healthNotes = const [],
    this.done = false,
  });

  /// Its place in the driving order, counted from 1.
  final int number;
  final String name;

  /// The stop's key on a trip; a stored route has none.
  final String? key;

  /// The part of the trip it belongs to.
  final TripPhase? phase;

  /// A school, not a home.
  final bool atSchool;
  final GeoPoint? point;

  /// The roads from the stop before it (for the first stop, from the
  /// start point), with their length and driving time.
  final List<GeoPoint> road;
  final double? km;
  final int? minutes;

  /// First names of the students who get on or off here.
  final List<String> people;

  /// Allergies and medical notes of the students who get ON here, each
  /// as "Sanuli: Peanuts (severe)", for the driver to read beforehand.
  final List<String> healthNotes;
  final bool done;
}

/// A route as the driver's screens draw it: where it starts, every stop
/// in driving order with the road to it, and the totals.
///
/// A trip of today and a stored route come from the server in different
/// shapes. Both are turned into this one, so the same map and the same
/// list of stops show either.
class RoutePlan {
  const RoutePlan({
    this.tripType,
    this.start,
    this.stops = const [],
    this.totalKm,
    this.minutes,
    this.roadBased = true,
  });

  /// The route of a trip of today.
  factory RoutePlan.ofTrip(TripDetail trip) => RoutePlan(
    tripType: trip.trip.tripType,
    start: trip.startPoint,
    totalKm: trip.totalDistanceKm,
    minutes: trip.estimatedMinutes,
    roadBased: trip.roadBased,
    stops: [
      for (final (index, stop) in trip.stops.indexed)
        PlannedStop(
          number: index + 1,
          name: stop.name ?? '',
          key: stop.key,
          phase: trip.phaseOf(stop),
          atSchool: stop.isSchool,
          point: stop.point,
          road: trip.legTo(stop),
          km: stop.distanceFromPreviousKm,
          minutes: stop.minutesFromPrevious,
          people: [
            for (final entry in trip.studentsAt(stop)) entry.firstName,
          ],
          healthNotes: [
            if (trip.isBoardingStop(stop))
              for (final entry in trip.studentsAt(stop))
                if (entry.hasHealthNote)
                  '${entry.firstName}: ${entry.healthNote}',
          ],
          done: stop.done,
        ),
    ],
  );

  /// A stored route. It lists one stop for each student, so students who
  /// live at the same place are joined into one stop here, as they are
  /// on a trip. [students] gives their names, addresses and schools.
  factory RoutePlan.ofRoute(
    DriverRoute route, {
    List<Assignment> students = const [],
  }) {
    // The students who travel on this route, in driving order.
    final riders = [
      for (final stop in route.stops) ?_studentOf(stop, students),
    ];
    final stops = <PlannedStop>[];
    GeoPoint? start;
    RouteStop? previous;
    for (final stop in route.stops) {
      if (stop.isStart) {
        start = stop.point;
        continue;
      }
      final people = _peopleAt(stop, riders);
      final samePlace =
          previous != null &&
          !stop.isSchool &&
          previous.stopType == stop.stopType &&
          previous.point == stop.point;
      if (samePlace) {
        final last = stops.removeLast();
        stops.add(
          PlannedStop(
            number: last.number,
            name: last.name,
            phase: last.phase,
            point: last.point,
            road: last.road,
            km: last.km,
            minutes: last.minutes,
            people: [...last.people, ...people],
          ),
        );
      } else {
        stops.add(
          PlannedStop(
            number: stops.length + 1,
            name:
                _studentOf(stop, students)?.pickupAddress ?? stop.name ?? '',
            phase: route.phaseOf(stop),
            atSchool: stop.isSchool,
            point: stop.point,
            road: route.legTo(stop),
            km: stop.distanceFromPreviousKm,
            minutes: stop.minutesFromPrevious,
            people: people,
          ),
        );
      }
      previous = stop;
    }
    return RoutePlan(
      tripType: route.tripType,
      start: start,
      totalKm: route.totalDistanceKm,
      minutes: route.estimatedMinutes,
      roadBased: route.roadBased,
      stops: stops,
    );
  }

  final TripType? tripType;

  /// Where the driver sets off from.
  final GeoPoint? start;

  /// In driving order.
  final List<PlannedStop> stops;
  final double? totalKm;
  final int? minutes;

  /// False when the roads are only straight lines, because the server
  /// could not reach its road-routing service.
  final bool roadBased;

  /// The first stop that is not done: where the driver goes next.
  PlannedStop? get next {
    for (final stop in stops) {
      if (!stop.done) return stop;
    }
    return null;
  }

  /// The part of the trip that is under way; null once every stop is
  /// done.
  TripPhase? get phase => next?.phase;

  /// The stops of one part of the trip, in driving order.
  List<PlannedStop> stopsOf(TripPhase phase) => [
    for (final stop in stops)
      if (stop.phase == phase) stop,
  ];

  /// Every point of the route, to zoom a map to all of it.
  List<GeoPoint> get points => [
    ?start,
    for (final stop in stops) ...[...stop.road, ?stop.point],
  ];

  static Assignment? _studentOf(RouteStop stop, List<Assignment> students) {
    final id = stop.studentId;
    if (id == null) return null;
    for (final student in students) {
      if (student.studentId == id) return student;
    }
    return null;
  }

  /// First names of the [riders] who get on or off at a stored stop. A
  /// home belongs to one student; a school stop does not say who goes
  /// there, so the school named in each student's record decides.
  static List<String> _peopleAt(RouteStop stop, List<Assignment> riders) {
    final names = <String>[];
    for (final rider in riders) {
      final here = stop.isSchool
          ? rider.schoolName == stop.name
          : rider.studentId == stop.studentId;
      final name = Fmt.firstName(rider.studentName);
      if (here && name.isNotEmpty) names.add(name);
    }
    return names;
  }
}
