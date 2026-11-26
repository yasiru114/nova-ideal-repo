import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/active_trip_controller.dart';
import '../../controllers/driver_earnings_controller.dart';
import '../../controllers/driver_profile_controller.dart';
import '../../controllers/driver_requests_controller.dart';
import '../../controllers/driver_today_controller.dart';
import '../../controllers/notifications_controller.dart';
import '../../controllers/rules_controller.dart';
import '../../controllers/sos_controller.dart';
import '../../controllers/support_controller.dart';
import '../../controllers/trip_location_controller.dart';
import '../../core/routing/routes.dart';
import '../../core/text/app_text.dart';
import '../../models/app_notification.dart';
import '../../models/enums.dart';
import '../common/load_on_start.dart';
import '../common/state_views.dart';
import 'driver_home.dart';
import 'suspended/suspended_screen.dart';
import 'verification/approved_screen.dart';
import 'verification/verification_screen.dart';
import 'widgets/driver_header.dart';

/// The signed-in driver side.
///
/// What a driver may use depends on the state of the account, which
/// [DriverProfileController.stage] works out from `GET /api/driver/profile`:
/// documents to upload, under review, approved but not set up, suspended,
/// or the normal tabs. This widget shows the screen for that stage and
/// starts the data the tabs need.
class DriverShell extends StatefulWidget {
  const DriverShell({super.key});

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell>
    with WidgetsBindingObserver, LoadOnStart<DriverShell> {
  late final DriverProfileController _profile;
  late final NotificationsController _notifications;
  late final SosController _sos;

  /// True once the data of the tabs has been asked for.
  bool _workStarted = false;

  /// The alert whose status screen was already opened, so it is opened
  /// once and not again each time the alert changes.
  int? _shownSosId;

  @override
  void initState() {
    super.initState();
    _profile = context.read<DriverProfileController>();
    _notifications = context.read<NotificationsController>();
    _sos = context.read<SosController>();
    _profile.addListener(_onProfileChanged);
    _sos.addListener(_onSosChanged);
    _notifications.onLive = _onLiveNotification;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void onStart() {
    context.read<RulesController>().load();
    _notifications.start();
    _profile.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _profile.removeListener(_onProfileChanged);
    _sos.removeListener(_onSosChanged);
    _notifications.onLive = null;
    super.dispose();
  }

  /// The tabs' data is loaded the first time the tabs are reached, which
  /// may be long after sign-in (when an admin approves the documents).
  void _onProfileChanged() {
    if (_workStarted || _profile.stage != DriverStage.active) return;
    _workStarted = true;
    _startWork();
  }

  Future<void> _startWork() async {
    final today = context.read<DriverTodayController>();
    final trip = context.read<ActiveTripController>();
    context.read<DriverRequestsController>().load();
    context.read<DriverEarningsController>().loadThisMonth();
    _sos.check();
    await today.load();
    // A trip that was running when the app was closed is taken up again,
    // so its location is shared without the driver having to open it.
    final running = today.running;
    if (running != null && mounted) trip.open(running.id);
  }

  /// Reopening the app during an open alert returns to its status screen.
  void _onSosChanged() {
    final alert = _sos.alert;
    if (alert == null || !_sos.hasOpenAlert || alert.id == _shownSosId) return;
    _shownSosId = alert.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      var alreadyOpen = false;
      Navigator.of(context).popUntil((route) {
        alreadyOpen = route.settings.name == Routes.driverSosStatus;
        return true;
      });
      if (!alreadyOpen) Navigator.of(context).pushNamed(Routes.driverSosStatus);
    });
  }

  /// A live notification means something changed on the server; reload
  /// the data it is about so the screens do not show old information.
  void _onLiveNotification(AppNotification notification) {
    if (!mounted) return;
    switch (notification.type) {
      case NotificationType.verification || NotificationType.system:
        // Approved, rejected, suspended or reinstated by an admin.
        _profile.refresh();
      case NotificationType.request:
        if (_workStarted) context.read<DriverRequestsController>().load();
      case NotificationType.payment:
        if (_workStarted) {
          context.read<DriverEarningsController>().loadThisMonth();
        }
      case NotificationType.absence ||
          NotificationType.trip ||
          NotificationType.attendance:
        if (_workStarted) {
          context.read<DriverTodayController>().refresh();
          context.read<ActiveTripController>().refresh();
        }
      case NotificationType.emergency:
        if (_workStarted) _sos.check();
      case NotificationType.support:
        // An admin answered a ticket, for example an "I can't drive"
        // request whose status screen may be open.
        context.read<SupportController>().load();
      case null:
        break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Whatever happened while the app was in the background was missed.
    _profile.refresh();
    _notifications.load();
    if (!_workStarted) return;
    context.read<DriverTodayController>().refresh();
    context.read<ActiveTripController>().refresh();
    context.read<DriverRequestsController>().load();
    _sos.check();
    // The driver may be coming back from the settings, where location
    // was switched on or allowed: try to share the position again.
    final sharing = context.read<TripLocationController>();
    if (sharing.problem != null) sharing.retry();
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<DriverProfileController>();
    return switch (profile.stage) {
      DriverStage.suspended => const SuspendedScreen(),
      DriverStage.documents ||
      DriverStage.underReview => const VerificationScreen(),
      DriverStage.setup => const ApprovedScreen(),
      DriverStage.active => const DriverHome(),
      null => _Opening(controller: profile),
    };
  }
}

/// Shown until the driver's account has loaded: a spinner, or why it
/// could not be loaded with a way to try again or sign out.
class _Opening extends StatelessWidget {
  const _Opening({required this.controller});

  final DriverProfileController controller;

  @override
  Widget build(BuildContext context) {
    final error = controller.error;
    return Scaffold(
      body: SafeArea(
        child: error == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      context.tr('Opening your account…'),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              )
            : ScrollableFill(
                child: ErrorState(
                  error: error,
                  retrying: controller.loading,
                  onRetry: context.read<DriverProfileController>().load,
                  secondaryLabel: context.tr('Sign out'),
                  onSecondary: () => confirmSignOut(context),
                ),
              ),
      ),
    );
  }
}
