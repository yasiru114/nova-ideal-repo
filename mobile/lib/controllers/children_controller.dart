import '../core/errors/api_exception.dart';
import '../models/school.dart';
import '../models/student.dart';
import '../services/common_api.dart';
import '../services/students_api.dart';
import 'base_controller.dart';

/// The parent's children, which one is selected, and the school list used
/// by the child form.
class ChildrenController extends BaseController {
  ChildrenController(this._api, this._commonApi);

  final StudentsApi _api;
  final CommonApi _commonApi;

  List<Student> children = [];
  int? _selectedId;

  List<School> schools = [];
  bool schoolsLoading = false;
  ApiException? schoolsError;

  /// The child the Home and Track tabs are showing.
  Student? get selected {
    for (final child in children) {
      if (child.id == _selectedId) return child;
    }
    return children.isEmpty ? null : children.first;
  }

  Student? byId(int id) {
    for (final child in children) {
      if (child.id == id) return child;
    }
    return null;
  }

  Future<void> load() => runLoad(() async {
    children = await _api.list();
  });

  void select(int id) {
    if (_selectedId == id) return;
    _selectedId = id;
    notify();
  }

  Future<void> loadSchools({bool force = false}) async {
    if (schoolsLoading || (schools.isNotEmpty && !force)) return;
    schoolsLoading = true;
    schoolsError = null;
    notify();
    try {
      schools = await _commonApi.schools();
    } on ApiException catch (e) {
      schoolsError = e;
    } finally {
      schoolsLoading = false;
      notify();
    }
  }

  /// How many of the pickup people given to the last [add] could not be
  /// saved. The child itself was created; the view tells the parent to add
  /// those people again from the child's profile.
  int pickupPeopleNotSaved = 0;

  /// Adds a child, then the people allowed to receive them at drop-off
  /// (the server takes those one at a time, after the child exists).
  Future<ActionResult<Student>> add(
    StudentInput input, {
    List<PickupPersonInput> pickupPeople = const [],
  }) => runAction(() async {
    pickupPeopleNotSaved = 0;
    var created = await _api.create(input);
    children = [...children, created];
    _selectedId = created.id;
    for (final person in pickupPeople) {
      try {
        created = _replace(await _api.addPickupPerson(created.id, person));
      } on ApiException {
        pickupPeopleNotSaved++;
      }
    }
    return created;
  });

  Future<ActionResult<Student>> update(int id, StudentInput input) =>
      runAction(() async => _replace(await _api.update(id, input)));

  /// The server refuses while the child has a driver; its message explains.
  Future<ActionResult<void>> remove(int id) => runAction(() async {
    await _api.delete(id);
    children = [
      for (final child in children)
        if (child.id != id) child,
    ];
    if (_selectedId == id) _selectedId = null;
  });

  Future<ActionResult<Student>> addPickupPerson(
    int id,
    PickupPersonInput input,
  ) => runAction(() async => _replace(await _api.addPickupPerson(id, input)));

  Future<ActionResult<Student>> removePickupPerson(int id, int personId) =>
      runAction(
        () async => _replace(await _api.removePickupPerson(id, personId)),
      );

  Student _replace(Student updated) {
    children = [
      for (final child in children)
        if (child.id == updated.id) updated else child,
    ];
    return updated;
  }
}
