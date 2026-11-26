import '../models/driver.dart';
import '../models/enums.dart';
import '../models/json.dart';
import 'api_client.dart';

/// Driver search, public profiles and ratings, as seen by a parent.
class DriversApi {
  DriversApi(this._client);

  final ApiClient _client;

  /// `GET /api/parent/drivers?studentId=&sort=`: verified drivers who
  /// travel to the child's school, with distance and fee for that child.
  Future<List<DriverCard>> search({
    required int studentId,
    DriverSort sort = DriverSort.nearest,
  }) async => asList(
    await _client.get(
      '/api/parent/drivers',
      query: {'studentId': studentId, 'sort': sort.wire},
    ),
    DriverCard.fromJson,
  );

  /// `GET /api/parent/drivers/{driverId}?studentId=`
  Future<DriverPublic> profile(int driverId, {int? studentId}) async =>
      DriverPublic.fromJson(
        asMap(
          await _client.get(
            '/api/parent/drivers/$driverId',
            query: {'studentId': studentId},
          ),
        ),
      );

  /// `POST /api/parent/ratings`: one rating per driver and month; rating
  /// again in the same month replaces it.
  Future<Review> rate(RatingInput input) async => Review.fromJson(
    asMap(await _client.post('/api/parent/ratings', body: input.toJson())),
  );
}
