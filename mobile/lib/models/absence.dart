import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'json.dart';

/// An absence reported by the parent (`AbsenceDto`).
class Absence {
  const Absence({
    required this.id,
    this.studentId,
    this.studentName,
    this.date,
    this.scope,
    this.reason,
    this.status,
    this.canCancel = false,
    this.createdAt,
  });

  factory Absence.fromJson(JsonMap json) => Absence(
    id: asInt(json['id']) ?? 0,
    studentId: asInt(json['studentId']),
    studentName: asString(json['studentName']),
    date: asDay(json['date']),
    scope: parseWire(TripPlan.values, json['scope']),
    reason: asString(json['reason']),
    status: parseWire(AbsenceStatus.values, json['status']),
    canCancel: asBool(json['canCancel']),
    createdAt: asInstant(json['createdAt']),
  );

  final int id;
  final int? studentId;
  final String? studentName;
  final Day? date;

  /// Morning, afternoon, or both trips of [date].
  final TripPlan? scope;
  final String? reason;
  final AbsenceStatus? status;

  /// Whether the absence can still be withdrawn (the cutoff has not passed
  /// and the trip has not started). Decided by the server.
  final bool canCancel;
  final DateTime? createdAt;

  bool get isActive => status == AbsenceStatus.active;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'studentId': studentId,
    'studentName': studentName,
    'date': date?.toIso(),
    'scope': scope?.wire,
    'reason': reason,
    'status': status?.wire,
    'canCancel': canCancel,
    'createdAt': createdAt?.toIso8601String(),
  });
}

/// Body of `POST /api/parent/absences` (`AbsenceRequest`).
class AbsenceInput {
  const AbsenceInput({
    required this.studentId,
    required this.date,
    required this.scope,
    this.reason,
  });

  final int studentId;
  final Day date;
  final TripPlan scope;
  final String? reason;

  JsonMap toJson() => withoutNulls({
    'studentId': studentId,
    'date': date.toIso(),
    'scope': scope.wire,
    'reason': (reason ?? '').trim().isEmpty ? null : reason!.trim(),
  });
}
