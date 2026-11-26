import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/children_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/student.dart';
import 'package:novasys_mobile/services/common_api.dart';
import 'package:novasys_mobile/services/students_api.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

const studentsPath = '/api/parent/students';

/// A child the server has just created (no driver yet).
Map<String, dynamic> newChild({int id = 20, List<Object> people = const []}) =>
    {
      'id': id,
      'fullName': 'Amaya Silva',
      'grade': 'Grade 2',
      'school': {'id': 3, 'name': "St. Bridget's Convent"},
      'pickupAddress': '88 Main Street, Battaramulla',
      'pickupLatitude': 6.899,
      'pickupLongitude': 79.917,
      'pickupPeople': people,
    };

const input = StudentInput(
  fullName: 'Amaya Silva',
  schoolId: 3,
  pickupAddress: '88 Main Street, Battaramulla',
  pickupLatitude: 6.899,
  pickupLongitude: 79.917,
  grade: 'Grade 2',
);

void main() {
  late FakeApi api;
  late ChildrenController controller;

  setUp(() {
    api = FakeApi()..fixture('GET', studentsPath, 'students');
    controller = ChildrenController(
      StudentsApi(api.client),
      CommonApi(api.client),
    );
  });

  group('loading', () {
    test('shows loading, then the children', () async {
      final gate = api.hold('GET', studentsPath);
      final states = <String>[];
      controller.addListener(
        () => states.add(
          controller.loading
              ? 'loading'
              : controller.error != null
              ? 'error'
              : 'loaded',
        ),
      );

      final loading = controller.load();
      gate.complete();
      await loading;

      expect(states, ['loading', 'loaded']);
      expect(controller.children.map((c) => c.firstName), ['Kavin', 'Sanuli']);
      // The first child is selected until the parent picks another.
      expect(controller.selected?.id, 2);
    });

    test('no children yet (a new parent)', () async {
      api.reply('GET', studentsPath, []);
      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.children, isEmpty);
      expect(controller.selected, isNull);
    });

    test('failure, then a successful retry', () async {
      api.fail('GET', studentsPath, 500, 'The server had a problem');
      await controller.load();
      expect(controller.loaded, isFalse);
      expect(controller.error?.kind, ApiErrorKind.server);

      api.fixture('GET', studentsPath, 'students');
      await controller.load();
      expect(controller.error, isNull);
      expect(controller.children, hasLength(2));
    });

    test('a refresh that fails keeps the children on screen', () async {
      await controller.load();
      api.offline('GET', studentsPath);
      await controller.load();
      expect(controller.children, hasLength(2));
      expect(controller.loaded, isTrue);
      expect(controller.error?.kind, ApiErrorKind.noConnection);
    });
  });

  group('choosing a child', () {
    setUp(() => controller.load());

    test('select and look up', () {
      var notified = 0;
      controller.addListener(() => notified++);
      controller.select(1);
      expect(controller.selected?.fullName, 'Sanuli Perera');
      controller.select(1);
      expect(notified, 1, reason: 'selecting the same child changes nothing');
      expect(controller.byId(2)?.fullName, 'Kavin Perera');
      expect(controller.byId(404), isNull);
    });
  });

  group('adding a child', () {
    setUp(() => controller.load());

    test('the new child is added and becomes the selected one', () async {
      api.reply('POST', studentsPath, newChild());
      final result = await controller.add(input);
      expect(result.ok, isTrue);
      expect(controller.children, hasLength(3));
      expect(controller.selected?.id, 20);
      expect(controller.selected?.hasDriver, isFalse);
      // Optional text is sent as "" so that an edit can clear it.
      expect(api.callsTo('POST', studentsPath).single.json, {
        'fullName': 'Amaya Silva',
        'schoolId': 3,
        'grade': 'Grade 2',
        'pickupAddress': '88 Main Street, Battaramulla',
        'pickupLatitude': 6.899,
        'pickupLongitude': 79.917,
        'allergies': '',
        'medicalNotes': '',
        'emergencyContactName': '',
        'emergencyContactPhone': '',
      });
    });

    test('pickup people are saved after the child exists', () async {
      api
        ..reply('POST', studentsPath, newChild())
        ..handle('POST', '$studentsPath/20/pickup-people', (call) {
          return FakeReply.ok(
            newChild(
              people: [
                {'id': 1, 'name': call.json['name']},
              ],
            ),
          );
        });
      final result = await controller.add(
        input,
        pickupPeople: const [
          PickupPersonInput(name: 'Priyanka Silva', relation: 'Mother'),
        ],
      );
      expect(result.value?.pickupPeople.single.name, 'Priyanka Silva');
      expect(controller.pickupPeopleNotSaved, 0);
      expect(controller.byId(20)?.pickupPeople, hasLength(1));
    });

    test('a pickup person that fails does not lose the child', () async {
      api
        ..reply('POST', studentsPath, newChild())
        ..fail(
          'POST',
          '$studentsPath/20/pickup-people',
          400,
          'Enter a valid phone number',
        );
      final result = await controller.add(
        input,
        pickupPeople: const [
          PickupPersonInput(name: 'A', phone: 'x'),
          PickupPersonInput(name: 'B', phone: 'y'),
        ],
      );
      expect(result.ok, isTrue);
      expect(controller.children, hasLength(3));
      expect(controller.pickupPeopleNotSaved, 2);
    });

    test('validation errors come back per field', () async {
      api.fail(
        'POST',
        studentsPath,
        400,
        'Please correct the highlighted fields',
        fieldErrors: {'fullName': "Enter the child's name"},
      );
      final result = await controller.add(input);
      expect(result.ok, isFalse);
      expect(result.error?.fieldErrors['fullName'], "Enter the child's name");
      expect(controller.children, hasLength(2));
    });
  });

  group('editing and removing', () {
    setUp(() => controller.load());

    test('an edit replaces the child in the list', () async {
      api.reply('PUT', '$studentsPath/1', {
        ...fixtureMap('student_detail'),
        'grade': 'Grade 6 - A',
      });
      final student = controller.byId(1)!;
      final result = await controller.update(
        1,
        StudentInput.fromStudent(student).copyWith(grade: 'Grade 6 - A'),
      );
      expect(result.ok, isTrue);
      expect(controller.byId(1)?.grade, 'Grade 6 - A');
      expect(controller.children, hasLength(2));
    });

    test('a child with a driver cannot be removed (409)', () async {
      api.fail(
        'DELETE',
        '$studentsPath/1',
        409,
        'Sanuli still has a driver. Ask support to end the service first.',
      );
      final result = await controller.remove(1);
      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(result.error?.message, contains('still has a driver'));
      expect(controller.children, hasLength(2));
    });

    test('removing the selected child selects another', () async {
      api.reply('DELETE', '$studentsPath/1', null);
      controller.select(1);
      final result = await controller.remove(1);
      expect(result.ok, isTrue);
      expect(controller.children.map((c) => c.id), [2]);
      expect(controller.selected?.id, 2);
    });

    test('adding and removing a pickup person', () async {
      final detail = fixtureMap('student_detail');
      final people = (detail['pickupPeople'] as List).cast<Object>();
      api
        ..reply('POST', '$studentsPath/1/pickup-people', {
          ...detail,
          'pickupPeople': [
            ...people,
            {'id': 9, 'name': 'Aunt Mala', 'relation': 'Aunt'},
          ],
        })
        ..reply('DELETE', '$studentsPath/1/pickup-people/9', detail);

      final added = await controller.addPickupPerson(
        1,
        const PickupPersonInput(name: 'Aunt Mala', relation: 'Aunt'),
      );
      expect(added.value?.pickupPeople, hasLength(4));
      expect(api.callsTo('POST', '$studentsPath/1/pickup-people').single.json, {
        'name': 'Aunt Mala',
        'relation': 'Aunt',
      });

      final removed = await controller.removePickupPerson(1, 9);
      expect(removed.value?.pickupPeople, hasLength(3));
      expect(controller.byId(1)?.pickupPeople, hasLength(3));
    });
  });

  group('schools for the child form', () {
    test('loaded once and kept', () async {
      api.fixture('GET', '/api/schools', 'schools');
      await controller.loadSchools();
      await controller.loadSchools();
      expect(controller.schools, hasLength(3));
      expect(api.callsTo('GET', '/api/schools'), hasLength(1));
    });

    test('a failure can be retried', () async {
      api.offline('GET', '/api/schools');
      await controller.loadSchools();
      expect(controller.schoolsError?.kind, ApiErrorKind.noConnection);
      expect(controller.schoolsLoading, isFalse);

      api.fixture('GET', '/api/schools', 'schools');
      await controller.loadSchools();
      expect(controller.schoolsError, isNull);
      expect(controller.schools, hasLength(3));
    });
  });
}
