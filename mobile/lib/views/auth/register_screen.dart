import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../core/routing/routes.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/enums.dart';
import '../../models/user.dart';
import '../common/app_text_field.dart';
import '../common/app_top_bar.dart';
import '../common/buttons.dart';
import '../common/error_text.dart';
import '../common/status_chip.dart';

/// Registration for a parent or a driver. Drivers also give their licence
/// number and NIC, which the administrators check before approving them.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.role});

  final UserRole role;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with ServerErrors<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _licence = TextEditingController();
  final _nic = TextEditingController();
  bool _accepted = false;
  bool _termsMissing = false;

  bool get _isDriver => widget.role == UserRole.driver;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _phone,
      _email,
      _password,
      _confirm,
      _licence,
      _nic,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    clearServerErrors();
    final valid = _form.currentState!.validate();
    setState(() => _termsMissing = !_accepted);
    if (!valid || !_accepted) return;
    final result = await context.read<AuthController>().register(
      RegisterInput(
        role: widget.role,
        fullName: _name.text,
        phone: _phone.text,
        email: _email.text,
        password: _password.text,
        licenseNo: _isDriver ? _licence.text : null,
        nicNo: _isDriver ? _nic.text : null,
      ),
    );
    if (!mounted) return;
    // On success the app returns to the first screen by itself, which now
    // shows the signed-in side (see SessionListener in app.dart).
    if (result.error != null) showServerErrors(result.error!);
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthController>().busy;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return AppPage(
      title: context.tr('Create an account'),
      subtitle: context.tr('Step 2 of 2'),
      bottomBar: PrimaryButton(
        label: context.tr('Create account'),
        busy: busy,
        onPressed: _submit,
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              _isDriver
                  ? context.tr('Register as a driver')
                  : context.tr('Register as a parent'),
              style: theme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              _isDriver
                  ? context.tr(
                      'NovaSys checks every driver before they can '
                      'accept children.',
                    )
                  : context.tr('You can add your children after this step.'),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            AppTextField(
              label: context.tr('Full name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: (value) =>
                  Validators.required(value, 'Enter your full name'),
              errorText: fieldError('fullName'),
              onChanged: (_) => clearFieldError('fullName'),
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Mobile number'),
              controller: _phone,
              hint: '+94 77 123 4567',
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumber],
              validator: Validators.phone,
              errorText: fieldError('phone'),
              onChanged: (_) => clearFieldError('phone'),
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Email'),
              optional: true,
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
              errorText: fieldError('email'),
              onChanged: (_) => clearFieldError('email'),
            ),
            if (_isDriver) ...[
              const SizedBox(height: 14),
              AppTextField(
                label: context.tr('Driving licence number'),
                controller: _licence,
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                validator: (value) => Validators.required(
                  value,
                  'Enter your driving licence number',
                ),
                errorText: fieldError('licenseNo'),
                onChanged: (_) => clearFieldError('licenseNo'),
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: context.tr('NIC number'),
                controller: _nic,
                maxLength: 20,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                validator: (value) =>
                    Validators.required(value, 'Enter your NIC number'),
                errorText: fieldError('nicNo'),
                onChanged: (_) => clearFieldError('nicNo'),
              ),
            ],
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Password'),
              controller: _password,
              obscure: true,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              helper: context.tr(
                '8 to 72 characters, with at least one '
                'letter and one number.',
              ),
              validator: Validators.password,
              errorText: fieldError('password'),
              onChanged: (_) => clearFieldError('password'),
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Confirm password'),
              controller: _confirm,
              obscure: true,
              textInputAction: TextInputAction.done,
              validator: (value) =>
                  Validators.confirmPassword(value, _password.text),
            ),
            const SizedBox(height: 8),
            _TermsCheckbox(
              accepted: _accepted,
              missing: _termsMissing,
              onChanged: (value) => setState(() {
                _accepted = value;
                if (value) _termsMissing = false;
              }),
            ),
            if (formError != null) ...[
              const SizedBox(height: 12),
              InfoBanner(
                tone: StatusTone.danger,
                message: context.errorMessage(formError!),
              ),
            ],
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () =>
                    Navigator.of(context).pushReplacementNamed(Routes.signIn),
                child: Text(context.tr('Already have an account? Sign in')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({
    required this.accepted,
    required this.missing,
    required this.onChanged,
  });

  final bool accepted;
  final bool missing;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: Checkbox(
                value: accepted,
                isError: missing,
                semanticLabel: context.tr(
                  'I agree to the Terms & conditions and Privacy policy',
                ),
                onChanged: (value) => onChanged(value ?? false),
              ),
            ),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(context.tr('I agree to the')),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(Routes.terms),
                    child: Text(context.tr('Terms & conditions')),
                  ),
                  Text(context.tr('and')),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(Routes.privacy),
                    child: Text(context.tr('Privacy policy')),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (missing)
          Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Text(
              context.tr('Please accept the terms to continue'),
              style: TextStyle(color: palette.danger, fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}
