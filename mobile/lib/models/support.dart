import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'json.dart';

/// A complaint or a service request (`TicketDto`). The two are stored
/// separately on the server but share this shape; `ref` (C-12, S-5) is
/// unique across both.
class Ticket {
  const Ticket({
    required this.ref,
    required this.id,
    this.kind,
    this.category,
    this.requestType,
    this.subject,
    this.message,
    this.status,
    this.response,
    this.createdAt,
    this.respondedAt,
    this.respondedByName,
    this.studentName,
    this.againstDriverName,
    this.dateFrom,
    this.dateTo,
  });

  factory Ticket.fromJson(JsonMap json) => Ticket(
    ref: asString(json['ref']) ?? '',
    id: asInt(json['id']) ?? 0,
    kind: parseWire(TicketKind.values, json['kind']),
    category: asString(json['category']),
    requestType: parseWire(ServiceRequestType.values, json['requestType']),
    subject: asString(json['subject']),
    message: asString(json['message']),
    status: parseWire(TicketStatus.values, json['status']),
    response: asString(json['response']),
    createdAt: asInstant(json['createdAt']),
    respondedAt: asInstant(json['respondedAt']),
    respondedByName: asString(json['respondedByName']),
    studentName: asString(json['studentName']),
    againstDriverName: asString(json['againstDriverName']),
    dateFrom: asDay(json['dateFrom']),
    dateTo: asDay(json['dateTo']),
  );

  final String ref;
  final int id;
  final TicketKind? kind;
  final String? category;
  final ServiceRequestType? requestType;
  final String? subject;
  final String? message;
  final TicketStatus? status;

  /// The administrator's reply.
  final String? response;
  final DateTime? createdAt;
  final DateTime? respondedAt;
  final String? respondedByName;
  final String? studentName;
  final String? againstDriverName;
  final Day? dateFrom;
  final Day? dateTo;

  bool get isComplaint => kind == TicketKind.complaint;

  JsonMap toJson() => withoutNulls({
    'ref': ref,
    'id': id,
    'kind': kind?.wire,
    'category': category,
    'requestType': requestType?.wire,
    'subject': subject,
    'message': message,
    'status': status?.wire,
    'response': response,
    'createdAt': createdAt?.toIso8601String(),
    'respondedAt': respondedAt?.toIso8601String(),
    'respondedByName': respondedByName,
    'studentName': studentName,
    'againstDriverName': againstDriverName,
    'dateFrom': dateFrom?.toIso(),
    'dateTo': dateTo?.toIso(),
  });
}

/// Body of `POST /api/support/tickets` (`TicketRequest`).
class TicketInput {
  const TicketInput({
    required this.kind,
    required this.message,
    this.category,
    this.subject,
    this.requestType,
    this.studentId,
    this.againstDriverId,
    this.dateFrom,
    this.dateTo,
  });

  final TicketKind kind;
  final String message;

  /// Complaints only.
  final String? category;
  final String? subject;

  /// Service requests only.
  final ServiceRequestType? requestType;
  final int? studentId;
  final int? againstDriverId;
  final Day? dateFrom;
  final Day? dateTo;

  JsonMap toJson() => withoutNulls({
    'kind': kind.wire,
    'category': _blankToNull(category),
    'subject': _blankToNull(subject),
    'message': message.trim(),
    'requestType': requestType?.wire,
    'studentId': studentId,
    'againstDriverId': againstDriverId,
    'dateFrom': dateFrom?.toIso(),
    'dateTo': dateTo?.toIso(),
  });
}

/// The help assistant's answer (`ChatReply`).
class ChatReply {
  const ChatReply({
    this.reply,
    this.suggestions = const [],
    this.escalate = false,
  });

  factory ChatReply.fromJson(JsonMap json) => ChatReply(
    reply: asString(json['reply']),
    suggestions: asStringList(json['suggestions']),
    escalate: asBool(json['escalate']),
  );

  final String? reply;

  /// Follow-up questions offered as chips.
  final List<String> suggestions;

  /// True when the assistant suggests handing over to an administrator.
  final bool escalate;

  JsonMap toJson() => withoutNulls({
    'reply': reply,
    'suggestions': suggestions,
    'escalate': escalate,
  });
}

/// One bubble in the assistant chat. Kept on the device only.
class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.fromUser,
    this.suggestions = const [],
    this.escalate = false,
    this.failed = false,
  });

  final String text;
  final bool fromUser;
  final List<String> suggestions;
  final bool escalate;

  /// True when the message could not be sent.
  final bool failed;
}

String? _blankToNull(String? value) {
  final text = value?.trim() ?? '';
  return text.isEmpty ? null : text;
}
