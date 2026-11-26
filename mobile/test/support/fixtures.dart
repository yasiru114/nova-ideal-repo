import 'dart:convert';
import 'dart:io';

/// Reads `test/fixtures/<name>.json`.
///
/// The files are real answers captured from the running backend with
/// `tool/capture_fixtures.ps1` (the sign-in token is replaced by a dummy),
/// so the parsing tests check the app against what the server really
/// sends, not against what we think it sends.
Object? fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync());

Map<String, dynamic> fixtureMap(String name) =>
    (fixture(name) as Map).cast<String, dynamic>();

List<dynamic> fixtureList(String name) => fixture(name) as List<dynamic>;

/// A deep copy of a fixture with some fields replaced. Used for states the
/// demo data did not contain when the fixtures were captured (a running
/// trip, a stale position); the shape still comes from the real answer.
Map<String, dynamic> fixtureWith(String name, Map<String, dynamic> changes) =>
    _merge(fixtureMap(name), changes);

Map<String, dynamic> _merge(
  Map<String, dynamic> base,
  Map<String, dynamic> changes,
) {
  final result = Map<String, dynamic>.of(base);
  changes.forEach((key, value) {
    final current = result[key];
    if (value is Map<String, dynamic> && current is Map) {
      result[key] = _merge(current.cast<String, dynamic>(), value);
    } else {
      result[key] = value;
    }
  });
  return result;
}
