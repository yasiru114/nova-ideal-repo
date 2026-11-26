import 'enums.dart';
import 'json.dart';

/// A message in the Alerts tab (`NotificationDto`). Named AppNotification
/// because Flutter already has a class called Notification.
class AppNotification {
  const AppNotification({
    required this.id,
    this.type,
    this.title,
    this.message,
    this.read = false,
    this.refType,
    this.refId,
    this.createdAt,
  });

  factory AppNotification.fromJson(JsonMap json) => AppNotification(
    id: asInt(json['id']) ?? 0,
    type: parseWire(NotificationType.values, json['type']),
    title: asString(json['title']),
    message: asString(json['message']),
    read: asBool(json['read']),
    refType: asString(json['refType']),
    refId: asInt(json['refId']),
    createdAt: asInstant(json['createdAt']),
  );

  final int id;
  final NotificationType? type;
  final String? title;
  final String? message;
  final bool read;

  /// What the notification is about, for example `Invoice` with its id.
  final String? refType;
  final int? refId;
  final DateTime? createdAt;

  AppNotification markedRead() => AppNotification(
    id: id,
    type: type,
    title: title,
    message: message,
    read: true,
    refType: refType,
    refId: refId,
    createdAt: createdAt,
  );

  JsonMap toJson() => withoutNulls({
    'id': id,
    'type': type?.wire,
    'title': title,
    'message': message,
    'read': read,
    'refType': refType,
    'refId': refId,
    'createdAt': createdAt?.toIso8601String(),
  });
}
