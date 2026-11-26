import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'json.dart';

/// A student's seat with a driver, as the driver sees it
/// (`AssignmentDto`): the child, the parent to call and the monthly fee.
class Assignment {
  const Assignment({
    required this.id,
    this.status,
    this.plan,
    this.monthlyFee,
    this.distanceKm,
    this.startDate,
    this.endDate,
    this.studentId,
    this.studentName,
    this.grade,
    this.schoolName,
    this.pickupAddress,
    this.parentId,
    this.parentName,
    this.parentPhone,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicleRegistrationNo,
    this.vehicleModel,
  });

  factory Assignment.fromJson(JsonMap json) => Assignment(
    id: asInt(json['id']) ?? 0,
    status: parseWire(AssignmentStatus.values, json['status']),
    plan: parseWire(TripPlan.values, json['plan']),
    monthlyFee: asDouble(json['monthlyFee']),
    distanceKm: asDouble(json['distanceKm']),
    startDate: asDay(json['startDate']),
    endDate: asDay(json['endDate']),
    studentId: asInt(json['studentId']),
    studentName: asString(json['studentName']),
    grade: asString(json['grade']),
    schoolName: asString(json['schoolName']),
    pickupAddress: asString(json['pickupAddress']),
    parentId: asInt(json['parentId']),
    parentName: asString(json['parentName']),
    parentPhone: asString(json['parentPhone']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    driverPhone: asString(json['driverPhone']),
    vehicleRegistrationNo: asString(json['vehicleRegistrationNo']),
    vehicleModel: asString(json['vehicleModel']),
  );

  final int id;
  final AssignmentStatus? status;
  final TripPlan? plan;
  final double? monthlyFee;

  /// From the child's pickup point to the school.
  final double? distanceKm;
  final Day? startDate;
  final Day? endDate;
  final int? studentId;
  final String? studentName;
  final String? grade;
  final String? schoolName;
  final String? pickupAddress;
  final int? parentId;
  final String? parentName;
  final String? parentPhone;
  final int? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? vehicleRegistrationNo;
  final String? vehicleModel;

  bool get isActive => status == AssignmentStatus.active;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'status': status?.wire,
    'plan': plan?.wire,
    'monthlyFee': monthlyFee,
    'distanceKm': distanceKm,
    'startDate': startDate?.toIso(),
    'endDate': endDate?.toIso(),
    'studentId': studentId,
    'studentName': studentName,
    'grade': grade,
    'schoolName': schoolName,
    'pickupAddress': pickupAddress,
    'parentId': parentId,
    'parentName': parentName,
    'parentPhone': parentPhone,
    'driverId': driverId,
    'driverName': driverName,
    'driverPhone': driverPhone,
    'vehicleRegistrationNo': vehicleRegistrationNo,
    'vehicleModel': vehicleModel,
  });
}
