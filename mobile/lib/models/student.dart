import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';
import 'school.dart';

/// Someone allowed to receive the child at drop-off (`PickupPersonDto`).
class PickupPerson {
  const PickupPerson({
    required this.id,
    required this.name,
    this.relation,
    this.phone,
  });

  factory PickupPerson.fromJson(JsonMap json) => PickupPerson(
    id: asInt(json['id']) ?? 0,
    name: asString(json['name']) ?? '',
    relation: asString(json['relation']),
    phone: asString(json['phone']),
  );

  final int id;
  final String name;
  final String? relation;
  final String? phone;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'name': name,
    'relation': relation,
    'phone': phone,
  });
}

/// Body of `POST /api/parent/students/{id}/pickup-people`.
class PickupPersonInput {
  const PickupPersonInput({required this.name, this.relation, this.phone});

  final String name;
  final String? relation;
  final String? phone;

  JsonMap toJson() => withoutNulls({
    'name': name.trim(),
    'relation': _blankToNull(relation),
    'phone': _blankToNull(phone),
  });
}

/// The permanent seat a child holds with a driver (`AssignmentSummary`).
class AssignmentSummary {
  const AssignmentSummary({
    this.assignmentId,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicleRegistrationNo,
    this.vehicleModel,
    this.plan,
    this.monthlyFee,
    this.startDate,
    this.driverRating,
  });

  factory AssignmentSummary.fromJson(JsonMap json) => AssignmentSummary(
    assignmentId: asInt(json['assignmentId']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    driverPhone: asString(json['driverPhone']),
    vehicleRegistrationNo: asString(json['vehicleRegistrationNo']),
    vehicleModel: asString(json['vehicleModel']),
    plan: parseWire(TripPlan.values, json['plan']),
    monthlyFee: asDouble(json['monthlyFee']),
    startDate: asDay(json['startDate']),
    driverRating: asDouble(json['driverRating']),
  );

  final int? assignmentId;
  final int? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? vehicleRegistrationNo;
  final String? vehicleModel;
  final TripPlan? plan;
  final double? monthlyFee;
  final Day? startDate;
  final double? driverRating;

  JsonMap toJson() => withoutNulls({
    'assignmentId': assignmentId,
    'driverId': driverId,
    'driverName': driverName,
    'driverPhone': driverPhone,
    'vehicleRegistrationNo': vehicleRegistrationNo,
    'vehicleModel': vehicleModel,
    'plan': plan?.wire,
    'monthlyFee': monthlyFee,
    'startDate': startDate?.toIso(),
    'driverRating': driverRating,
  });
}

/// A child (`StudentDto`).
class Student {
  const Student({
    required this.id,
    required this.fullName,
    this.dateOfBirth,
    this.grade,
    this.school,
    this.pickupAddress,
    this.pickupLatitude,
    this.pickupLongitude,
    this.allergies,
    this.medicalNotes,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.pickupPeople = const [],
    this.assignment,
    this.parentId,
    this.parentName,
    this.parentPhone,
  });

  factory Student.fromJson(JsonMap json) => Student(
    id: asInt(json['id']) ?? 0,
    fullName: asString(json['fullName']) ?? '',
    dateOfBirth: asDay(json['dateOfBirth']),
    grade: asString(json['grade']),
    school: asObject(json['school'], School.fromJson),
    pickupAddress: asString(json['pickupAddress']),
    pickupLatitude: asDouble(json['pickupLatitude']),
    pickupLongitude: asDouble(json['pickupLongitude']),
    allergies: asString(json['allergies']),
    medicalNotes: asString(json['medicalNotes']),
    emergencyContactName: asString(json['emergencyContactName']),
    emergencyContactPhone: asString(json['emergencyContactPhone']),
    pickupPeople: asList(json['pickupPeople'], PickupPerson.fromJson),
    assignment: asObject(json['assignment'], AssignmentSummary.fromJson),
    parentId: asInt(json['parentId']),
    parentName: asString(json['parentName']),
    parentPhone: asString(json['parentPhone']),
  );

  final int id;
  final String fullName;
  final Day? dateOfBirth;
  final String? grade;
  final School? school;
  final String? pickupAddress;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? allergies;
  final String? medicalNotes;
  final String? emergencyContactName;
  final String? emergencyContactPhone;

  /// The adults the driver may hand the child to in the afternoon.
  final List<PickupPerson> pickupPeople;

  /// Null until a driver has accepted the child.
  final AssignmentSummary? assignment;

  /// The child's parent. For a parent this is simply their own account;
  /// the driver side uses the name and number to contact the family.
  final int? parentId;
  final String? parentName;
  final String? parentPhone;

  bool get hasDriver => assignment != null;

  GeoPoint? get pickupPoint => GeoPoint.maybe(pickupLatitude, pickupLongitude);

  /// The first word of the name, used in short labels.
  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'fullName': fullName,
    'dateOfBirth': dateOfBirth?.toIso(),
    'grade': grade,
    'school': school?.toJson(),
    'pickupAddress': pickupAddress,
    'pickupLatitude': pickupLatitude,
    'pickupLongitude': pickupLongitude,
    'allergies': allergies,
    'medicalNotes': medicalNotes,
    'emergencyContactName': emergencyContactName,
    'emergencyContactPhone': emergencyContactPhone,
    'pickupPeople': [for (final person in pickupPeople) person.toJson()],
    'assignment': assignment?.toJson(),
    'parentId': parentId,
    'parentName': parentName,
    'parentPhone': parentPhone,
  });
}

/// Body of `POST` and `PUT /api/parent/students` (`StudentRequest`).
class StudentInput {
  const StudentInput({
    required this.fullName,
    required this.schoolId,
    required this.pickupAddress,
    required this.pickupLatitude,
    required this.pickupLongitude,
    this.dateOfBirth,
    this.grade,
    this.allergies,
    this.medicalNotes,
    this.emergencyContactName,
    this.emergencyContactPhone,
  });

  /// Starts an edit form from the child's current values.
  factory StudentInput.fromStudent(Student student) => StudentInput(
    fullName: student.fullName,
    schoolId: student.school?.id,
    pickupAddress: student.pickupAddress ?? '',
    pickupLatitude: student.pickupLatitude,
    pickupLongitude: student.pickupLongitude,
    dateOfBirth: student.dateOfBirth,
    grade: student.grade,
    allergies: student.allergies,
    medicalNotes: student.medicalNotes,
    emergencyContactName: student.emergencyContactName,
    emergencyContactPhone: student.emergencyContactPhone,
  );

  final String fullName;
  final int? schoolId;
  final String pickupAddress;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final Day? dateOfBirth;
  final String? grade;
  final String? allergies;
  final String? medicalNotes;
  final String? emergencyContactName;
  final String? emergencyContactPhone;

  StudentInput copyWith({
    String? fullName,
    int? schoolId,
    String? pickupAddress,
    double? pickupLatitude,
    double? pickupLongitude,
    Day? dateOfBirth,
    String? grade,
    String? allergies,
    String? medicalNotes,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) => StudentInput(
    fullName: fullName ?? this.fullName,
    schoolId: schoolId ?? this.schoolId,
    pickupAddress: pickupAddress ?? this.pickupAddress,
    pickupLatitude: pickupLatitude ?? this.pickupLatitude,
    pickupLongitude: pickupLongitude ?? this.pickupLongitude,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
    grade: grade ?? this.grade,
    allergies: allergies ?? this.allergies,
    medicalNotes: medicalNotes ?? this.medicalNotes,
    emergencyContactName: emergencyContactName ?? this.emergencyContactName,
    emergencyContactPhone: emergencyContactPhone ?? this.emergencyContactPhone,
  );

  // Optional text is sent as "" rather than left out, so clearing a field
  // on the edit form really clears it on the server.
  JsonMap toJson() => withoutNulls({
    'fullName': fullName.trim(),
    'dateOfBirth': dateOfBirth?.toIso(),
    'schoolId': schoolId,
    'grade': (grade ?? '').trim(),
    'pickupAddress': pickupAddress.trim(),
    'pickupLatitude': pickupLatitude,
    'pickupLongitude': pickupLongitude,
    'allergies': (allergies ?? '').trim(),
    'medicalNotes': (medicalNotes ?? '').trim(),
    'emergencyContactName': (emergencyContactName ?? '').trim(),
    'emergencyContactPhone': (emergencyContactPhone ?? '').trim(),
  });
}

String? _blankToNull(String? value) {
  final text = value?.trim() ?? '';
  return text.isEmpty ? null : text;
}
