import '../core/errors/api_exception.dart';
import '../services/common_api.dart';
import 'app_settings_controller.dart';
import 'base_controller.dart';

/// The "Server settings" sheet on the sign-in screen: saves the backend
/// address on the device and checks that a server answers there.
class ServerSettingsController extends BaseController {
  // `required this._settings` is passed by callers as `settings:`.
  ServerSettingsController({required this._settings, required this._api});

  final AppSettingsController _settings;
  final CommonApi _api;

  /// Null until an address has been tested; then whether it answered.
  bool? serverAnswers;

  /// Why the test failed, when [serverAnswers] is false.
  ApiException? testError;

  String get currentUrl => _settings.baseUrl;

  String get defaultUrl => _settings.defaultBaseUrl;

  bool get usingDefault => _settings.serverUrlOverride == null;

  /// Saves [url] and tests it. Returns the problem in English when the
  /// address is not a valid http or https URL, otherwise null.
  Future<String?> save(String url) async {
    final problem = await _settings.setServerUrl(url);
    if (problem != null) return problem;
    await test();
    return null;
  }

  /// Goes back to the built-in address and tests it.
  Future<void> useDefault() async {
    await _settings.resetServerUrl();
    await test();
  }

  /// Asks the server's health endpoint whether it is there.
  Future<void> test() async {
    serverAnswers = null;
    testError = null;
    final result = await runAction(_api.isHealthy);
    if (result.ignored) return;
    serverAnswers = result.value ?? false;
    testError = result.error;
    notify();
  }

  /// Forgets the last test result when the sheet is opened again.
  void clearResult() {
    serverAnswers = null;
    testError = null;
  }
}
