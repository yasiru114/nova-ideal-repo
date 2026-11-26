import '../models/assignment.dart';
import '../models/driver_route.dart';
import '../models/enums.dart';
import '../models/route_plan.dart';
import '../services/driver_requests_api.dart';
import 'base_controller.dart';

/// "My students" and "My route": who holds a seat with this driver and
/// the planned order of stops for each trip.
class DriverStudentsController extends BaseController {
  DriverStudentsController(this._api);

  final DriverRequestsApi _api;

  List<Assignment> students = [];
  List<DriverRoute> routes = [];

  /// The planned route of the morning or the afternoon trip, if any.
  DriverRoute? routeFor(TripType type) {
    for (final route in routes) {
      if (route.tripType == type) return route;
    }
    return null;
  }

  /// That route as the route screen draws it, with the students' names.
  RoutePlan? planFor(TripType type) {
    final route = routeFor(type);
    return route == null
        ? null
        : RoutePlan.ofRoute(route, students: students);
  }

  Future<void> load() => runLoad(() async {
    students = await _api.students();
    routes = await _api.routes();
  });
}
