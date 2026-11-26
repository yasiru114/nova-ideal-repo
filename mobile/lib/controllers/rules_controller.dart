import '../models/school.dart';
import '../services/common_api.dart';
import 'base_controller.dart';

/// The business rules from `GET /api/settings` (absence cutoffs, when a
/// bus position counts as stale, the one-way price factor). Until they
/// have loaded, the documented defaults are used.
class RulesController extends BaseController {
  RulesController(this._api);

  final CommonApi _api;

  ServerSettings rules = const ServerSettings();

  Future<void> load() => runLoad(() async {
    rules = await _api.settings();
  });
}
