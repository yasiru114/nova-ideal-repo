import 'enums.dart';
import 'json.dart';

/// A driver's van (`VehicleDto`).
class Vehicle {
  const Vehicle({
    this.id,
    this.registrationNo,
    this.model,
    this.modelYear,
    this.capacity,
    this.airConditioned = false,
    this.femaleAttendant = false,
    this.status,
  });

  factory Vehicle.fromJson(JsonMap json) => Vehicle(
    id: asInt(json['id']),
    registrationNo: asString(json['registrationNo']),
    model: asString(json['model']),
    modelYear: asInt(json['modelYear']),
    capacity: asInt(json['capacity']),
    airConditioned: asBool(json['airConditioned']),
    femaleAttendant: asBool(json['femaleAttendant']),
    status: parseWire(VehicleStatus.values, json['status']),
  );

  final int? id;
  final String? registrationNo;
  final String? model;
  final int? modelYear;
  final int? capacity;
  final bool airConditioned;
  final bool femaleAttendant;
  final VehicleStatus? status;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'registrationNo': registrationNo,
    'model': model,
    'modelYear': modelYear,
    'capacity': capacity,
    'airConditioned': airConditioned,
    'femaleAttendant': femaleAttendant,
    'status': status?.wire,
  });
}

/// An id with its display name (`IdName`), used for a driver's schools.
class IdName {
  const IdName({required this.id, required this.name});

  factory IdName.fromJson(JsonMap json) =>
      IdName(id: asInt(json['id']) ?? 0, name: asString(json['name']) ?? '');

  final int id;
  final String name;

  JsonMap toJson() => {'id': id, 'name': name};
}

/// One driver in the search results (`DriverCardDto`).
class DriverCard {
  const DriverCard({
    required this.id,
    required this.fullName,
    this.ratingAverage,
    this.ratingCount = 0,
    this.pricePerKm,
    this.pickupAreas,
    this.vehicle,
    this.seatsLeft,
    this.schools = const [],
    this.distanceKm,
    this.schoolDistanceKm,
    this.estimatedMonthlyFee,
  });

  factory DriverCard.fromJson(JsonMap json) => DriverCard(
    id: asInt(json['id']) ?? 0,
    fullName: asString(json['fullName']) ?? '',
    ratingAverage: asDouble(json['ratingAverage']),
    ratingCount: asInt(json['ratingCount']) ?? 0,
    pricePerKm: asDouble(json['pricePerKm']),
    pickupAreas: asString(json['pickupAreas']),
    vehicle: asObject(json['vehicle'], Vehicle.fromJson),
    seatsLeft: asInt(json['seatsLeft']),
    schools: asList(json['schools'], IdName.fromJson),
    distanceKm: asDouble(json['distanceKm']),
    schoolDistanceKm: asDouble(json['schoolDistanceKm']),
    estimatedMonthlyFee: asDouble(json['estimatedMonthlyFee']),
  );

  final int id;
  final String fullName;
  final double? ratingAverage;
  final int ratingCount;
  final double? pricePerKm;
  final String? pickupAreas;
  final Vehicle? vehicle;
  final int? seatsLeft;
  final List<IdName> schools;

  /// From the child's pickup point to the driver's home.
  final double? distanceKm;

  /// From the child's pickup point to the school; the fee is based on it.
  final double? schoolDistanceKm;

  /// For both trips. A one-way plan costs `oneWayFactor` of this.
  final double? estimatedMonthlyFee;

  bool get isFull => (seatsLeft ?? 0) <= 0;

  bool get hasReviews => ratingCount > 0;

  /// The estimated monthly fee for [plan]: the full fee for both trips,
  /// [oneWayFactor] of it for a morning-only or afternoon-only plan.
  double? feeFor(TripPlan plan, double oneWayFactor) {
    final full = estimatedMonthlyFee;
    if (full == null) return null;
    return plan == TripPlan.both ? full : full * oneWayFactor;
  }

  JsonMap toJson() => withoutNulls({
    'id': id,
    'fullName': fullName,
    'ratingAverage': ratingAverage,
    'ratingCount': ratingCount,
    'pricePerKm': pricePerKm,
    'pickupAreas': pickupAreas,
    'vehicle': vehicle?.toJson(),
    'seatsLeft': seatsLeft,
    'schools': [for (final school in schools) school.toJson()],
    'distanceKm': distanceKm,
    'schoolDistanceKm': schoolDistanceKm,
    'estimatedMonthlyFee': estimatedMonthlyFee,
  });
}

/// A parent's rating of a driver for one month (`ReviewDto`).
class Review {
  const Review({
    this.id,
    this.stars = 0,
    this.feedback,
    this.parentName,
    this.driverId,
    this.driverName,
    this.ratingPeriod,
    this.createdAt,
  });

  factory Review.fromJson(JsonMap json) => Review(
    id: asInt(json['id']),
    stars: asInt(json['stars']) ?? 0,
    feedback: asString(json['feedback']),
    parentName: asString(json['parentName']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    ratingPeriod: asString(json['ratingPeriod']),
    createdAt: asInstant(json['createdAt']),
  );

  final int? id;
  final int stars;
  final String? feedback;
  final String? parentName;
  final int? driverId;
  final String? driverName;

  /// The month the rating is for, `YYYY-MM`.
  final String? ratingPeriod;
  final DateTime? createdAt;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'stars': stars,
    'feedback': feedback,
    'parentName': parentName,
    'driverId': driverId,
    'driverName': driverName,
    'ratingPeriod': ratingPeriod,
    'createdAt': createdAt?.toIso8601String(),
  });
}

/// A driver's public profile with reviews (`DriverPublicDto`).
class DriverPublic {
  const DriverPublic({required this.driver, this.reviews = const []});

  factory DriverPublic.fromJson(JsonMap json) => DriverPublic(
    driver: DriverCard.fromJson(asMap(json['driver'])),
    reviews: asList(json['reviews'], Review.fromJson),
  );

  final DriverCard driver;
  final List<Review> reviews;

  JsonMap toJson() => {
    'driver': driver.toJson(),
    'reviews': [for (final review in reviews) review.toJson()],
  };
}

/// Body of `POST /api/parent/ratings`.
class RatingInput {
  const RatingInput({
    required this.driverId,
    required this.stars,
    this.feedback,
  });

  final int driverId;
  final int stars;
  final String? feedback;

  JsonMap toJson() => withoutNulls({
    'driverId': driverId,
    'stars': stars,
    'feedback': (feedback ?? '').trim().isEmpty ? null : feedback!.trim(),
  });
}
