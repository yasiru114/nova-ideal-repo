import '../models/app_notification.dart';
import '../models/json.dart';
import 'api_client.dart';

/// `/api/notifications/**`
class NotificationsApi {
  NotificationsApi(this._client);

  static const String _base = '/api/notifications';

  final ApiClient _client;

  Future<List<AppNotification>> list() async =>
      asList(await _client.get(_base), AppNotification.fromJson);

  Future<int> unreadCount() async =>
      asInt(asMap(await _client.get('$_base/unread-count'))['count']) ?? 0;

  Future<void> markRead(int id) async {
    await _client.put('$_base/$id/read');
  }

  /// Returns how many were marked.
  Future<int> markAllRead() async =>
      asInt(asMap(await _client.put('$_base/read-all'))['count']) ?? 0;
}
