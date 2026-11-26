import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../core/errors/api_exception.dart';
import '../../core/text/app_text.dart';
import '../../models/enums.dart';
import '../common/dialogs.dart';
import '../common/state_views.dart';
import '../driver/driver_shell.dart';
import '../parent/parent_shell.dart';
import 'server_settings_sheet.dart';
import 'splash_screen.dart';
import 'welcome_screen.dart';

/// The first route of the app. It shows the screen that matches the
/// sign-in state and, once signed in, the side that matches the role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    switch (auth.status) {
      case AuthStatus.restoring:
        return const SplashScreen();
      case AuthStatus.restoreFailed:
        return _RestoreFailedScreen(
          error: auth.error ?? const ApiException.noConnection(),
        );
      case AuthStatus.signedOut:
        return const WelcomeScreen();
      case AuthStatus.signedIn:
        return switch (auth.user?.role) {
          UserRole.parent => const ParentShell(),
          UserRole.driver => const DriverShell(),
          _ => const _UnsupportedRoleScreen(),
        };
    }
  }
}

/// A saved session exists but the server could not be reached to check
/// it. The user can retry, change the server address or sign out.
class _RestoreFailedScreen extends StatelessWidget {
  const _RestoreFailedScreen({required this.error});

  final ApiException error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ErrorState(
                error: error,
                onRetry: () => context.read<AuthController>().restore(),
                secondaryLabel: context.tr('Server settings'),
                onSecondary: () => showServerSettingsSheet(context),
              ),
            ),
            TextButton(
              onPressed: () => _signOut(context),
              child: Text(context.tr('Sign out')),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// Administrators use the web panel; the mobile app has nothing for them.
class _UnsupportedRoleScreen extends StatelessWidget {
  const _UnsupportedRoleScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.desktop_windows_outlined,
          title: context.tr('This account uses the web panel'),
          message: context.tr(
            'The mobile app is for parents and drivers. '
            'Administrators sign in to the NovaSys admin panel in a '
            'browser.',
          ),
          actionLabel: context.tr('Sign out'),
          onAction: () => context.read<AuthController>().signOut(),
        ),
      ),
    );
  }
}

Future<void> _signOut(BuildContext context) async {
  final auth = context.read<AuthController>();
  final confirmed = await confirmDialog(
    context,
    title: context.tr('Sign out?'),
    message: context.tr('You will need your password to sign in again.'),
    confirmLabel: context.tr('Sign out'),
  );
  if (confirmed) await auth.signOut();
}
