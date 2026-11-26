import '../core/formatters/colombo_time.dart';
import '../models/directions.dart';
import '../models/geo_point.dart';
import '../models/json.dart';
import '../models/tracking.dart';
import '../models/trip_detail.dart';
import 'api_client.dart';

/// `/api/driver/trips/**`: running a trip. Every action answers with the
/// whole updated trip, so the caller never has to guess the new state.
class DriverTripsApi {
  DriverTripsApi(this._client);

  static const String _base = '/api/driver/trips';

  final ApiClient _client;

  /// Today's trips, the morning one first.
  Future<List<TripSummary>> today() async =>
      asList(await _client.get('$_base/today'), TripSummary.fromJson);

  /// Trips between two days, for looking back.
  Future<List<TripSummary>> between(Day from, Day to) async => asList(
    await _client.get(_base, query: {'from': from.toIso(), 'to': to.toIso()}),
    TripSummary.fromJson,
  );

  Future<TripDetail> trip(int id) async =>
      TripDetail.fromJson(asMap(await _client.get('$_base/$id')));

  Future<TripDetail> start(int id) => _act('$_base/$id/start');

  /// Refused with 409 while a student is still waiting or on board.
  Future<TripDetail> complete(int id) => _act('$_base/$id/complete');

  Future<TripDetail> board(int id, int studentId) =>
      _act('$_base/$id/students/$studentId/board');

  /// At home in the afternoon [input] carries the name of the adult who
  /// received the child; at a school it is empty.
  Future<TripDetail> dropOff(
    int id,
    int studentId, [
    DropOffInput input = const DropOffInput(),
  ]) => _act('$_base/$id/students/$studentId/drop-off', body: input.toJson());

  /// "No one at home": the child stays on board, the parent is told.
  Future<TripDetail> handoverIssue(int id, int studentId) =>
      _act('$_base/$id/students/$studentId/handover-issue');

  /// The student was not at the stop.
  Future<TripDetail> noShow(int id, int studentId) =>
      _act('$_base/$id/students/$studentId/no-show');

  /// Takes back a Board or a "Not at stop". A drop-off cannot be undone.
  Future<TripDetail> undo(int id, int studentId) =>
      _act('$_base/$id/students/$studentId/undo');

  /// Reports where the vehicle is. Only accepted while the trip is in
  /// progress.
  Future<LocationAck> postLocation(int id, LocationUpdate update) async =>
      LocationAck.fromJson(
        asMap(await _client.post('$_base/$id/location', body: update.toJson())),
      );

  /// How to drive to the next stop that is not done, turn by turn, from
  /// [from]; without it the server starts at the last position it was
  /// sent. Refused with 409 unless the trip is in progress.
  Future<Directions> directions(int id, {GeoPoint? from}) async =>
      Directions.fromJson(
        asMap(
          await _client.get(
            '$_base/$id/directions',
            query: {'lat': from?.latitude, 'lng': from?.longitude},
          ),
        ),
      );

  Future<TripDetail> _act(String path, {Object? body}) async =>
      TripDetail.fromJson(asMap(await _client.post(path, body: body)));
}
