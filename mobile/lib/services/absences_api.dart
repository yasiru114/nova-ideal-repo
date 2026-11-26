import '../models/absence.dart';
import '../models/json.dart';
import 'api_client.dart';

/// `/api/parent/absences/**`
class AbsencesApi {
  AbsencesApi(this._client);

  static const String _base = '/api/parent/absences';

  final ApiClient _client;

  Future<List<Absence>> list() async =>
      asList(await _client.get(_base), Absence.fromJson);

  /// The server answers 400 when the cutoff has passed and 409 when an
  /// absence already exists for that trip.
  Future<Absence> report(AbsenceInput input) async =>
      Absence.fromJson(asMap(await _client.post(_base, body: input.toJson())));

  /// Withdraws an absence ("Restore trip"), allowed while `canCancel`.
  Future<Absence> withdraw(int id) async =>
      Absence.fromJson(asMap(await _client.delete('$_base/$id')));
}
