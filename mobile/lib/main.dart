import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'views/common/fallback_screens.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorHandlers();
  runApp(const NovaSysApp());
}

/// Errors that already show on the screen where they happened: a widget
/// that failed to build is replaced by [BrokenWidgetNotice], an overflow
/// is only cosmetic and a broken image has its own placeholder.
const Set<String> _shownInPlace = {
  'widgets library',
  'rendering library',
  'image resource service',
};

bool _errorScreenOpen = false;

/// Makes sure the user never sees Flutter's red error box or a frozen
/// screen: every error nobody caught ends in "Something went wrong" with
/// a way back.
void _installErrorHandlers() {
  ErrorWidget.builder = (_) => const BrokenWidgetNotice();

  // Errors Flutter catches itself (a tap handler that throws, for example).
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (!details.silent && !_shownInPlace.contains(details.library)) {
      _showErrorScreen();
    }
  };

  // Everything else, such as a failed Future that nothing awaited.
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) debugPrint('Uncaught error: $error\n$stack');
    _showErrorScreen();
    return true;
  };
}

void _showErrorScreen() {
  if (_errorScreenOpen) return;
  _errorScreenOpen = true;
  // After the current frame, because an error can be reported while the
  // widgets are still being built.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) {
      _errorScreenOpen = false;
      return;
    }
    navigator
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const SomethingWentWrongScreen(),
          ),
        )
        .whenComplete(() => _errorScreenOpen = false);
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}
