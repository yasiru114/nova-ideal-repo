import 'driver.dart';
import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';
import 'school.dart';

/// The signed-in driver's own account (`DriverProfileDto`). It decides
/// which side of the driver app is shown: verification, the setup steps,
/// the suspended screen or the normal tabs.
class DriverProfile {
  const DriverProfile({
    required this.id,
    this.userId,
    this.fullName,
    this.phone,
    this.email,
    this.accountStatus,
    this.licenseNo,
    this.nicNo,
    this.verificationStatus,
    this.reviewNote,
    this.reviewedAt,
    this.suspended = false,
    this.suspensionReason,
    this.suspendedAt,
    this.pricePerKm,
    this.homeAddress,
    this.homeLatitude,
    this.homeLongitude,
    this.pickupAreas,
    this.bankName,
    this.bankAccountNo,
    this.ratingAverage,
    this.ratingCount = 0,
    this.standby = false,
    this.schools = const [],
    this.vehicle,
    this.morningSeatsUsed = 0,
    this.afternoonSeatsUsed = 0,
    this.profileComplete = false,
    this.createdAt,
  });

  factory DriverProfile.fromJson(JsonMap json) => DriverProfile(
    id: asInt(json['id']) ?? 0,
    userId: asInt(json['userId']),
    fullName: asString(json['fullName']),
    phone: asString(json['phone']),
    email: asString(json['email']),
    accountStatus: parseWire(AccountStatus.values, json['accountStatus']),
    licenseNo: asString(json['licenseNo']),
    nicNo: asString(json['nicNo']),
    verificationStatus: parseWire(
      VerificationStatus.values,
      json['verificationStatus'],
    ),
    reviewNote: asString(json['reviewNote']),
    reviewedAt: asInstant(json['reviewedAt']),
    suspended: asBool(json['suspended']),
    suspensionReason: asString(json['suspensionReason']),
    suspendedAt: asInstant(json['suspendedAt']),
    pricePerKm: asDouble(json['pricePerKm']),
    homeAddress: asString(json['homeAddress']),
    homeLatitude: asDouble(json['homeLatitude']),
    homeLongitude: asDouble(json['homeLongitude']),
    pickupAreas: asString(json['pickupAreas']),
    bankName: asString(json['bankName']),
    bankAccountNo: asString(json['bankAccountNo']),
    ratingAverage: asDouble(json['ratingAverage']),
    ratingCount: asInt(json['ratingCount']) ?? 0,
    standby: asBool(json['standby']),
    schools: asList(json['schools'], School.fromJson),
    vehicle: asObject(json['vehicle'], Vehicle.fromJson),
    morningSeatsUsed: asInt(json['morningSeatsUsed']) ?? 0,
    afternoonSeatsUsed: asInt(json['afternoonSeatsUsed']) ?? 0,
    profileComplete: asBool(json['profileComplete']),
    createdAt: asInstant(json['createdAt']),
  );

  final int id;
  final int? userId;
  final String? fullName;
  final String? phone;
  final String? email;
  final AccountStatus? accountStatus;
  final String? licenseNo;
  final String? nicNo;
  final VerificationStatus? verificationStatus;

  /// The administrator's reason when the documents were rejected.
  final String? reviewNote;
  final DateTime? reviewedAt;
  final bool suspended;
  final String? suspensionReason;
  final DateTime? suspendedAt;

  /// The monthly price for one kilometre between home and school.
  final double? pricePerKm;
  final String? homeAddress;
  final double? homeLatitude;
  final double? homeLongitude;

  /// Free text such as "Rajagiriya, Nawala, Kotte".
  final String? pickupAreas;
  final String? bankName;
  final String? bankAccountNo;
  final double? ratingAverage;
  final int ratingCount;

  /// True for a driver who only covers for others.
  final bool standby;
  final List<School> schools;
  final Vehicle? vehicle;
  final int morningSeatsUsed;
  final int afternoonSeatsUsed;

  /// True once the vehicle, price, schools and home point are all saved.
  /// Only then can parents find the driver.
  final bool profileComplete;
  final DateTime? createdAt;

  bool get isApproved => verificationStatus == VerificationStatus.approved;

  GeoPoint? get homePoint => GeoPoint.maybe(homeLatitude, homeLongitude);

  /// The pickup areas as separate words, for the chips on screen.
  List<String> get pickupAreaList => [
    for (final area in (pickupAreas ?? '').split(','))
      if (area.trim().isNotEmpty) area.trim(),
  ];

  JsonMap toJson() => withoutNulls({
    'id': id,
    'userId': userId,
    'fullName': fullName,
    'phone': phone,
    'email': email,
    'accountStatus': accountStatus?.wire,
    'licenseNo': licenseNo,
    'nicNo': nicNo,
    'verificationStatus': verificationStatus?.wire,
    'reviewNote': reviewNote,
    'reviewedAt': reviewedAt?.toIso8601String(),
    'suspended': suspended,
    'suspensionReason': suspensionReason,
    'suspendedAt': suspendedAt?.toIso8601String(),
    'pricePerKm': pricePerKm,
    'homeAddress': homeAddress,
    'homeLatitude': homeLatitude,
    'homeLongitude': homeLongitude,
    'pickupAreas': pickupAreas,
    'bankName': bankName,
    'bankAccountNo': bankAccountNo,
    'ratingAverage': ratingAverage,
    'ratingCount': ratingCount,
    'standby': standby,
    'schools': [for (final school in schools) school.toJson()],
    'vehicle': vehicle?.toJson(),
    'morningSeatsUsed': morningSeatsUsed,
    'afternoonSeatsUsed': afternoonSeatsUsed,
    'profileComplete': profileComplete,
    'createdAt': createdAt?.toIso8601String(),
  });
}

/// Body of `PUT /api/driver/profile` (`DriverProfileRequest`). Only the
/// fields that are set are sent, so one screen can save the price and
/// another the bank account without touching each other's values.
class DriverProfileInput {
  const DriverProfileInput({
    this.pricePerKm,
    this.homeAddress,
    this.homePoint,
    this.pickupAreas,
    this.bankName,
    this.bankAccountNo,
    this.schoolIds,
  });

  final double? pricePerKm;
  final String? homeAddress;
  final GeoPoint? homePoint;
  final String? pickupAreas;
  final String? bankName;
  final String? bankAccountNo;
  final List<int>? schoolIds;

  JsonMap toJson() => withoutNulls({
    'pricePerKm': pricePerKm,
    'homeAddress': homeAddress?.trim(),
    'homeLatitude': homePoint?.latitude,
    'homeLongitude': homePoint?.longitude,
    'pickupAreas': pickupAreas?.trim(),
    'bankName': bankName?.trim(),
    'bankAccountNo': bankAccountNo?.trim(),
    'schoolIds': schoolIds,
  });
}

/// Body of `PUT /api/driver/vehicle` (`VehicleRequest`).
class VehicleInput {
  const VehicleInput({
    required this.registrationNo,
    required this.capacity,
    this.model,
    this.modelYear,
    this.airConditioned = false,
    this.femaleAttendant = false,
  });

  final String registrationNo;

  /// Student seats, not counting the driver's. Null when the field was
  /// left empty; the server then answers with its own message.
  final int? capacity;
  final String? model;
  final int? modelYear;
  final bool airConditioned;
  final bool femaleAttendant;

  JsonMap toJson() => withoutNulls({
    'registrationNo': registrationNo.trim(),
    'model': (model ?? '').trim().isEmpty ? null : model!.trim(),
    'modelYear': modelYear,
    'capacity': capacity,
    'airConditioned': airConditioned,
    'femaleAttendant': femaleAttendant,
  });
}
