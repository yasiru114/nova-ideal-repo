import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student.dart';
import '../../common/app_text_field.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../../common/fallback_screens.dart';
import '../../common/load_on_start.dart';
import '../../common/status_chip.dart';
import 'child_form_data.dart';
import 'child_form_steps.dart';

/// Add a child in three steps (Details, Health, Pickup people) or edit an
/// existing child (Details and Health; pickup people are managed on the
/// child's profile).
class ChildFormScreen extends StatefulWidget {
  const ChildFormScreen({super.key, this.studentId});

  /// Null to add a child; the id of the child to edit otherwise.
  final int? studentId;

  @override
  State<ChildFormScreen> createState() => _ChildFormScreenState();
}

class _ChildFormScreenState extends State<ChildFormScreen>
    with ServerErrors<ChildFormScreen>, LoadOnStart<ChildFormScreen> {
  // The server's field names, grouped by the step that shows them.
  static const _healthFields = {
    'allergies',
    'medicalNotes',
    'emergencyContactName',
    'emergencyContactPhone',
  };

  final _detailsForm = GlobalKey<FormState>();
  final _healthForm = GlobalKey<FormState>();
  late final ChildFormData _data;
  late final Student? _original;
  int _step = 0;

  /// Set when Next is pressed, so "choose a school" and "choose the
  /// pickup point" are only shown after the parent has tried to continue.
  bool _detailsChecked = false;

  bool get _editing => widget.studentId != null;

  int get _stepCount => _editing ? 2 : 3;

  @override
  void initState() {
    super.initState();
    final id = widget.studentId;
    _original = id == null ? null : context.read<ChildrenController>().byId(id);
    _data = ChildFormData(_original);
  }

  @override
  void onStart() => context.read<ChildrenController>().loadSchools();

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  bool _currentStepIsValid() {
    if (_step == 0) {
      setState(() => _detailsChecked = true);
      final fieldsValid = _detailsForm.currentState!.validate();
      return fieldsValid && _data.school != null && _data.pickupPoint != null;
    }
    if (_step == 1) return _healthForm.currentState!.validate();
    return true;
  }

  void _next() {
    if (!_currentStepIsValid()) return;
    if (_step < _stepCount - 1) {
      setState(() => _step++);
    } else {
      _save();
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _save() async {
    clearServerErrors();
    final controller = context.read<ChildrenController>();
    final input = _data.toInput();
    final result = _editing
        ? await controller.update(widget.studentId!, input)
        : await controller.add(input, pickupPeople: _data.pickupPeople);
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      _showFailure(error);
      return;
    }
    if (!result.ok) return;
    final name = result.value?.firstName ?? '';
    if (!_editing && controller.pickupPeopleNotSaved > 0) {
      showErrorSnack(
        context,
        context.tr(
          '{name} was added, but some pickup people could not be '
          'saved. Add them again from the profile.',
          {'name': name},
        ),
      );
    } else {
      showSuccessSnack(
        context,
        _editing
            ? context.tr('Changes saved')
            : context.tr('{name} was added', {'name': name}),
      );
    }
    Navigator.of(context).pop();
  }

  /// Shows the server's messages and opens the step that has the first
  /// field it complained about.
  void _showFailure(ApiException error) {
    showServerErrors(error);
    if (error.fieldErrors.isEmpty) return;
    final onHealth = error.fieldErrors.keys.every(_healthFields.contains);
    setState(() => _step = onHealth ? 1 : 0);
  }

  @override
  Widget build(BuildContext context) {
    if (_editing && _original == null) {
      return NotFoundScreen(
        message: context.tr('This child is no longer on your account.'),
      );
    }
    final busy = context.watch<ChildrenController>().busy;
    final titles = [
      context.tr('Details'),
      context.tr('Health'),
      context.tr('Pickup people'),
    ];
    final isLast = _step == _stepCount - 1;
    return PopScope(
      // The system Back button goes one step back, not out of the form.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppPage(
        title: _editing ? context.tr('Edit child') : context.tr('Add a child'),
        subtitle: context.tr('Step {step} of {count} · {title}', {
          'step': _step + 1,
          'count': _stepCount,
          'title': titles[_step],
        }),
        onBack: _back,
        bottomBar: PrimaryButton(
          label: isLast
              ? (_editing
                    ? context.tr('Save changes')
                    : context.tr('Add child'))
              : context.tr('Next'),
          busy: busy,
          onPressed: _next,
        ),
        body: Column(
          children: [
            _StepBar(step: _step, count: _stepCount),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (formError != null) ...[
                    InfoBanner(
                      tone: StatusTone.danger,
                      message: context.errorMessage(formError!),
                    ),
                    const SizedBox(height: 14),
                  ],
                  // The three steps stay in the tree (hidden) so that
                  // their text and validation survive moving between them.
                  Offstage(
                    offstage: _step != 0,
                    child: Form(
                      key: _detailsForm,
                      child: ChildDetailsStep(
                        data: _data,
                        checked: _detailsChecked,
                        fieldError: fieldError,
                        clearFieldError: clearFieldError,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ),
                  Offstage(
                    offstage: _step != 1,
                    child: Form(
                      key: _healthForm,
                      child: ChildHealthStep(
                        data: _data,
                        fieldError: fieldError,
                        clearFieldError: clearFieldError,
                      ),
                    ),
                  ),
                  if (!_editing)
                    Offstage(
                      offstage: _step != 2,
                      child: ChildPeopleStep(
                        data: _data,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The progress bar under the title: one segment per step.
class _StepBar extends StatelessWidget {
  const _StepBar({required this.step, required this.count});

  final int step;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= step ? palette.primary : palette.neutralSoft,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
