import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../services/preferences_store.dart';

/// The theme choice offered under Account.
enum ThemeChoice { system, light, dark }

/// Settings kept on the device: the theme and the server address.
class AppSettingsController extends ChangeNotifier {
  // `required this._store` is passed by callers as `store:`.
  AppSettingsController({required this._store, required this.defaultBaseUrl});

  static const String _themeKey = 'theme';
  static const String _serverKey = 'server_url';

  final PreferencesStore _store;

  /// From `--dart-define=API_BASE_URL` or the platform default.
  final String defaultBaseUrl;

  ThemeChoice theme = ThemeChoice.system;

  /// The address saved through "Server settings", or null.
  String? serverUrlOverride;

  /// The address every request goes to.
  String get baseUrl => serverUrlOverride ?? defaultBaseUrl;

  Future<void> load() async {
    final savedTheme = await _store.read(_themeKey);
    theme = ThemeChoice.values.firstWhere(
      (choice) => choice.name == savedTheme,
      orElse: () => ThemeChoice.system,
    );
    final savedServer = await _store.read(_serverKey);
    if (savedServer != null &&
        AppConfig.validateServerUrl(savedServer) == null) {
      serverUrlOverride = AppConfig.normaliseBaseUrl(savedServer);
    }
    notifyListeners();
  }

  Future<void> setTheme(ThemeChoice value) async {
    theme = value;
    notifyListeners();
    await _store.write(_themeKey, value.name);
  }

  /// Saves a new server address. Returns the problem in English when the
  /// address is not a usable http or https URL, otherwise null.
  Future<String?> setServerUrl(String url) async {
    final problem = AppConfig.validateServerUrl(url);
    if (problem != null) return problem;
    serverUrlOverride = AppConfig.normaliseBaseUrl(url);
    notifyListeners();
    await _store.write(_serverKey, serverUrlOverride!);
    return null;
  }

  /// Goes back to the built-in address.
  Future<void> resetServerUrl() async {
    serverUrlOverride = null;
    notifyListeners();
    await _store.remove(_serverKey);
  }
}
