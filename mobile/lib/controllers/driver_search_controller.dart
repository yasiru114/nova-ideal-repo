import '../core/errors/api_exception.dart';
import '../models/driver.dart';
import '../models/enums.dart';
import '../services/drivers_api.dart';
import 'base_controller.dart';

/// "Find a driver": the result list for one child and a driver's profile.
class DriverSearchController extends BaseController {
  DriverSearchController(this._api);

  final DriversApi _api;

  int? studentId;
  DriverSort sort = DriverSort.nearest;
  List<DriverCard> drivers = [];

  DriverPublic? profile;
  bool profileLoading = false;
  ApiException? profileError;

  // Only the newest search may fill the list: tapping two sort tabs quickly
  // must not let the slower, older reply overwrite the newer one.
  int _searchNumber = 0;

  Future<void> search(int forStudentId, {DriverSort? sortBy}) async {
    studentId = forStudentId;
    sort = sortBy ?? sort;
    final number = ++_searchNumber;
    await runLoad(() async {
      final result = await _api.search(studentId: forStudentId, sort: sort);
      if (number == _searchNumber) drivers = result;
    });
  }

  Future<void> changeSort(DriverSort value) async {
    final id = studentId;
    if (id == null || value == sort) return;
    await search(id, sortBy: value);
  }

  Future<void> loadProfile(int driverId, {int? forStudentId}) async {
    profile = null;
    profileError = null;
    profileLoading = true;
    notify();
    try {
      profile = await _api.profile(driverId, studentId: forStudentId);
    } on ApiException catch (e) {
      profileError = e;
    } finally {
      profileLoading = false;
      notify();
    }
  }
}
