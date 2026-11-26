import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'controllers/absences_controller.dart';
import 'controllers/active_trip_controller.dart';
import 'controllers/app_settings_controller.dart';
import 'controllers/attendance_controller.dart';
import 'controllers/auth_controller.dart';
import 'controllers/checkout_controller.dart';
import 'controllers/children_controller.dart';
import 'controllers/connectivity_controller.dart';
import 'controllers/driver_documents_controller.dart';
import 'controllers/driver_earnings_controller.dart';
import 'controllers/driver_leave_controller.dart';
import 'controllers/driver_nav_controller.dart';
import 'controllers/driver_profile_controller.dart';
import 'controllers/driver_ratings_controller.dart';
import 'controllers/driver_requests_controller.dart';
import 'controllers/driver_search_controller.dart';
import 'controllers/driver_students_controller.dart';
import 'controllers/driver_today_controller.dart';
import 'controllers/links_controller.dart';
import 'controllers/location_controller.dart';
import 'controllers/notifications_controller.dart';
import 'controllers/parent_nav_controller.dart';
import 'controllers/payments_controller.dart';
import 'controllers/requests_controller.dart';
import 'controllers/rules_controller.dart';
import 'controllers/server_settings_controller.dart';
import 'controllers/sos_controller.dart';
import 'controllers/support_controller.dart';
import 'controllers/tracking_controller.dart';
import 'controllers/trip_directions_controller.dart';
import 'controllers/trip_location_controller.dart';
import 'core/config/app_config.dart';
import 'models/enums.dart';
import 'services/absences_api.dart';
import 'services/api_client.dart';
import 'services/auth_api.dart';
import 'services/common_api.dart';
import 'services/connectivity_service.dart';
import 'services/driver_earnings_api.dart';
import 'services/driver_profile_api.dart';
import 'services/driver_requests_api.dart';
import 'services/driver_sos_api.dart';
import 'services/driver_trips_api.dart';
import 'services/drivers_api.dart';
import 'services/file_picker_service.dart';
import 'services/launcher_service.dart';
import 'services/location_service.dart';
import 'services/notifications_api.dart';
import 'services/payments_api.dart';
import 'services/preferences_store.dart';
import 'services/realtime_service.dart';
import 'services/requests_api.dart';
import 'services/students_api.dart';
import 'services/support_api.dart';
import 'services/token_storage.dart';
import 'services/tracking_api.dart';

// This file is the one place where the layers are joined together:
// services are created, and each controller is given the services it
// needs. Views then find a controller with `context.watch<...>()`.
//
// There are two groups:
//  * [appProviders] live for as long as the app runs.
//  * [sessionProviders] are created again at every sign-in and thrown
//    away at sign-out, so one account can never see another's data.

/// Replacements for the parts that touch the device or the network.
/// The real app passes none; tests pass fakes.
class AppOverrides {
  const AppOverrides({
    this.httpClient,
    this.preferences,
    this.tokens,
    this.realtime,
    this.location,
    this.connectivity,
    this.launcher,
    this.filePicker,
    this.defaultBaseUrl,
  });

  final http.Client? httpClient;
  final PreferencesStore? preferences;
  final TokenStorage? tokens;
  final RealtimeService? realtime;
  final LocationService? location;
  final ConnectivityService? connectivity;
  final LauncherService? launcher;
  final FilePickerService? filePicker;
  final String? defaultBaseUrl;
}

/// Services and the controllers that exist whether or not anyone is
/// signed in.
List<SingleChildWidget> appProviders([
  AppOverrides overrides = const AppOverrides(),
]) => [
  // Settings come first: the server address is read from them.
  ChangeNotifierProvider<AppSettingsController>(
    create: (_) => AppSettingsController(
      store: overrides.preferences ?? SharedPreferencesStore(),
      defaultBaseUrl:
          overrides.defaultBaseUrl ??
          AppConfig.defaultBaseUrl(
            onAndroid:
                !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
          ),
    ),
  ),

  // Services (the "how": HTTP, socket, device).
  Provider<ApiClient>(
    create: (context) {
      final settings = context.read<AppSettingsController>();
      return ApiClient(
        baseUrl: () => settings.baseUrl,
        httpClient: overrides.httpClient,
      );
    },
  ),
  Provider<RealtimeService>(
    create: (context) {
      final settings = context.read<AppSettingsController>();
      return overrides.realtime ??
          StompRealtimeService(baseUrl: () => settings.baseUrl);
    },
    dispose: (_, realtime) => realtime.disconnect(),
  ),
  Provider<TokenStorage>(
    create: (_) => overrides.tokens ?? SecureTokenStorage(),
  ),
  Provider<AuthApi>(create: (c) => AuthApi(c.read<ApiClient>())),
  Provider<CommonApi>(create: (c) => CommonApi(c.read<ApiClient>())),
  Provider<StudentsApi>(create: (c) => StudentsApi(c.read<ApiClient>())),
  Provider<DriversApi>(create: (c) => DriversApi(c.read<ApiClient>())),
  Provider<RequestsApi>(create: (c) => RequestsApi(c.read<ApiClient>())),
  Provider<TrackingApi>(create: (c) => TrackingApi(c.read<ApiClient>())),
  Provider<AbsencesApi>(create: (c) => AbsencesApi(c.read<ApiClient>())),
  Provider<PaymentsApi>(create: (c) => PaymentsApi(c.read<ApiClient>())),
  Provider<NotificationsApi>(
    create: (c) => NotificationsApi(c.read<ApiClient>()),
  ),
  Provider<SupportApi>(create: (c) => SupportApi(c.read<ApiClient>())),
  Provider<DriverProfileApi>(
    create: (c) => DriverProfileApi(c.read<ApiClient>()),
  ),
  Provider<DriverRequestsApi>(
    create: (c) => DriverRequestsApi(c.read<ApiClient>()),
  ),
  Provider<DriverTripsApi>(create: (c) => DriverTripsApi(c.read<ApiClient>())),
  Provider<DriverSosApi>(create: (c) => DriverSosApi(c.read<ApiClient>())),
  Provider<DriverEarningsApi>(
    create: (c) => DriverEarningsApi(c.read<ApiClient>()),
  ),
  // Device services that a controller of the driver side needs directly.
  Provider<LocationService>(
    create: (_) => overrides.location ?? GeolocatorLocationService(),
  ),
  Provider<FilePickerService>(
    create: (_) => overrides.filePicker ?? DeviceFilePickerService(),
  ),

  // Controllers that outlive a session.
  ChangeNotifierProvider<AuthController>(
    create: (c) => AuthController(
      api: c.read<AuthApi>(),
      client: c.read<ApiClient>(),
      tokens: c.read<TokenStorage>(),
      realtime: c.read<RealtimeService>(),
    ),
  ),
  ChangeNotifierProvider<ConnectivityController>(
    create: (c) => ConnectivityController(
      service: overrides.connectivity ?? DeviceConnectivityService(),
      client: c.read<ApiClient>(),
    ),
  ),
  ChangeNotifierProvider<ServerSettingsController>(
    create: (c) => ServerSettingsController(
      settings: c.read<AppSettingsController>(),
      api: c.read<CommonApi>(),
    ),
  ),
  ChangeNotifierProvider<LocationController>(
    create: (c) => LocationController(c.read<LocationService>()),
  ),
  Provider<LinksController>(
    create: (_) => LinksController(overrides.launcher ?? UrlLauncherService()),
  ),
];

/// The controllers of one signed-in session, chosen by role.
List<SingleChildWidget> sessionProviders(UserRole? role) => [
  ...sharedSessionControllers,
  if (role == UserRole.parent) ...parentControllers,
  if (role == UserRole.driver) ...driverControllers,
];

/// Used by both roles: Help & support, alerts and the business rules.
final List<SingleChildWidget> sharedSessionControllers = [
  ChangeNotifierProvider<SupportController>(
    create: (c) => SupportController(c.read<SupportApi>()),
  ),
  ChangeNotifierProvider<NotificationsController>(
    create: (c) => NotificationsController(
      api: c.read<NotificationsApi>(),
      realtime: c.read<RealtimeService>(),
    ),
  ),
  ChangeNotifierProvider<RulesController>(
    create: (c) => RulesController(c.read<CommonApi>()),
  ),
];

/// One controller per parent feature. The order matters where one
/// controller is handed to another: it must be created first.
final List<SingleChildWidget> parentControllers = [
  ChangeNotifierProvider<ParentNavController>(
    create: (_) => ParentNavController(),
  ),
  ChangeNotifierProvider<ChildrenController>(
    create: (c) =>
        ChildrenController(c.read<StudentsApi>(), c.read<CommonApi>()),
  ),
  ChangeNotifierProvider<DriverSearchController>(
    create: (c) => DriverSearchController(c.read<DriversApi>()),
  ),
  ChangeNotifierProvider<RequestsController>(
    create: (c) => RequestsController(c.read<RequestsApi>()),
  ),
  ChangeNotifierProvider<TrackingController>(
    create: (c) => TrackingController(
      api: c.read<TrackingApi>(),
      realtime: c.read<RealtimeService>(),
      rules: c.read<RulesController>(),
    ),
  ),
  ChangeNotifierProvider<AbsencesController>(
    create: (c) => AbsencesController(
      api: c.read<AbsencesApi>(),
      rules: c.read<RulesController>(),
    ),
  ),
  ChangeNotifierProvider<PaymentsController>(
    create: (c) => PaymentsController(c.read<PaymentsApi>()),
  ),
  // The checkout form; it pays through the payments controller above.
  ChangeNotifierProvider<CheckoutController>(
    create: (c) => CheckoutController(
      api: c.read<PaymentsApi>(),
      payments: c.read<PaymentsController>(),
    ),
  ),
  ChangeNotifierProvider<AttendanceController>(
    create: (c) => AttendanceController(
      api: c.read<TrackingApi>(),
      driversApi: c.read<DriversApi>(),
    ),
  ),
];

/// One controller per driver feature. The order matters where one
/// controller is handed to another: it must be created first.
final List<SingleChildWidget> driverControllers = [
  ChangeNotifierProvider<DriverNavController>(
    create: (_) => DriverNavController(),
  ),
  ChangeNotifierProvider<DriverProfileController>(
    create: (c) => DriverProfileController(
      api: c.read<DriverProfileApi>(),
      common: c.read<CommonApi>(),
    ),
  ),
  ChangeNotifierProvider<DriverDocumentsController>(
    create: (c) => DriverDocumentsController(
      api: c.read<DriverProfileApi>(),
      picker: c.read<FilePickerService>(),
      profile: c.read<DriverProfileController>(),
    ),
  ),
  ChangeNotifierProvider<DriverTodayController>(
    create: (c) => DriverTodayController(api: c.read<DriverTripsApi>()),
  ),
  ChangeNotifierProvider<DriverRequestsController>(
    create: (c) => DriverRequestsController(c.read<DriverRequestsApi>()),
  ),
  ChangeNotifierProvider<DriverStudentsController>(
    create: (c) => DriverStudentsController(c.read<DriverRequestsApi>()),
  ),
  // Shares the vehicle's position while a trip is in progress.
  ChangeNotifierProvider<TripLocationController>(
    create: (c) => TripLocationController(
      api: c.read<DriverTripsApi>(),
      location: c.read<LocationService>(),
    ),
  ),
  ChangeNotifierProvider<ActiveTripController>(
    create: (c) => ActiveTripController(
      api: c.read<DriverTripsApi>(),
      realtime: c.read<RealtimeService>(),
      sharing: c.read<TripLocationController>(),
      today: c.read<DriverTodayController>(),
    ),
  ),
  // Turn-by-turn directions to the next stop of that trip.
  ChangeNotifierProvider<TripDirectionsController>(
    create: (c) => TripDirectionsController(
      api: c.read<DriverTripsApi>(),
      trip: c.read<ActiveTripController>(),
      sharing: c.read<TripLocationController>(),
    ),
  ),
  ChangeNotifierProvider<SosController>(
    create: (c) => SosController(
      api: c.read<DriverSosApi>(),
      realtime: c.read<RealtimeService>(),
    ),
  ),
  ChangeNotifierProvider<DriverEarningsController>(
    create: (c) => DriverEarningsController(api: c.read<DriverEarningsApi>()),
  ),
  ChangeNotifierProvider<DriverLeaveController>(
    create: (c) =>
        DriverLeaveController(support: c.read<SupportController>()),
  ),
  ChangeNotifierProvider<DriverRatingsController>(
    create: (c) => DriverRatingsController(c.read<DriverProfileApi>()),
  ),
];
