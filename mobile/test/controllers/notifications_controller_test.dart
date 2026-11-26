import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/notifications_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/services/notifications_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';

Map<String, dynamic> alert(
  int id,
  String type, {
  bool read = false,
  String title = 'Title',
}) => {
  'id': id,
  'type': type,
  'title': title,
  'message': 'Message $id',
  'read': read,
  'createdAt': '2026-11-25T02:00:00Z',
};

void main() {
  late FakeApi api;
  late FakeRealtime realtime;
  late NotificationsController controller;

  setUp(() {
    api = FakeApi()
      ..reply('GET', '/api/notifications', [
        alert(5, 'TRIP'),
        alert(4, 'PAYMENT'),
        alert(3, 'SUPPORT', read: true),
        alert(2, 'ABSENCE', read: true),
        alert(1, 'EMERGENCY'),
      ]);
    realtime = FakeRealtime();
    controller = NotificationsController(
      api: NotificationsApi(api.client),
      realtime: realtime,
    );
  });

  tearDown(() => controller.dispose());

  test('start loads the list and counts the unread ones', () async {
    final gate = api.hold('GET', '/api/notifications');
    final starting = controller.start();
    expect(controller.loading, isTrue);
    gate.complete();
    await starting;

    expect(controller.loaded, isTrue);
    expect(controller.items, hasLength(5));
    expect(controller.unreadCount, 3);
    expect(realtime.hasNotificationListener, isTrue);
  });

  test('no notifications', () async {
    api.reply('GET', '/api/notifications', []);
    await controller.load();
    expect(controller.loaded, isTrue);
    expect(controller.items, isEmpty);
    expect(controller.unreadCount, 0);
    expect(controller.visible, isEmpty);
  });

  test('a failed load is the error', () async {
    api.offline('GET', '/api/notifications');
    await controller.load();
    expect(controller.error?.kind, ApiErrorKind.noConnection);
    expect(controller.loaded, isFalse);
  });

  test('filters group the types', () async {
    await controller.load();
    expect(controller.visible, hasLength(5));

    controller.setFilter(AlertFilter.trips);
    expect(controller.visible.map((n) => n.id), [5, 2, 1]);

    controller.setFilter(AlertFilter.payments);
    expect(controller.visible.single.type, NotificationType.payment);

    controller.setFilter(AlertFilter.support);
    expect(controller.visible.single.id, 3);

    controller.setFilter(AlertFilter.all);
    expect(controller.visible, hasLength(5));
  });

  group('marking as read', () {
    setUp(() => controller.load());

    test('one: the dot goes at once and the server is told', () async {
      api.reply('PUT', '/api/notifications/5/read', null);
      final gate = api.hold('PUT', '/api/notifications/5/read');

      final marking = controller.markRead(5);
      // Before the server has answered.
      expect(controller.items.first.read, isTrue);
      expect(controller.unreadCount, 2);

      gate.complete();
      expect(await marking, isNull);
      expect(controller.unreadCount, 2);
    });

    test('one: put back when the request fails', () async {
      api.offline('PUT', '/api/notifications/5/read');
      final error = await controller.markRead(5);
      expect(error?.kind, ApiErrorKind.noConnection);
      expect(controller.items.first.read, isFalse);
      expect(controller.unreadCount, 3);
    });

    test('one that is already read sends nothing', () async {
      expect(await controller.markRead(3), isNull);
      expect(api.callsTo('PUT', '/api/notifications/*/read'), isEmpty);
      expect(controller.unreadCount, 3);
    });

    test('all', () async {
      api.reply('PUT', '/api/notifications/read-all', {'count': 3});
      final result = await controller.markAllRead();
      expect(result.value, 3);
      expect(controller.unreadCount, 0);
      expect(controller.items.every((n) => n.read), isTrue);
    });

    test('all: a failure leaves the list as it was', () async {
      api.fail('PUT', '/api/notifications/read-all', 500, 'Broken');
      final result = await controller.markAllRead();
      expect(result.ok, isFalse);
      expect(controller.unreadCount, 3);
    });
  });

  group('live', () {
    setUp(() => controller.start());

    test('a new notification goes on top and raises the badge', () async {
      final seen = <AppNotification>[];
      controller.onLive = seen.add;

      realtime.emitNotification(
        AppNotification.fromJson(alert(6, 'TRIP', title: 'Van is arriving')),
      );

      expect(controller.items.first.title, 'Van is arriving');
      expect(controller.items, hasLength(6));
      expect(controller.unreadCount, 4);
      expect(seen.single.id, 6);
    });

    test('the same notification twice is shown once', () async {
      final again = AppNotification.fromJson(alert(5, 'TRIP'));
      realtime.emitNotification(again);
      expect(controller.items, hasLength(5));
      expect(controller.unreadCount, 3);
    });

    test('after a reconnect the list is reloaded', () async {
      api.reply('GET', '/api/notifications', [alert(9, 'PAYMENT')]);
      realtime.emitReconnected();
      await pumpEventQueue();
      expect(controller.items.single.id, 9);
      expect(controller.unreadCount, 1);
    });

    test('dispose stops listening', () async {
      final other = NotificationsController(
        api: NotificationsApi(api.client),
        realtime: realtime,
      );
      await other.start();
      other.dispose();
      // Only the controller of this group is still subscribed.
      realtime.emitNotification(AppNotification.fromJson(alert(7, 'TRIP')));
      expect(other.items, hasLength(5));
      expect(controller.items, hasLength(6));
    });
  });
}
