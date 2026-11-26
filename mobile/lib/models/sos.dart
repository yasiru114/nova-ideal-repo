import 'enums.dart';
import 'geo_point.dart';
import 'json.dart';
import 'tracking.dart';

/// An emergency alert raised by a driver during a trip (`SosDto`).
class Sos {
  const Sos({
    required this.id,
    this.status,
    this.sosType,
    this.message,
    this.latitude,
    this.longitude,
    this.createdAt,
    this.tripId,
    this.tripType,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicleRegistrationNo,
    this.studentsOnBoard,
    this.parentsNotified = false,
    this.acknowledgedByName,
    this.acknowledgedAt,
    this.resolvedAt,
    this.resolution,
  });

  factory Sos.fromJson(JsonMap json) => Sos(
    id: asInt(json['id']) ?? 0,
    status: parseWire(SosStatus.values, json['status']),
    sosType: parseWire(SosType.values, json['sosType']),
    message: asString(json['message']),
    latitude: asDouble(json['latitude']),
    longitude: asDouble(json['longitude']),
    createdAt: asInstant(json['createdAt']),
    tripId: asInt(json['tripId']),
    tripType: parseWire(TripType.values, json['tripType']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    driverPhone: asString(json['driverPhone']),
    vehicleRegistrationNo: asString(json['vehicleRegistrationNo']),
    studentsOnBoard: asInt(json['studentsOnBoard']),
    parentsNotified: asBool(json['parentsNotified']),
    acknowledgedByName: asString(json['acknowledgedByName']),
    acknowledgedAt: asInstant(json['acknowledgedAt']),
    resolvedAt: asInstant(json['resolvedAt']),
    resolution: asString(json['resolution']),
  );

  /// The alert carried by an `SOS_RAISED` or `SOS_UPDATED` event on the
  /// driver's topic of a trip, or null for any other event.
  static Sos? fromEvent(TripEvent event) {
    final isSos =
        event.type == TripEventType.sosRaised ||
        event.type == TripEventType.sosUpdated;
    return isSos && event.payload is Map
        ? Sos.fromJson(asMap(event.payload))
        : null;
  }

  final int id;
  final SosStatus? status;
  final SosType? sosType;
  final String? message;
  final double? latitude;
  final double? longitude;
  final DateTime? createdAt;
  final int? tripId;
  final TripType? tripType;
  final int? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? vehicleRegistrationNo;
  final int? studentsOnBoard;

  /// True once an administrator has told the parents.
  final bool parentsNotified;
  final String? acknowledgedByName;
  final DateTime? acknowledgedAt;
  final DateTime? resolvedAt;

  /// How it ended, for example "Cancelled by the driver".
  final String? resolution;

  /// True while help is still needed: sent, or acknowledged and under way.
  bool get isOpen =>
      status == SosStatus.active || status == SosStatus.acknowledged;

  bool get isAcknowledged =>
      status == SosStatus.acknowledged ||
      (status == SosStatus.resolved && acknowledgedAt != null);

  /// Where the vehicle was when the alert was sent, when it was known.
  GeoPoint? get point => GeoPoint.maybe(latitude, longitude);

  JsonMap toJson() => withoutNulls({
    'id': id,
    'status': status?.wire,
    'sosType': sosType?.wire,
    'message': message,
    'latitude': latitude,
    'longitude': longitude,
    'createdAt': createdAt?.toIso8601String(),
    'tripId': tripId,
    'tripType': tripType?.wire,
    'driverId': driverId,
    'driverName': driverName,
    'driverPhone': driverPhone,
    'vehicleRegistrationNo': vehicleRegistrationNo,
    'studentsOnBoard': studentsOnBoard,
    'parentsNotified': parentsNotified,
    'acknowledgedByName': acknowledgedByName,
    'acknowledgedAt': acknowledgedAt?.toIso8601String(),
    'resolvedAt': resolvedAt?.toIso8601String(),
    'resolution': resolution,
  });
}

/// Body of `POST /api/driver/trips/{id}/sos` (`SosRequest`).
class SosInput {
  const SosInput({required this.sosType, this.message, this.point});

  final SosType sosType;
  final String? message;

  /// The vehicle's position, when the phone knows it.
  final GeoPoint? point;

  JsonMap toJson() => withoutNulls({
    'sosType': sosType.wire,
    'message': (message ?? '').trim().isEmpty ? null : message!.trim(),
    'latitude': point?.latitude,
    'longitude': point?.longitude,
  });
}
