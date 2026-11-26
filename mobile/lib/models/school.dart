import '../core/formatters/colombo_time.dart';
import 'geo_point.dart';
import 'json.dart';

/// A school served by NovaSys (`SchoolDto`).
class School {
  const School({
    required this.id,
    required this.name,
    this.address,
    this.latitude,
    this.longitude,
    this.morningBell,
    this.afternoonClose,
  });

  factory School.fromJson(JsonMap json) => School(
    id: asInt(json['id']) ?? 0,
    name: asString(json['name']) ?? '',
    address: asString(json['address']),
    latitude: asDouble(json['latitude']),
    longitude: asDouble(json['longitude']),
    morningBell: asClock(json['morningBell']),
    afternoonClose: asClock(json['afternoonClose']),
  );

  final int id;
  final String name;
  final String? address;
  final double? latitude;
  final double? longitude;
  final ClockTime? morningBell;
  final ClockTime? afternoonClose;

  GeoPoint? get location => GeoPoint.maybe(latitude, longitude);

  JsonMap toJson() => withoutNulls({
    'id': id,
    'name': name,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'morningBell': morningBell?.toIso(),
    'afternoonClose': afternoonClose?.toIso(),
  });
}

/// The business rules returned by `GET /api/settings`.
class ServerSettings {
  const ServerSettings({
    this.timezone = 'Asia/Colombo',
    this.morningAbsenceCutoff = const ClockTime(6, 0),
    this.afternoonAbsenceCutoff = const ClockTime(11, 0),
    this.staleLocationSeconds = 60,
    this.oneWayFactor = 0.6,
    this.paymentDueDay = 10,
    this.weekendTrips = false,
  });

  /// Missing values keep the defaults documented in CLIENT_GUIDE.md.
  factory ServerSettings.fromJson(JsonMap json) {
    const defaults = ServerSettings();
    return ServerSettings(
      timezone: asString(json['timezone']) ?? defaults.timezone,
      morningAbsenceCutoff:
          asClock(json['morningAbsenceCutoff']) ??
          defaults.morningAbsenceCutoff,
      afternoonAbsenceCutoff:
          asClock(json['afternoonAbsenceCutoff']) ??
          defaults.afternoonAbsenceCutoff,
      staleLocationSeconds:
          asInt(json['staleLocationSeconds']) ?? defaults.staleLocationSeconds,
      oneWayFactor: asDouble(json['oneWayFactor']) ?? defaults.oneWayFactor,
      paymentDueDay: asInt(json['paymentDueDay']) ?? defaults.paymentDueDay,
      weekendTrips: asBool(json['weekendTrips']),
    );
  }

  final String timezone;

  /// Latest time on the day to report or withdraw a morning absence.
  final ClockTime morningAbsenceCutoff;
  final ClockTime afternoonAbsenceCutoff;

  /// A bus position older than this is shown as stale, never as live.
  final int staleLocationSeconds;

  /// A one-way plan costs this share of the full monthly fee.
  final double oneWayFactor;
  final int paymentDueDay;

  /// Whether trips also run on Saturday and Sunday.
  final bool weekendTrips;
}
