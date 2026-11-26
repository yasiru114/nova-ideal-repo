import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/core/theme/app_theme.dart';
import 'package:novasys_mobile/providers.dart';
import 'package:novasys_mobile/services/preferences_store.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/common/app_map.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'fake_api.dart';
import 'fake_services.dart';

/// The size of a common phone, in logical pixels.
const Size phoneScreen = Size(390, 844);

/// A small, older phone. Layouts must not overflow on it.
const Size smallPhoneScreen = Size(320, 568);

bool _fontLoaded = false;

/// Loads the app's real typeface for widget tests. Call it once per file:
/// `setUpAll(loadAppFont);`
///
/// Without it, tests measure text with the built-in test font, which draws
/// every letter as a wide square and so reports overflows that no phone
/// would show.
Future<void> loadAppFont() async {
  if (_fontLoaded) return;
  _fontLoaded = true;
  final loader = FontLoader('PlusJakartaSans');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('assets/fonts/PlusJakartaSans-$weight.ttf')
        .readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
  // The engine announces a new font with a message. Let it arrive now and
  // not in the middle of the first test.
  await Future<void>.delayed(const Duration(milliseconds: 50));
}

/// Prepares a widget test to look like the app on a phone: a phone-sized
/// screen instead of the 800x600 test default, and no map tiles, so a
/// test never touches the network.
void usePhone(
  WidgetTester tester, {
  Size size = phoneScreen,
  double textScale = 1,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  AppMap.tilesEnabled = false;
  addTearDown(() => AppMap.tilesEnabled = true);

  // A tap that lands beside its target fails the test instead of only
  // printing a warning, so a test cannot pass without pressing anything.
  WidgetController.hitTestWarningShouldBeFatal = true;
}

/// Taps [target], first scrolling it into view when it is below the edge
/// of the screen (as a user would on a small phone).
Future<void> tapVisible(WidgetTester tester, Finder target) async {
  // Typing scrolls the text field into view; a list that is still moving
  // ignores taps, so let that finish first.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
}

/// Lets running requests finish and the screen redraw (about one second
/// of app time). `pumpAndSettle` cannot be used on screens that are
/// loading, because the grey placeholders pulse for ever.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Fakes for everything that touches the device or the network, with
/// [api] as the server.
AppOverrides fakeOverrides(
  FakeApi api, {
  MemoryPreferencesStore? preferences,
  MemoryTokenStorage? tokens,
  FakeRealtime? realtime,
  FakeConnectivity? connectivity,
  FakeLocation? location,
  FakeLauncher? launcher,
  FakeFilePicker? filePicker,
}) => AppOverrides(
  httpClient: api.httpClient,
  preferences: preferences ?? MemoryPreferencesStore(),
  tokens: tokens ?? MemoryTokenStorage(),
  realtime: realtime ?? FakeRealtime(),
  connectivity: connectivity ?? FakeConnectivity(),
  location: location ?? FakeLocation(),
  launcher: launcher ?? FakeLauncher(),
  filePicker: filePicker ?? FakeFilePicker(),
  defaultBaseUrl: FakeApi.baseUrl,
);

/// Shows one screen or widget with the app's theme, the way `NovaSysApp`
/// wraps every screen.
Widget inApp(
  Widget child, {
  List<SingleChildWidget> providers = const [],
  bool dark = false,
}) {
  final app = MaterialApp(
    theme: dark ? AppTheme.dark() : AppTheme.light(),
    home: child,
  );
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}
