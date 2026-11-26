/// Small helpers for reading API JSON safely. Every field in the API
/// reference may be absent or null, so nothing here ever throws.
library;

import '../core/formatters/colombo_time.dart';

typedef JsonMap = Map<String, dynamic>;

JsonMap asMap(Object? value) =>
    value is Map ? value.cast<String, dynamic>() : <String, dynamic>{};

int? asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

String? asString(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

bool asBool(Object? value, {bool fallback = false}) =>
    value is bool ? value : fallback;

/// A timestamp (`2026-10-08T05:12:00Z`) as a UTC [DateTime].
DateTime? asInstant(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

Day? asDay(Object? value) => Day.tryParse(value);

ClockTime? asClock(Object? value) => ClockTime.tryParse(value);

/// A nested object, or null when it is missing.
T? asObject<T>(Object? value, T Function(JsonMap json) fromJson) =>
    value is Map ? fromJson(value.cast<String, dynamic>()) : null;

/// A list of objects; a missing list becomes an empty one.
List<T> asList<T>(Object? value, T Function(JsonMap json) fromJson) {
  if (value is! List) return <T>[];
  return [
    for (final item in value)
      if (item is Map) fromJson(item.cast<String, dynamic>()),
  ];
}

List<String> asStringList(Object? value) =>
    value is List ? [for (final item in value) '$item'] : <String>[];

List<int> asIntList(Object? value) => value is List
    ? [
        for (final item in value)
          if (asInt(item) != null) asInt(item)!,
      ]
    : <int>[];

/// Removes null values so optional request fields are simply left out.
JsonMap withoutNulls(JsonMap json) => {
  for (final entry in json.entries)
    if (entry.value != null) entry.key: entry.value,
};
