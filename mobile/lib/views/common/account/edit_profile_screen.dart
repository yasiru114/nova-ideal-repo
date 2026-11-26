import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/utils/validators.dart';
import '../../../models/enums.dart';
import '../app_text_field.dart';
import '../app_top_bar.dart';
import '../buttons.dart';
import '../dialogs.dart';
import '../error_text.dart';
import '../status_chip.dart';

/// "Account settings": name, email and (for parents) the home address.
/// The mobile number is the sign-in name and cannot be changed here.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen>
    with ServerErrors<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().user;
    _name = TextEditingController(text: user?.fullName);
    _phone = TextEditingController(text: user?.phone);
    _email = TextEditingController(text: user?.email);
    _address = TextEditingController(text: user?.address);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    clearServerErrors();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final navigator = Navigator.of(context);
    final result = await context.read<AuthController>().updateProfile(
      fullName: _name.text,
      email: _email.text,
      address: _address.text,
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
      return;
    }
    if (!result.ok) return;
    showSuccessSnack(context, context.tr('Saved'));
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final user = auth.user;
    final isParent = user?.role == UserRole.parent;
    return AppPage(
      title: context.tr('Account settings'),
      bottomBar: PrimaryButton(
        label: context.tr('Save'),
        busy: auth.busy,
        onPressed: _save,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            AppTextField(
              label: context.tr('Full name'),
              controller: _name,
              maxLength: 120,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              validator: (value) =>
                  Validators.required(value, 'Enter your full name'),
              errorText: fieldError('fullName'),
              onChanged: (_) => clearFieldError('fullName'),
            ),
            const SizedBox(height: 4),
            AppTextField(
              label: context.tr('Mobile number'),
              controller: _phone,
              enabled: false,
              helper: context.tr(
                'You sign in with this number. Contact '
                'support to change it.',
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: context.tr('Email'),
              optional: true,
              controller: _email,
              maxLength: 160,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
              errorText: fieldError('email'),
              onChanged: (_) => clearFieldError('email'),
            ),
            if (isParent) ...[
              const SizedBox(height: 4),
              AppTextField(
                label: context.tr('Home address'),
                optional: true,
                controller: _address,
                maxLength: 255,
                maxLines: 2,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.fullStreetAddress],
                errorText: fieldError('address'),
                onChanged: (_) => clearFieldError('address'),
              ),
            ],
            if (formError != null) ...[
              const SizedBox(height: 8),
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
