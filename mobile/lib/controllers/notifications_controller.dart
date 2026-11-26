import 'dart:async';

import '../core/errors/api_exception.dart';
import '../models/app_notification.dart';
import '../models/enums.dart';
import '../services/notifications_api.dart';
import '../services/realtime_service.dart';
import 'base_controller.dart';

/// The filter chips of the Alerts tab.
enum AlertFilter { all, trips, payments, support }

/// The Alerts tab and the unread badge on its icon.
class NotificationsController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  NotificationsController({required this._api, required this._realtime});

  final NotificationsApi _api;
  final RealtimeService _realtime;

  /// Newest first.
  List<AppNotification> items = [];
  int unreadCount = 0;
  AlertFilter filter = AlertFilter.all;

  /// Called for each notification that arrives live. The parent shell uses
  /// it to reload what the notification is about (a decided seat request,
  /// a new invoice).
  void Function(AppNotification notification)? onLive;

  RealtimeSubscription? _subscription;
  StreamSubscription<void>? _reconnects;

  static const Map<AlertFilter, Set<NotificationType>> _groups = {
    AlertFilter.trips: {
      NotificationType.trip,
      NotificationType.attendance,
      NotificationType.absence,
      NotificationType.request,
      NotificationType.emergency,
    },
    AlertFilter.payments: {NotificationType.payment},
    AlertFilter.support: {
      NotificationType.support,
      NotificationType.system,
      NotificationType.verification,
    },
  };

  List<AppNotification> get visible {
    final types = _groups[filter];
    if (types == null) return items;
    return [
      for (final item in items)
        if (types.contains(item.type)) item,
    ];
  }

  /// Loads the list and starts listening for new notifications. Called
  /// once by the shell after sign-in.
  Future<void> start() async {
    _subscription ??= _realtime.subscribeNotifications(_onLive);
    // Notifications sent while the socket was down were missed.
    _reconnects ??= _realtime.reconnected.listen((_) => load());
    await load();
  }

  Future<void> load() => runLoad(() async {
    items = await _api.list();
    unreadCount = items.where((item) => !item.read).length;
  });

  void setFilter(AlertFilter value) {
    if (filter == value) return;
    filter = value;
    notify();
  }

  /// Marks one notification as read. The row changes at once; if the
  /// request fails it is put back and the error is returned.
  Future<ApiException?> markRead(int id) async {
    final before = items;
    final beforeCount = unreadCount;
    final isUnread = items.any((item) => item.id == id && !item.read);
    if (!isUnread) return null;
    items = [
      for (final item in items)
        if (item.id == id) item.markedRead() else item,
    ];
    unreadCount = beforeCount > 0 ? beforeCount - 1 : 0;
    notify();
    try {
      await _api.markRead(id);
      return null;
    } on ApiException catch (e) {
      items = before;
      unreadCount = beforeCount;
      notify();
      return e;
    }
  }

  Future<ActionResult<int>> markAllRead() => runAction(() async {
    final count = await _api.markAllRead();
    items = [for (final item in items) item.markedRead()];
    unreadCount = 0;
    return count;
  });

  void _onLive(AppNotification notification) {
    if (items.any((item) => item.id == notification.id)) return;
    items = [notification, ...items];
    if (!notification.read) unreadCount++;
    notify();
    onLive?.call(notification);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _reconnects?.cancel();
    super.dispose();
  }
}
