import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../models/school.dart';
import '../../common/app_text_field.dart';
import '../../common/status_chip.dart';
import 'child_form_data.dart';
import 'pickup_people_list.dart';
import 'pickup_person_sheet.dart';
import 'pickup_point_card.dart';
import 'school_picker_sheet.dart';

/// Step 1: who the child is, which school, and where the van picks up.
class ChildDetailsStep extends StatelessWidget {
  const ChildDetailsStep({
    super.key,
    required this.data,
    required this.checked,
    required this.fieldError,
    required this.clearFieldError,
    required this.onChanged,
  });

  final ChildFormData data;

  /// True after Next was pressed: missing choices are then pointed out.
  final bool checked;
  final String? Function(String name) fieldError;
  final void Function(String name) clearFieldError;

  /// Called after a value picked outside a text field has changed.
  final VoidCallback onChanged;

  Future<void> _pickBirthday(BuildContext context) async {
    final today = ColomboTime.today();
    final current = data.dateOfBirth ?? Day(today.year - 8, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(today.year - 25),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: context.tr('Date of birth'),
    );
    if (picked == null) return;
    data.dateOfBirth = Day(picked.year, picked.month, picked.day);
    clearFieldError('dateOfBirth');
    onChanged();
  }

  Future<void> _pickSchool(BuildContext context) async {
    final School? school = await showSchoolPicker(context);
    if (school == null) return;
    data.school = school;
    clearFieldError('schoolId');
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final schoolProblem =
        fieldError('schoolId') ??
        (checked && data.school == null
            ? context.tr('Choose the school')
            : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: context.tr("Child's full name"),
          controller: data.name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          validator: (value) =>
              Validators.required(value, "Enter the child's full name"),
          errorText: fieldError('fullName'),
          onChanged: (_) => clearFieldError('fullName'),
        ),
        const SizedBox(height: 14),
        PickerField(
          label: context.tr('Date of birth'),
          optional: true,
          value: data.dateOfBirth == null ? null : Fmt.date(data.dateOfBirth),
          hint: context.tr('Tap to choose'),
          icon: Icons.cake_outlined,
          errorText: fieldError('dateOfBirth'),
          onTap: () => _pickBirthday(context),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Grade'),
          optional: true,
          controller: data.grade,
          hint: context.tr('For example Grade 5'),
          textInputAction: TextInputAction.next,
          maxLength: 20,
          errorText: fieldError('grade'),
          onChanged: (_) => clearFieldError('grade'),
        ),
        const SizedBox(height: 6),
        PickerField(
          label: context.tr('School'),
          value: data.school?.name,
          hint: context.tr('Tap to choose'),
          icon: Icons.school_outlined,
          errorText: schoolProblem,
          onTap: () => _pickSchool(context),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Pickup address'),
          controller: data.address,
          hint: context.tr('House number, street, town'),
          maxLines: 2,
          textCapitalization: TextCapitalization.words,
          validator: (value) =>
              Validators.required(value, 'Enter the pickup address'),
          errorText: fieldError('pickupAddress'),
          onChanged: (_) => clearFieldError('pickupAddress'),
        ),
        const SizedBox(height: 14),
        PickupPointCard(
          point: data.pickupPoint,
          school: data.school,
          problem:
              fieldError('pickupLatitude') ??
              fieldError('pickupLongitude') ??
              (checked && data.pickupPoint == null
                  ? context.tr('Choose the pickup point on the map')
                  : null),
          onChanged: (point) {
            data.pickupPoint = point;
            clearFieldError('pickupLatitude');
            clearFieldError('pickupLongitude');
            onChanged();
          },
        ),
      ],
    );
  }
}

/// Step 2: what the driver should know about the child's health, and who
/// to call in an emergency.
class ChildHealthStep extends StatelessWidget {
  const ChildHealthStep({
    super.key,
    required this.data,
    required this.fieldError,
    required this.clearFieldError,
  });

  final ChildFormData data;
  final String? Function(String name) fieldError;
  final void Function(String name) clearFieldError;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoBanner(
          icon: Icons.lock_outline_rounded,
          message: context.tr(
            "Only your child's driver and NovaSys admins "
            'can see this.',
          ),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Allergies'),
          optional: true,
          controller: data.allergies,
          hint: context.tr('For example peanuts, penicillin'),
          maxLines: 2,
          errorText: fieldError('allergies'),
          onChanged: (_) => clearFieldError('allergies'),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Medical notes'),
          optional: true,
          controller: data.medicalNotes,
          hint: context.tr('For example asthma, carries an inhaler'),
          maxLines: 3,
          errorText: fieldError('medicalNotes'),
          onChanged: (_) => clearFieldError('medicalNotes'),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Emergency contact name'),
          optional: true,
          controller: data.emergencyName,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          errorText: fieldError('emergencyContactName'),
          onChanged: (_) => clearFieldError('emergencyContactName'),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Emergency contact phone'),
          optional: true,
          controller: data.emergencyPhone,
          keyboardType: TextInputType.phone,
          validator: (value) => Validators.phone(value, optional: true),
          errorText: fieldError('emergencyContactPhone'),
          onChanged: (_) => clearFieldError('emergencyContactPhone'),
        ),
      ],
    );
  }
}

/// Step 3 of "Add a child": the adults allowed to receive the child at
/// the afternoon drop-off. It can be left empty and filled in later.
class ChildPeopleStep extends StatelessWidget {
  const ChildPeopleStep({
    super.key,
    required this.data,
    required this.onChanged,
  });

  final ChildFormData data;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('Who can pick up your child?'),
          style: theme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          context.tr(
            'At the afternoon drop-off the driver sees this list and '
            'records who received your child. You can skip this and add '
            'people later.',
          ),
          style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < data.pickupPeople.length; i++)
          PickupPersonTile(
            name: data.pickupPeople[i].name,
            relation: data.pickupPeople[i].relation,
            phone: data.pickupPeople[i].phone,
            onRemove: () {
              data.pickupPeople.removeAt(i);
              onChanged();
            },
          ),
        AddPersonButton(
          onTap: () => showPickupPersonSheet(
            context,
            onSubmit: (person) async {
              data.pickupPeople.add(person);
              onChanged();
              return null;
            },
          ),
        ),
      ],
    );
  }
}
