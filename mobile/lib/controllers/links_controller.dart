import '../services/launcher_service.dart';

/// Hands things to other apps on the device: a phone number to the
/// dialler, a web page to the browser. Views call this instead of the
/// service so that every outside action goes through a controller.
class LinksController {
  LinksController(this._launcher);

  final LauncherService _launcher;

  /// Returns false when the device cannot place calls (a web browser, a
  /// tablet without a SIM); the view then shows the number instead.
  Future<bool> call(String? phone) async {
    final number = (phone ?? '').trim();
    if (number.isEmpty) return false;
    return _launcher.call(number);
  }

  Future<bool> openWebPage(String url) => _launcher.openWebPage(url);
}
