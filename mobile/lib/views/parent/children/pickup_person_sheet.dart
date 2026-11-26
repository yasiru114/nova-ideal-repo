import 'package:material_ui/material_ui.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/text/app_text.dart';
import '../../../core/utils/validators.dart';
import '../../../models/student.dart';
import '../../common/app_text_field.dart';
import '../../common/buttons.dart';
import '../../common/error_text.dart';
import '../../common/status_chip.dart';

/// Opens the "Add a person" form.
///
/// [onSubmit] saves the person and returns the error when that failed, so
/// the sheet can stay open and show the server's message; it closes
/// itself when [onSubmit] returns null.
Future<void> showPickupPersonSheet(
  BuildContext context, {
  required Future<ApiException?> Function(PickupPersonInput person) onSubmit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PickupPersonSheet(onSubmit: onSubmit),
  );
}

class _PickupPersonSheet extends StatefulWidget {
  const _PickupPersonSheet({required this.onSubmit});

  final Future<ApiException?> Function(PickupPersonInput person) onSubmit;

  @override
  State<_PickupPersonSheet> createState() => _PickupPersonSheetState();
}

class _PickupPersonSheetState extends State<_PickupPersonSheet>
    with ServerErrors<_PickupPersonSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _relation = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _relation.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    clearServerErrors();
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final error = await widget.onSubmit(
      PickupPersonInput(
        name: _name.text,
        relation: _relation.text,
        phone: _phone.text,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      showServerErrors(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Add a person'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: context.tr('Name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: (value) =>
                    Validators.required(value, "Enter the person's name"),
                errorText: fieldError('name'),
                onChanged: (_) => clearFieldError('name'),
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: context.tr('Relation'),
                optional: true,
                controller: _relation,
                hint: context.tr('For example grandmother'),
                textInputAction: TextInputAction.next,
                errorText: fieldError('relation'),
                onChanged: (_) => clearFieldError('relation'),
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: context.tr('Mobile number'),
                optional: true,
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                validator: (value) => Validators.phone(value, optional: true),
                errorText: fieldError('phone'),
                onChanged: (_) => clearFieldError('phone'),
                onSubmitted: (_) => _submit(),
              ),
              if (formError != null) ...[
                const SizedBox(height: 12),
                InfoBanner(
                  tone: StatusTone.danger,
                  message: context.errorMessage(formError!),
                ),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: context.tr('Add person'),
                busy: _busy,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
