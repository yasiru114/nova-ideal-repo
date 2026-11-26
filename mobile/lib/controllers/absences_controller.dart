import '../core/formatters/colombo_time.dart';
import '../models/absence.dart';
import '../services/absences_api.dart';
import 'absence_rules.dart';
import 'base_controller.dart';
import 'rules_controller.dart';

/// Reporting and withdrawing absences.
class AbsencesController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  AbsencesController({
    required this._api,
    required this._rules,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AbsencesApi _api;
  final RulesController _rules;
  final DateTime Function() _clock;

  /// Newest date first, as the server sends them.
  List<Absence> absences = [];

  /// The cutoff rules, built from the latest server settings.
  AbsenceRules get rules => AbsenceRules(_rules.rules);

  DateTime now() => _clock();

  Day get today => ColomboTime.today(_clock());

  /// Absences still to come (today or later, not withdrawn), soonest first.
  List<Absence> get upcoming {
    final list = [
      for (final absence in absences)
        if (absence.isActive &&
            absence.date != null &&
            !absence.date!.isBefore(today))
          absence,
    ];
    list.sort((a, b) => a.date!.compareTo(b.date!));
    return list;
  }

  /// Past and withdrawn absences, newest first.
  List<Absence> get past {
    final current = upcoming.map((absence) => absence.id).toSet();
    return [
      for (final absence in absences)
        if (!current.contains(absence.id)) absence,
    ];
  }

  Absence? byId(int id) {
    for (final absence in absences) {
      if (absence.id == id) return absence;
    }
    return null;
  }

  Future<void> load() => runLoad(() async {
    absences = await _api.list();
  });

  Future<ActionResult<Absence>> report(AbsenceInput input) =>
      runAction(() async {
        final created = await _api.report(input);
        absences = [created, ...absences];
        return created;
      });

  /// "Restore trip": the child travels after all.
  Future<ActionResult<Absence>> withdraw(int id) => runAction(() async {
    final withdrawn = await _api.withdraw(id);
    absences = [
      for (final absence in absences)
        if (absence.id == id) withdrawn else absence,
    ];
    return withdrawn;
  });
}
