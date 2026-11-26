import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'json.dart';

/// One trip of one day in the attendance history (`AttendanceEntry`).
class AttendanceEntry {
  const AttendanceEntry({
    this.date,
    this.tripType,
    this.status,
    this.boardedAt,
    this.droppedAt,
    this.absenceReason,
    this.tripStatus,
    this.receivedBy,
  });

  factory AttendanceEntry.fromJson(JsonMap json) => AttendanceEntry(
    date: asDay(json['date']),
    tripType: parseWire(TripType.values, json['tripType']),
    status: parseWire(AttendanceStatus.values, json['status']),
    boardedAt: asInstant(json['boardedAt']),
    droppedAt: asInstant(json['droppedAt']),
    absenceReason: asString(json['absenceReason']),
    tripStatus: parseWire(TripStatus.values, json['tripStatus']),
    receivedBy: asString(json['receivedBy']),
  );

  final Day? date;
  final TripType? tripType;
  final AttendanceStatus? status;
  final DateTime? boardedAt;
  final DateTime? droppedAt;
  final String? absenceReason;
  final TripStatus? tripStatus;

  /// Who received the child at the afternoon drop-off.
  final String? receivedBy;

  bool get travelled =>
      status == AttendanceStatus.boarded ||
      status == AttendanceStatus.droppedOff;

  JsonMap toJson() => withoutNulls({
    'date': date?.toIso(),
    'tripType': tripType?.wire,
    'status': status?.wire,
    'boardedAt': boardedAt?.toIso8601String(),
    'droppedAt': droppedAt?.toIso8601String(),
    'absenceReason': absenceReason,
    'tripStatus': tripStatus?.wire,
    'receivedBy': receivedBy,
  });
}

/// One child's attendance for a calendar month (`AttendanceMonthDto`).
class AttendanceMonth {
  const AttendanceMonth({
    this.month,
    this.daysTravelled = 0,
    this.daysAbsent = 0,
    this.entries = const [],
  });

  factory AttendanceMonth.fromJson(JsonMap json) => AttendanceMonth(
    month: asString(json['month']),
    daysTravelled: asInt(json['daysTravelled']) ?? 0,
    daysAbsent: asInt(json['daysAbsent']) ?? 0,
    entries: asList(json['entries'], AttendanceEntry.fromJson),
  );

  /// `YYYY-MM`.
  final String? month;
  final int daysTravelled;
  final int daysAbsent;
  final List<AttendanceEntry> entries;

  JsonMap toJson() => withoutNulls({
    'month': month,
    'daysTravelled': daysTravelled,
    'daysAbsent': daysAbsent,
    'entries': [for (final entry in entries) entry.toJson()],
  });
}
