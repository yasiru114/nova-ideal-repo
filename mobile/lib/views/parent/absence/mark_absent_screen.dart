import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/absences_controller.dart';
import '../../../controllers/children_controller.dart';
import '../../../controllers/tracking_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/absence.dart';
import '../../../models/enums.dart';
import '../../../models/student.dart';
import '../../common/app_text_field.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/error_text.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'absence_text.dart';
import 'date_strip.dart';

/// "Mark absent": choose the child, the day, which trip and a reason.
/// Trips whose cutoff time has passed are shown but cannot be chosen.
class MarkAbsentScreen extends StatefulWidget {
  const MarkAbsentScreen({super.key, this.studentId});

  /// The child to preselect; the child shown on Home when null.
  final int? studentId;

  @override
  State<MarkAbsentScreen> createState() => _MarkAbsentScreenState();
}

class _MarkAbsentScreenState extends State<MarkAbsentScreen>
    with ServerErrors<MarkAbsentScreen> {
  static const _reasons = ['Sick', 'Medical appointment', 'Family event'];
  static const _other = 'Other';

  final _otherReason = TextEditingController();
  Timer? _clockTimer;
  int? _studentId;
  Day? _date;
  TripPlan? _scope;
  String? _reason;
  bool _scopeMissing = false;

  @override
  void initState() {
    super.initState();
    final children = context.read<ChildrenController>();
    final wanted = widget.studentId ?? children.selected?.id;
    final withDriver = children.children.where((child) => child.hasDriver);
    _studentId = withDriver.any((child) => child.id == wanted)
        ? wanted
        : withDriver.firstOrNull?.id;
    // "4 h 12 min left" must keep counting down, and an option must switch
    // to unavailable when its cutoff passes while the screen is open.
    _clockTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _otherReason.dispose();
    super.dispose();
  }

  Future<void> _confirm(Student child, Day date) async {
    final scope = _scope;
    if (scope == null) {
      setState(() => _scopeMissing = true);
      return;
    }
    clearServerErrors();
    final navigator = Navigator.of(context);
    final tracking = context.read<TrackingController>();
    final reason = _reason == _other ? _otherReason.text : _reason;
    final result = await context.read<AbsencesController>().report(
      AbsenceInput(
        studentId: child.id,
        date: date,
        scope: scope,
        reason: reason,
      ),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
      return;
    }
    final absence = result.value;
    if (absence == null) return;
    // The status sentence on Home and Track now says "marked absent".
    tracking.refresh();
    navigator.pushReplacementNamed(
      Routes.absenceRecorded,
      arguments: absence.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = context.watch<ChildrenController>().children;
    final withDriver = [
      for (final child in children)
        if (child.hasDriver) child,
    ];
    final child = withDriver.where((c) => c.id == _studentId).firstOrNull;
    if (child == null) {
      return AppPage(
        title: context.tr('Mark absent'),
        body: ScrollableFill(
          child: EmptyState(
            icon: Icons.event_busy_outlined,
            title: context.tr('No school van yet'),
            message: context.tr(
              'You can report an absence once your child '
              'has a driver.',
            ),
            actionLabel: children.isEmpty ? null : context.tr('Find a driver'),
            onAction: children.isEmpty
                ? null
                : () => Navigator.of(context).pushReplacementNamed(
                    Routes.findDriver,
                    arguments: children.first.id,
                  ),
          ),
        ),
      );
    }
    final absences = context.watch<AbsencesController>();
    final rules = absences.rules;
    final today = absences.today;
    final days = rules.upcomingDays(today);
    final date = days.contains(_date) ? _date! : days.first;
    final options = rules.options(
      date: date,
      now: absences.now(),
      childPlan: child.assignment?.plan ?? TripPlan.both,
    );
    // A choice made earlier may have become unavailable (cutoff passed,
    // another day or child chosen).
    final scope = options.any((o) => o.scope == _scope && o.available)
        ? _scope
        : null;
    _scope = scope;
    final theme = Theme.of(context).textTheme;
    final driverName = Fmt.firstName(
      child.assignment?.driverName ?? context.tr('The driver'),
    );
    return AppPage(
      title: context.tr('Mark absent'),
      bottomBar: PrimaryButton(
        label: context.tr('Confirm absence'),
        busy: absences.busy,
        onPressed: () => _confirm(child, date),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(context.tr('Child'), style: theme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in withDriver)
                ChoicePill(
                  label: option.firstName,
                  selected: option.id == child.id,
                  leading: InitialsAvatar(
                    name: option.fullName,
                    size: 32,
                    onHero: option.id == child.id,
                  ),
                  onTap: () => setState(() => _studentId = option.id),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(context.tr('Date'), style: theme.labelLarge),
          const SizedBox(height: 8),
          DateStrip(
            days: days,
            selected: date,
            today: today,
            onSelected: (day) => setState(() => _date = day),
          ),
          const SizedBox(height: 18),
          Text(context.tr('Which trip?'), style: theme.labelLarge),
          const SizedBox(height: 8),
          for (final option in options) ...[
            OptionTile(
              title: context.tr(Labels.absenceScope(option.scope)),
              note: AbsenceText.optionNote(context, option, child.firstName),
              noteIsWarning: !option.available,
              enabled: option.available,
              selected: scope == option.scope,
              onTap: () => setState(() {
                _scope = option.scope;
                _scopeMissing = false;
              }),
            ),
            const SizedBox(height: 8),
          ],
          if (_scopeMissing && scope == null)
            Text(
              context.tr('Choose which trip'),
              style: TextStyle(
                color: context.palette.danger,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          if (options.every((option) => !option.available))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: InfoBanner(
                tone: StatusTone.warning,
                message: context.tr(
                  'It is too late to report an absence for '
                  'this day in the app. Choose another day, or contact '
                  'support for changes.',
                ),
                action: TextButton(
                  onPressed: () => Navigator.of(context).pushNamed(Routes.help),
                  child: Text(context.tr('Help & support')),
                ),
              ),
            ),
          const SizedBox(height: 14),
          Text(context.tr('Reason'), style: theme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final reason in [..._reasons, _other])
                ChoicePill(
                  label: context.tr(reason),
                  selected: _reason == reason,
                  onTap: () => setState(
                    () => _reason = _reason == reason ? null : reason,
                  ),
                ),
            ],
          ),
          if (_reason == _other) ...[
            const SizedBox(height: 10),
            AppTextField(
              label: context.tr('Tell us the reason'),
              optional: true,
              controller: _otherReason,
              maxLength: 200,
              errorText: fieldError('reason'),
              onChanged: (_) => clearFieldError('reason'),
            ),
          ],
          const SizedBox(height: 16),
          InfoBanner(
            tone: StatusTone.neutral,
            icon: Icons.shield_outlined,
            message: context.tr(
              '{name} keeps the seat. {driver}’s stop list '
              'updates automatically for this trip only.',
              {'name': child.firstName, 'driver': driverName},
            ),
          ),
          if (formError != null) ...[
            const SizedBox(height: 12),
            InfoBanner(
              tone: StatusTone.danger,
              title: context.errorTitle(formError!),
              message: context.errorMessage(formError!),
            ),
          ],
        ],
      ),
    );
  }
}
