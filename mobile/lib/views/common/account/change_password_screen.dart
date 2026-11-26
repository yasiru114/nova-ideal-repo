import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/utils/validators.dart';
import '../app_text_field.dart';
import '../app_top_bar.dart';
import '../buttons.dart';
import '../dialogs.dart';
import '../error_text.dart';
import '../status_chip.dart';

/// Change the password: the current one, then the new one twice.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen>
    with ServerErrors<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    clearServerErrors();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final navigator = Navigator.of(context);
    final result = await context.read<AuthController>().changePassword(
      currentPassword: _current.text,
      newPassword: _next.text,
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
      return;
    }
    if (!result.ok) return;
    showSuccessSnack(context, context.tr('Password changed'));
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthController>().busy;
    return AppPage(
      title: context.tr('Change password'),
      bottomBar: PrimaryButton(
        label: context.tr('Change password'),
        busy: busy,
        onPressed: _save,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            AppTextField(
              label: context.tr('Current password'),
              controller: _current,
              obscure: true,
              autofillHints: const [AutofillHints.password],
              validator: (value) =>
                  Validators.required(value, 'Enter your current password'),
              errorText: fieldError('currentPassword'),
              onChanged: (_) => clearFieldError('currentPassword'),
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: context.tr('New password'),
              controller: _next,
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              helper: context.tr(
                '8 to 72 characters, with at least one '
                'letter and one number.',
              ),
              validator: Validators.password,
              errorText: fieldError('newPassword'),
              onChanged: (_) => clearFieldError('newPassword'),
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: context.tr('New password again'),
              controller: _again,
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              validator: (value) =>
                  Validators.confirmPassword(value, _next.text),
            ),
            const SizedBox(height: 12),
            InfoBanner(
              tone: StatusTone.neutral,
              icon: Icons.devices_other_outlined,
              message: context.tr(
                'Changing your password signs you out on every '
                'other phone and browser. You stay signed in here.',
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
      ),
    );
  }
}
