/// Build-time and run-time configuration. Pure Dart so it can be unit tested.
class AppConfig {
  const AppConfig._();

  /// Value of `--dart-define=API_BASE_URL=...`; empty when not given.
  static const String definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// The Android emulator reaches the development machine through 10.0.2.2.
  static const String androidEmulatorBaseUrl = 'http://10.0.2.2:8085';
  static const String localBaseUrl = 'http://localhost:8085';

  /// Shown under Account. Keep it equal to `version:` in pubspec.yaml.
  static const String appVersion = '1.0.0';

  /// Sent to the map tile server, as its usage policy requires.
  static const String appPackageName = 'lk.novasys.novasys_mobile';

  static const String mapTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String mapAttributionUrl =
      'https://www.openstreetmap.org/copyright';

  static const Duration requestTimeout = Duration(seconds: 15);
  static const Duration uploadTimeout = Duration(seconds: 60);

  /// How often the tracking screen reloads over REST in case a live event
  /// was missed or the socket is down.
  static const Duration trackingRefresh = Duration(seconds: 20);

  /// How often a driver's phone posts its position during a trip.
  static const Duration locationPublishInterval = Duration(seconds: 5);

  /// A position less exact than this many metres is shown as a weak
  /// signal. It is still sent: a rough position is better than none.
  static const double weakSignalMeters = 60;

  /// With no new position for this long the trip screen says so.
  static const Duration locationSilence = Duration(seconds: 30);

  /// How often the SOS status screen asks the server whether an
  /// administrator has answered, in case a live event was missed.
  static const Duration sosRefresh = Duration(seconds: 10);

  /// How long the SOS button must be held before the alert is sent.
  static const Duration sosHold = Duration(seconds: 3);

  /// The largest document the server accepts.
  static const int maxUploadBytes = 5 * 1024 * 1024;

  /// The file types the server accepts for driver documents.
  static const List<String> documentExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

  /// How fast the "Demo: simulate driving" vehicle moves: 36 km/h, an
  /// ordinary speed for a school van in town.
  static const double simulatedSpeedMetersPerSecond = 10;

  /// A demo drive carries on from the vehicle's last position when that
  /// is this close to the road to the next stop; from further away it
  /// starts at the beginning of that road instead.
  static const double demoJoinMeters = 300;

  /// How often the trip screen asks the server for fresh turn-by-turn
  /// directions while the vehicle's position is known.
  static const Duration directionsRefresh = Duration(seconds: 15);

  /// Further than this from the suggested road, the driver has taken
  /// another way: the trip screen asks for new directions straight away,
  /// though never more often than [directionsMinimumGap].
  static const double offRouteMeters = 60;
  static const Duration directionsMinimumGap = Duration(seconds: 5);

  /// The shortest time the checkout shows "Processing payment". The demo
  /// backend answers at once; without this the step would only flicker.
  static const Duration paymentProcessingTime = Duration(milliseconds: 1200);

  /// The base URL used when the tester has not saved an override.
  static String defaultBaseUrl({
    required bool onAndroid,
    String defined = definedBaseUrl,
  }) {
    if (defined.trim().isNotEmpty) return normaliseBaseUrl(defined);
    return onAndroid ? androidEmulatorBaseUrl : localBaseUrl;
  }

  /// Trims spaces and trailing slashes so paths can be appended safely.
  static String normaliseBaseUrl(String url) {
    var value = url.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  /// Returns a message when [url] is not a usable http or https address,
  /// or null when it is fine.
  static String? validateServerUrl(String url) {
    final value = url.trim();
    if (value.isEmpty) return 'Enter the server address';
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Enter a full address such as http://192.168.1.20:8085';
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return 'The address must start with http:// or https://';
    }
    return null;
  }

  /// `http://host:8085` becomes `ws://host:8085/ws`; https becomes wss.
  static String webSocketUrl(String baseUrl) {
    final uri = Uri.parse(normaliseBaseUrl(baseUrl));
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final port = uri.hasPort ? ':${uri.port}' : '';
    return '$scheme://${uri.host}$port/ws';
  }
}
