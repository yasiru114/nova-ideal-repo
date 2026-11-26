import '../models/json.dart';
import '../models/student.dart';
import 'api_client.dart';

/// `/api/parent/students/**`: the parent's children.
class StudentsApi {
  StudentsApi(this._client);

  static const String _base = '/api/parent/students';

  final ApiClient _client;

  Future<List<Student>> list() async =>
      asList(await _client.get(_base), Student.fromJson);

  Future<Student> get(int id) async =>
      Student.fromJson(asMap(await _client.get('$_base/$id')));

  Future<Student> create(StudentInput input) async =>
      Student.fromJson(asMap(await _client.post(_base, body: input.toJson())));

  Future<Student> update(int id, StudentInput input) async => Student.fromJson(
    asMap(await _client.put('$_base/$id', body: input.toJson())),
  );

  /// The server refuses (409) while the child has a driver.
  Future<void> delete(int id) async {
    await _client.delete('$_base/$id');
  }

  Future<Student> addPickupPerson(int id, PickupPersonInput input) async =>
      Student.fromJson(
        asMap(
          await _client.post('$_base/$id/pickup-people', body: input.toJson()),
        ),
      );

  Future<Student> removePickupPerson(int id, int personId) async =>
      Student.fromJson(
        asMap(await _client.delete('$_base/$id/pickup-people/$personId')),
      );
}
