import '../core/errors/api_exception.dart';
import '../models/driver.dart';
import '../models/driver_profile.dart';
import '../models/enums.dart';
import '../models/school.dart';
import '../services/common_api.dart';
import '../services/driver_profile_api.dart';
import 'base_controller.dart';

/// Which part of the driver side a driver may use right now.
enum DriverStage {
  /// An administrator has suspended the account.
  suspended,

  /// Documents are still missing, or were rejected and must be replaced.
  documents,

  /// The documents are with an administrator.
  underReview,

  /// Approved, but the vehicle, price, schools or home point are missing.
  setup,

  /// Everything is in place: the normal tabs.
  active,
}

/// The signed-in driver's account. The driver shell asks it for the
/// [stage] and shows the matching screen.
class DriverProfileController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  DriverProfileController({required this._api, required this._common});

  final DriverProfileApi _api;
  final CommonApi _common;

  DriverProfile? profile;

  /// True after "Finish later": the tabs are shown although the account is
  /// not complete yet. Kept for this sign-in only, so the reminder returns
  /// the next time the app is opened.
  bool setupPostponed = false;

  /// The schools NovaSys serves, for the "schools you travel to" step.
  List<School> schools = [];
  bool schoolsLoading = false;
  ApiException? schoolsError;

  /// Null until the profile has loaded.
  DriverStage? get stage {
    final current = profile;
    if (current == null) return null;
    // Suspension comes first: it overrides every other state.
    if (current.suspended) return DriverStage.suspended;
    switch (current.verificationStatus) {
      case VerificationStatus.pendingDocuments ||
          VerificationStatus.rejected ||
          null:
        return DriverStage.documents;
      case VerificationStatus.underReview:
        return DriverStage.underReview;
      case VerificationStatus.approved:
        return current.profileComplete || setupPostponed
            ? DriverStage.active
            : DriverStage.setup;
    }
  }

  /// True while the "Complete your account" reminder should show.
  bool get needsSetup {
    final current = profile;
    return current != null && current.isApproved && !current.profileComplete;
  }

  /// How many of the four setup steps are finished.
  int get setupStepsDone {
    final current = profile;
    if (current == null) return 0;
    return [
      current.vehicle != null,
      (current.pricePerKm ?? 0) > 0,
      current.schools.isNotEmpty,
      current.homePoint != null,
    ].where((done) => done).length;
  }

  Future<void> load() => runLoad(() async {
    profile = await _api.profile();
  });

  /// Reloads quietly, keeping the current screen. Used when the app comes
  /// back to the foreground and when a verification alert arrives, because
  /// an administrator may have approved or suspended the account.
  Future<void> refresh() async {
    if (!loaded) return load();
    try {
      profile = await _api.profile();
      error = null;
    } on ApiException {
      // The last known profile stays; the next refresh tries again.
    }
    notify();
  }

  /// Replaces the profile with one the server just returned (after the
  /// documents were submitted).
  void apply(DriverProfile updated) {
    profile = updated;
    loaded = true;
    notify();
  }

  void postponeSetup() {
    setupPostponed = true;
    notify();
  }

  /// Saves the vehicle, then reloads the profile: seats and
  /// `profileComplete` are worked out by the server.
  Future<ActionResult<Vehicle>> saveVehicle(VehicleInput input) =>
      runAction(() async {
        final vehicle = await _api.saveVehicle(input);
        profile = await _api.profile();
        return vehicle;
      });

  Future<ActionResult<DriverProfile>> saveProfile(DriverProfileInput input) =>
      runAction(() async {
        final updated = await _api.saveProfile(input);
        profile = updated;
        return updated;
      });

  Future<void> loadSchools({bool force = false}) async {
    if (schoolsLoading || (schools.isNotEmpty && !force)) return;
    schoolsLoading = true;
    schoolsError = null;
    notify();
    try {
      schools = await _common.schools();
    } on ApiException catch (e) {
      schoolsError = e;
    } finally {
      schoolsLoading = false;
      notify();
    }
  }
}
