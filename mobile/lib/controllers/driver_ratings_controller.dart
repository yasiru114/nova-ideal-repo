import '../models/driver.dart';
import '../services/driver_profile_api.dart';
import 'base_controller.dart';

/// The ratings parents gave this driver.
class DriverRatingsController extends BaseController {
  DriverRatingsController(this._api);

  final DriverProfileApi _api;

  /// Newest first, as the server sends them.
  List<Review> reviews = [];

  /// How many reviews gave each number of stars, from 5 down to 1.
  Map<int, int> get starCounts => {
    for (var stars = 5; stars >= 1; stars--)
      stars: reviews.where((review) => review.stars == stars).length,
  };

  Future<void> load() => runLoad(() async {
    reviews = await _api.ratings();
  });
}
