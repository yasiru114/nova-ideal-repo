import 'package:url_launcher/url_launcher.dart';

/// Hands a phone number or a web page to the device.
abstract class LauncherService {
  /// Opens the dialler with [phone] filled in. Returns false when the
  /// device cannot make calls (a browser, a tablet without a SIM).
  Future<bool> call(String phone);

  Future<bool> openWebPage(String url);
}

class UrlLauncherService implements LauncherService {
  @override
  Future<bool> call(String phone) =>
      _launch(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));

  @override
  Future<bool> openWebPage(String url) => _launch(Uri.parse(url));

  Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
