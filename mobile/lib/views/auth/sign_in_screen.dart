import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/app_settings_controller.dart';
import '../../controllers/auth_controller.dart';
import '../../core/errors/api_exception.dart';
import '../../core/routing/routes.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../common/app_text_field.dart';
import '../common/app_top_bar.dart';
import '../common/buttons.dart';
import '../common/choices.dart';
import '../common/dialogs.dart';
import '../common/error_text.dart';
import '../common/status_chip.dart';
import 'server_settings_sheet.dart';

/// Sign in with a mobile number or email and a password.
///
/// (The designs show an SMS code; the backend signs in with a password,
/// so this screen follows the backend.)
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen>
    with ServerErrors<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    clearServerErrors();
    if (!_form.currentState!.validate()) return;
    final result = await context.read<AuthController>().signIn(
      _identifier.text.trim(),
      _password.text,
    );
    if (!mounted) return;
    // On success the app returns to the first screen by itself, which now
    // shows the signed-in side (see SessionListener in app.dart).
    if (result.error != null) showServerErrors(result.error!);
  }

  void _fill(String identifier, String password) {
    setState(() {
      _identifier.text = identifier;
      _password.text = password;
    });
    clearServerErrors();
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthController>().busy;
    final settings = context.watch<AppSettingsController>();
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Scaffold(
      appBar: AppTopBar(title: context.tr('Sign in')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _form,
          child: AutofillGroup(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(context.tr('Welcome back'), style: theme.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  context.tr('Sign in with your mobile number or email.'),
                  style: theme.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: context.tr('Mobile number or email'),
                  controller: _identifier,
                  hint: '+94 77 123 4567',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  validator: Validators.identifier,
                  errorText: fieldError('identifier'),
                  onChanged: (_) => clearFieldError('identifier'),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: context.tr('Password'),
                  controller: _password,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  validator: (value) =>
                      Validators.required(value, 'Enter your password'),
                  errorText: fieldError('password'),
                  onChanged: (_) => clearFieldError('password'),
                  onSubmitted: (_) => _submit(),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => messageDialog(
                      context,
                      title: context.tr('Forgot your password?'),
                      message: context.tr(
                        'Password reset by SMS is not '
                        'available yet. Contact NovaSys support and an '
                        'administrator will help you get back into your '
                        'account.',
                      ),
                    ),
                    child: Text(context.tr('Forgot your password?')),
                  ),
                ),
                if (formError != null) ...[
                  SignInErrorBanner(error: formError!),
                  const SizedBox(height: 12),
                ],
                PrimaryButton(
                  label: context.tr('Sign in'),
                  busy: busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: 4),
                Center(
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushReplacementNamed(Routes.role),
                    child: Text(
                      context.tr('New to NovaSys? Create an account'),
                    ),
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 8),
                  _DemoAccounts(onPick: _fill),
                ],
                const SizedBox(height: 8),
                const Divider(),
                NavRow(
                  icon: Icons.dns_outlined,
                  title: context.tr('Server settings'),
                  value: settings.baseUrl,
                  onTap: () => showServerSettingsSheet(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Explains a failed sign-in. A disabled account (403) and too many
/// attempts (429) each get their own heading so they are not mistaken for
/// a wrong password.
class SignInErrorBanner extends StatelessWidget {
  const SignInErrorBanner({super.key, required this.error});

  final ApiException error;

  @override
  Widget build(BuildContext context) {
    final (
      String? title,
      StatusTone tone,
      IconData icon,
    ) = switch (error.kind) {
      ApiErrorKind.forbidden => (
        context.tr('This account is disabled'),
        StatusTone.danger,
        Icons.block_rounded,
      ),
      ApiErrorKind.tooManyRequests => (
        context.tr('Too many attempts'),
        StatusTone.warning,
        Icons.timer_outlined,
      ),
      ApiErrorKind.noConnection || ApiErrorKind.timeout => (
        context.errorTitle(error),
        StatusTone.warning,
        Icons.wifi_off_rounded,
      ),
      ApiErrorKind.unauthorized => (
        context.tr('Sign-in failed'),
        StatusTone.danger,
        Icons.error_outline_rounded,
      ),
      _ => (null, StatusTone.danger, Icons.error_outline_rounded),
    };
    return InfoBanner(
      tone: tone,
      icon: icon,
      title: title,
      message: _message(context),
    );
  }

  String _message(BuildContext context) {
    // At sign-in a 401 means wrong details, not an expired session, so
    // the generic "session ended" sentence must not be used.
    if (error.kind == ApiErrorKind.unauthorized &&
        (error.message ?? '').isEmpty) {
      return context.tr('Incorrect mobile number, email or password');
    }
    return context.errorMessage(error);
  }
}

/// Debug builds only: fills the form with a demo account.
class _DemoAccounts extends StatelessWidget {
  const _DemoAccounts({required this.onPick});

  final void Function(String identifier, String password) onPick;

  static const List<(String, String, String)> _accounts = [
    ('Parent', '+94771234567', 'Parent@123'),
    ('Parent, overdue', '+94771234568', 'Parent@123'),
    ('Parent, no driver', '+94771234570', 'Parent@123'),
    ('Driver', '+94712345001', 'Driver@123'),
    ('Driver, in review', '+94712345003', 'Driver@123'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Debug build: demo accounts',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, identifier, password) in _accounts)
              ChoicePill(
                label: label,
                selected: false,
                onTap: () => onPick(identifier, password),
              ),
          ],
        ),
      ],
    );
  }
}
