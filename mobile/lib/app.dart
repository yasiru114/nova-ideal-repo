import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'controllers/app_settings_controller.dart';
import 'controllers/auth_controller.dart';
import 'controllers/connectivity_controller.dart';
import 'core/routing/app_router.dart';
import 'core/routing/routes.dart';
import 'core/text/app_text.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'models/enums.dart';
import 'providers.dart';
import 'views/common/dialogs.dart';
import 'views/common/offline_banner.dart';

/// The one navigator of the app. It is global so that the session listener
/// and the uncaught-error handler can open a screen without a context.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// The root widget: providers on top, then the MaterialApp.
class NovaSysApp extends StatelessWidget {
  const NovaSysApp({super.key, this.overrides = const AppOverrides()});

  /// Fakes for tests; the real app passes none.
  final AppOverrides overrides;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: appProviders(overrides),
      child: const _AppView(),
    );
  }
}

class _AppView extends StatefulWidget {
  const _AppView();

  @override
  State<_AppView> createState() => _AppViewState();
}

class _AppViewState extends State<_AppView> {
  // Built once; building a theme on every rebuild would be wasteful.
  final ThemeData _light = AppTheme.light();
  final ThemeData _dark = AppTheme.dark();

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Start-up order matters: the saved server address must be known
  /// before the saved session is checked against that server.
  Future<void> _start() async {
    final settings = context.read<AppSettingsController>();
    final connectivity = context.read<ConnectivityController>();
    final auth = context.read<AuthController>();
    await settings.load();
    connectivity.start();
    await auth.restore();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsController>();
    return MaterialApp(
      title: 'NovaSys',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      theme: _light,
      darkTheme: _dark,
      themeMode: switch (settings.theme) {
        ThemeChoice.system => ThemeMode.system,
        ThemeChoice.light => ThemeMode.light,
        ThemeChoice.dark => ThemeMode.dark,
      },
      onGenerateRoute: AppRouter.onGenerateRoute,
      onGenerateInitialRoutes: AppRouter.onGenerateInitialRoutes,
      builder: (context, child) => _SessionListener(
        child: _SessionScope(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}

/// Creates the controllers of the signed-in session above the navigator,
/// so every screen of that session shares them. The key makes Flutter
/// throw them away and build new ones whenever the session changes.
class _SessionScope extends StatelessWidget {
  const _SessionScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sessionId = context.select<AuthController, int>((a) => a.sessionId);
    final role = context.select<AuthController, UserRole?>((a) => a.user?.role);
    return MultiProvider(
      key: ValueKey(sessionId),
      providers: sessionProviders(role),
      child: _AppFrame(child: child),
    );
  }
}

/// Reacts to sign-in, sign-out and an expired session.
class _SessionListener extends StatefulWidget {
  const _SessionListener({required this.child});

  final Widget child;

  @override
  State<_SessionListener> createState() => _SessionListenerState();
}

class _SessionListenerState extends State<_SessionListener> {
  late final AuthController _auth;
  late int _sessionId;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthController>();
    _sessionId = _auth.sessionId;
    _auth.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (_auth.sessionId != _sessionId) {
      _sessionId = _auth.sessionId;
      // Whatever was open belonged to the previous session.
      appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
    if (_auth.sessionExpired) _showSessionExpired();
  }

  /// One dialog, however many requests failed with 401 at the same time.
  Future<void> _showSessionExpired() async {
    if (_dialogOpen) return;
    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null) return;
    _dialogOpen = true;
    await messageDialog(
      navigatorContext,
      title: navigatorContext.tr('Session expired'),
      message: navigatorContext.tr(
        'For your security you have been signed out. Sign in again to '
        'continue.',
      ),
      buttonLabel: navigatorContext.tr('Sign in'),
    );
    _dialogOpen = false;
    _auth.acknowledgeSessionExpired();
    if (!_auth.isSignedIn) {
      appNavigatorKey.currentState?.pushNamed(Routes.signIn);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What surrounds every screen: the offline banner on top and, in a wide
/// browser window, a phone-width column in the middle.
class _AppFrame extends StatelessWidget {
  const _AppFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final offline = context.select<ConnectivityController, bool>(
      (connectivity) => connectivity.offline,
    );
    final media = MediaQuery.of(context);
    final width = math.min(media.size.width, AppSizes.maxContentWidth);
    // Screens ask MediaQuery for the width, so it has to match the column.
    final framed = media.copyWith(size: Size(width, media.size.height));
    return ColoredBox(
      color: context.palette.neutralSoft,
      child: Center(
        child: SizedBox(
          width: width,
          child: MediaQuery(
            data: framed,
            child: Column(
              children: [
                const OfflineBanner(),
                Expanded(
                  child: MediaQuery(
                    // The banner already keeps clear of the status bar.
                    data: offline
                        ? framed.removePadding(removeTop: true)
                        : framed,
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
