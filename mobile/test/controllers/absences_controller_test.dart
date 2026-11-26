import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/absence_rules.dart';
import 'package:novasys_mobile/controllers/absences_controller.dart';
import 'package:novasys_mobile/controllers/rules_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/formatters/colombo_time.dart';
import 'package:novasys_mobile/models/absence.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/services/absences_api.dart';
import 'package:novasys_mobile/services/common_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';

Map<String, dynamic> absenceJson({
  required int id,
  required String date,
  String scope = 'MORNING',
  String status = 'ACTIVE',
  bool canCancel = true,
}) => {
  'id': id,
  'studentId': 1,
  'studentName': 'Sanuli Perera',
  'date': date,
  'scope': scope,
  'reason': 'Sick',
  'status': status,
  'canCancel': canCancel,
  'createdAt': '2026-11-24T10:00:00Z',
};

void main() {
  late FakeApi api;
  late FakeClock clock;
  late RulesController rules;
  late AbsencesController controller;

  setUp(() {
    api = FakeApi()..fixture('GET', '/api/settings', 'settings');
    // Wednesday 25 November 2026, 05:30 in Colombo.
    clock = FakeClock(DateTime.utc(2026, 11, 25, 0, 0));
    rules = RulesController(CommonApi(api.client));
    controller = AbsencesController(
      api: AbsencesApi(api.client),
      rules: rules,
      clock: clock.call,
    );
  });

  group('loading the list', () {
    test('shows loading, then the absences', () async {
      api.reply('GET', '/api/parent/absences', [
        absenceJson(id: 1, date: '2026-11-26'),
      ]);
      final gate = api.hold('GET', '/api/parent/absences');

      final loading = controller.load();
      expect(controller.loading, isTrue);
      expect(controller.loaded, isFalse);

      gate.complete();
      await loading;
      expect(controller.loading, isFalse);
      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.absences.single.id, 1);
    });

    test('an empty list is a success, not an error', () async {
      api.reply('GET', '/api/parent/absences', []);
      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.absences, isEmpty);
      expect(controller.upcoming, isEmpty);
      expect(controller.past, isEmpty);
    });

    test('a failure is kept as the error and loading stops', () async {
      api.offline('GET', '/api/parent/absences');
      await controller.load();
      expect(controller.loading, isFalse);
      expect(controller.loaded, isFalse);
      expect(controller.error?.kind, ApiErrorKind.noConnection);
    });

    test('a retry after a failure clears the error', () async {
      api.fail('GET', '/api/parent/absences', 500, 'Database is down');
      await controller.load();
      expect(controller.error?.message, 'Database is down');

      api.reply('GET', '/api/parent/absences', []);
      await controller.load();
      expect(controller.error, isNull);
      expect(controller.loaded, isTrue);
    });
  });

  group('upcoming and earlier', () {
    test('today and later are upcoming, soonest first', () async {
      api.reply('GET', '/api/parent/absences', [
        absenceJson(id: 3, date: '2026-11-30'),
        absenceJson(id: 2, date: '2026-11-25'),
        absenceJson(id: 1, date: '2026-11-20'),
        absenceJson(id: 4, date: '2026-11-27', status: 'CANCELLED'),
      ]);
      await controller.load();
      expect(controller.today, const Day(2026, 11, 25));
      expect(controller.upcoming.map((a) => a.id), [2, 3]);
      // Past days and withdrawn absences.
      expect(controller.past.map((a) => a.id), [1, 4]);
      expect(controller.byId(3)?.date, const Day(2026, 11, 30));
      expect(controller.byId(99), isNull);
    });

    test('"today" follows the Colombo calendar', () {
      // 18:30 UTC on the 25th is 00:00 on the 26th in Colombo.
      clock.now = DateTime.utc(2026, 11, 25, 18, 30);
      expect(controller.today, const Day(2026, 11, 26));
    });
  });

  group('cutoff rules come from the server settings', () {
    test('the documented defaults are used until the settings load', () {
      final option = controller.rules.option(
        TripPlan.morning,
        date: controller.today,
        now: controller.now(),
      );
      expect(option.cutoff, const ClockTime(6, 0));
      expect(option.available, isTrue);
    });

    test('after 06:00 the morning option is blocked', () async {
      await rules.load();
      clock.now = DateTime.utc(2026, 11, 25, 0, 31); // 06:01 in Colombo
      final options = controller.rules.options(
        date: controller.today,
        now: controller.now(),
      );
      expect(options[0].block, AbsenceBlock.cutoffPassed);
      expect(options[1].available, isTrue);
      expect(options[2].block, AbsenceBlock.cutoffPassed);
    });

    test('a cutoff changed by the admin is picked up', () async {
      api.reply('GET', '/api/settings', {
        'morningAbsenceCutoff': '05:00:00',
        'afternoonAbsenceCutoff': '10:00:00',
      });
      await rules.load();
      // 05:30 in Colombo is now too late for the morning.
      final option = controller.rules.option(
        TripPlan.morning,
        date: controller.today,
        now: controller.now(),
      );
      expect(option.cutoff, const ClockTime(5, 0));
      expect(option.available, isFalse);
    });
  });

  group('reporting an absence', () {
    const input = AbsenceInput(
      studentId: 1,
      date: Day(2026, 11, 26),
      scope: TripPlan.both,
      reason: 'Sick',
    );

    test('success adds it to the list and returns it', () async {
      api.reply(
        'POST',
        '/api/parent/absences',
        absenceJson(id: 9, date: '2026-11-26', scope: 'BOTH'),
      );
      final result = await controller.report(input);
      expect(result.ok, isTrue);
      expect(result.value?.id, 9);
      expect(controller.absences.single.scope, TripPlan.both);
      expect(controller.busy, isFalse);
      expect(api.calls.single.json, {
        'studentId': 1,
        'date': '2026-11-26',
        'scope': 'BOTH',
        'reason': 'Sick',
      });
    });

    test('the server has the final say on the cutoff', () async {
      api.fail(
        'POST',
        '/api/parent/absences',
        400,
        'The cutoff time for the morning trip (06:00) has passed.',
      );
      final result = await controller.report(input);
      expect(result.ok, isFalse);
      expect(result.error?.kind, ApiErrorKind.badRequest);
      expect(
        result.error?.message,
        'The cutoff time for the morning trip (06:00) has passed.',
      );
      expect(controller.absences, isEmpty);
      expect(controller.busy, isFalse);
    });

    test('a duplicate is a conflict', () async {
      api.fail(
        'POST',
        '/api/parent/absences',
        409,
        'An absence is already recorded for that trip.',
      );
      final result = await controller.report(input);
      expect(result.error?.kind, ApiErrorKind.conflict);
    });

    test('a double tap sends one request', () async {
      api.reply(
        'POST',
        '/api/parent/absences',
        absenceJson(id: 9, date: '2026-11-26'),
      );
      final gate = api.hold('POST', '/api/parent/absences');
      final first = controller.report(input);
      expect(controller.busy, isTrue);
      final second = await controller.report(input);
      expect(second.ignored, isTrue);
      expect(second.ok, isFalse);

      gate.complete();
      expect((await first).ok, isTrue);
      expect(api.callsTo('POST', '/api/parent/absences'), hasLength(1));
      expect(controller.absences, hasLength(1));
    });
  });

  group('restoring a trip', () {
    test('the absence stays in the list as withdrawn', () async {
      api
        ..reply('GET', '/api/parent/absences', [
          absenceJson(id: 5, date: '2026-11-26'),
        ])
        ..reply(
          'DELETE',
          '/api/parent/absences/5',
          absenceJson(
            id: 5,
            date: '2026-11-26',
            status: 'CANCELLED',
            canCancel: false,
          ),
        );
      await controller.load();
      expect(controller.upcoming, hasLength(1));

      final result = await controller.withdraw(5);
      expect(result.ok, isTrue);
      expect(result.value?.isActive, isFalse);
      expect(controller.upcoming, isEmpty);
      expect(controller.past.single.status, AbsenceStatus.cancelled);
    });

    test('too late to restore: the list is left as it was', () async {
      api
        ..reply('GET', '/api/parent/absences', [
          absenceJson(id: 5, date: '2026-11-25'),
        ])
        ..fail(
          'DELETE',
          '/api/parent/absences/5',
          400,
          'The trip has already started.',
        );
      await controller.load();
      final result = await controller.withdraw(5);
      expect(result.error?.message, 'The trip has already started.');
      expect(controller.absences.single.isActive, isTrue);
    });
  });

  test('nothing is notified after the controller is disposed', () async {
    api.reply('GET', '/api/parent/absences', []);
    final gate = api.hold('GET', '/api/parent/absences');
    final loading = controller.load();
    controller.dispose();
    gate.complete();
    // Must not throw "used after being disposed".
    await loading;
    expect(controller.isDisposed, isTrue);
  });
}
