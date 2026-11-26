import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';

/// A parent's request for a seat with a driver (`TransportRequestDto`).
class TransportRequest {
  const TransportRequest({
    required this.id,
    this.status,
    this.plan,
    this.message,
    this.monthlyFee,
    this.distanceKm,
    this.decisionNote,
    this.createdAt,
    this.decidedAt,
    this.studentId,
    this.studentName,
    this.grade,
    this.schoolName,
    this.pickupAddress,
    this.pickupLatitude,
    this.pickupLongitude,
    this.parentName,
    this.parentPhone,
    this.driverId,
    this.driverName,
    this.vehicleRegistrationNo,
  });

  factory TransportRequest.fromJson(JsonMap json) => TransportRequest(
    id: asInt(json['id']) ?? 0,
    status: parseWire(RequestStatus.values, json['status']),
    plan: parseWire(TripPlan.values, json['plan']),
    message: asString(json['message']),
    monthlyFee: asDouble(json['monthlyFee']),
    distanceKm: asDouble(json['distanceKm']),
    decisionNote: asString(json['decisionNote']),
    createdAt: asInstant(json['createdAt']),
    decidedAt: asInstant(json['decidedAt']),
    studentId: asInt(json['studentId']),
    studentName: asString(json['studentName']),
    grade: asString(json['grade']),
    schoolName: asString(json['schoolName']),
    pickupAddress: asString(json['pickupAddress']),
    pickupLatitude: asDouble(json['pickupLatitude']),
    pickupLongitude: asDouble(json['pickupLongitude']),
    parentName: asString(json['parentName']),
    parentPhone: asString(json['parentPhone']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    vehicleRegistrationNo: asString(json['vehicleRegistrationNo']),
  );

  final int id;
  final RequestStatus? status;
  final TripPlan? plan;
  final String? message;
  final double? monthlyFee;
  final double? distanceKm;

  /// The driver's note when accepting or declining.
  final String? decisionNote;
  final DateTime? createdAt;
  final DateTime? decidedAt;
  final int? studentId;
  final String? studentName;
  final String? grade;
  final String? schoolName;
  final String? pickupAddress;

  /// Where the child is picked up, and who asked. The driver side shows
  /// these when deciding on a request; a parent already knows them.
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? parentName;
  final String? parentPhone;
  final int? driverId;
  final String? driverName;
  final String? vehicleRegistrationNo;

  bool get isPending => status == RequestStatus.pending;

  GeoPoint? get pickupPoint => GeoPoint.maybe(pickupLatitude, pickupLongitude);

  JsonMap toJson() => withoutNulls({
    'id': id,
    'status': status?.wire,
    'plan': plan?.wire,
    'message': message,
    'monthlyFee': monthlyFee,
    'distanceKm': distanceKm,
    'decisionNote': decisionNote,
    'createdAt': createdAt?.toIso8601String(),
    'decidedAt': decidedAt?.toIso8601String(),
    'studentId': studentId,
    'studentName': studentName,
    'grade': grade,
    'schoolName': schoolName,
    'pickupAddress': pickupAddress,
    'pickupLatitude': pickupLatitude,
    'pickupLongitude': pickupLongitude,
    'parentName': parentName,
    'parentPhone': parentPhone,
    'driverId': driverId,
    'driverName': driverName,
    'vehicleRegistrationNo': vehicleRegistrationNo,
  });
}

/// Body of `POST /api/parent/requests` (`CreateTransportRequest`).
class SeatRequestInput {
  const SeatRequestInput({
    required this.studentId,
    required this.driverId,
    required this.plan,
    this.message,
  });

  final int studentId;
  final int driverId;
  final TripPlan plan;
  final String? message;

  JsonMap toJson() => withoutNulls({
    'studentId': studentId,
    'driverId': driverId,
    'plan': plan.wire,
    'message': (message ?? '').trim().isEmpty ? null : message!.trim(),
  });
}
