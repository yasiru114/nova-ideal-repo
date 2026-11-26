import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../models/driver_profile.dart';
import '../../common/app_card.dart';
import '../../common/app_text_field.dart';
import 'form_frame.dart';

/// "Your vehicle": number plate, model, year, student seats and two
/// switches. Saved with `PUT /api/driver/vehicle`.
class VehicleForm extends StatefulWidget {
  const VehicleForm({
    super.key,
    required this.submitLabel,
    required this.onSaved,
    this.onBack,
  });

  final String submitLabel;

  /// Called after the vehicle was saved.
  final VoidCallback onSaved;
  final VoidCallback? onBack;

  @override
  State<VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<VehicleForm>
    with ServerErrors<VehicleForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _plate;
  late final TextEditingController _model;
  late final TextEditingController _year;
  late final TextEditingController _seats;
  bool _airConditioned = false;
  bool _femaleAttendant = false;

  @override
  void initState() {
    super.initState();
    final vehicle = context.read<DriverProfileController>().profile?.vehicle;
    _plate = TextEditingController(text: vehicle?.registrationNo ?? '');
    _model = TextEditingController(text: vehicle?.model ?? '');
    _year = TextEditingController(text: vehicle?.modelYear?.toString() ?? '');
    _seats = TextEditingController(text: vehicle?.capacity?.toString() ?? '');
    _airConditioned = vehicle?.airConditioned ?? false;
    _femaleAttendant = vehicle?.femaleAttendant ?? false;
  }

  @override
  void dispose() {
    _plate.dispose();
    _model.dispose();
    _year.dispose();
    _seats.dispose();
    super.dispose();
  }

  static String? _checkSeats(String? value) {
    final seats = int.tryParse((value ?? '').trim());
    if (seats == null) return 'Enter the number of student seats';
    if (seats < 1 || seats > 60) return 'Enter between 1 and 60 seats';
    return null;
  }

  static String? _checkYear(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final year = int.tryParse(text);
    if (year == null || year < 1980 || year > 2100) {
      return 'Enter the year the vehicle was made, for example 2019';
    }
    return null;
  }

  Future<void> _save() async {
    clearServerErrors();
    if (!(_form.currentState?.validate() ?? false)) return;
    final result = await context.read<DriverProfileController>().saveVehicle(
      VehicleInput(
        registrationNo: _plate.text,
        model: _model.text,
        modelYear: int.tryParse(_year.text.trim()),
        capacity: int.tryParse(_seats.text.trim()),
        airConditioned: _airConditioned,
        femaleAttendant: _femaleAttendant,
      ),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
    } else if (result.ok) {
      widget.onSaved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<DriverProfileController>().busy;
    return Form(
      key: _form,
      child: FormFrame(
        submitLabel: widget.submitLabel,
        onSubmit: _save,
        onBack: widget.onBack,
        busy: busy,
        error: formError,
        children: [
          AppTextField(
            label: context.tr('Number plate'),
            controller: _plate,
            hint: 'WP PH-4521',
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            validator: (value) =>
                Validators.required(value, 'Enter the number plate'),
            errorText: fieldError('registrationNo'),
            onChanged: (_) => clearFieldError('registrationNo'),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: context.tr('Model'),
            optional: true,
            controller: _model,
            hint: 'Toyota HiAce',
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            errorText: fieldError('model'),
            onChanged: (_) => clearFieldError('model'),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: context.tr('Year'),
                  optional: true,
                  controller: _year,
                  hint: '2019',
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  validator: _checkYear,
                  errorText: fieldError('modelYear'),
                  onChanged: (_) => clearFieldError('modelYear'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: context.tr('Student seats'),
                  controller: _seats,
                  hint: '14',
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  validator: _checkSeats,
                  errorText: fieldError('capacity'),
                  onChanged: (_) => clearFieldError('capacity'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Count the seats students can use, without your own. '
              'Requests are refused once they are all taken.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _SwitchRow(
                  icon: Icons.ac_unit_rounded,
                  title: context.tr('Air conditioned'),
                  value: _airConditioned,
                  onChanged: (value) =>
                      setState(() => _airConditioned = value),
                ),
                Divider(height: 1, indent: 52, color: context.palette.border),
                _SwitchRow(
                  icon: Icons.woman_rounded,
                  title: context.tr('Female attendant on board'),
                  value: _femaleAttendant,
                  onChanged: (value) =>
                      setState(() => _femaleAttendant = value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      secondary: Icon(icon, size: 22, color: palette.link),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
    );
  }
}
