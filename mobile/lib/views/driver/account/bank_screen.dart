import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/utils/validators.dart';
import '../../../models/driver_profile.dart';
import '../../common/app_text_field.dart';
import '../../common/app_top_bar.dart';
import '../../common/dialogs.dart';
import '../../common/status_chip.dart';
import '../setup/form_frame.dart';

/// Account > Payout bank: the account NovaSys pays the driver into.
class BankScreen extends StatefulWidget {
  const BankScreen({super.key});

  @override
  State<BankScreen> createState() => _BankScreenState();
}

class _BankScreenState extends State<BankScreen> with ServerErrors<BankScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _bank;
  late final TextEditingController _account;

  @override
  void initState() {
    super.initState();
    final profile = context.read<DriverProfileController>().profile;
    _bank = TextEditingController(text: profile?.bankName ?? '');
    _account = TextEditingController(text: profile?.bankAccountNo ?? '');
  }

  @override
  void dispose() {
    _bank.dispose();
    _account.dispose();
    super.dispose();
  }

  static String? _checkAccount(String? value) {
    final digits = (value ?? '').trim();
    if (digits.isEmpty) return 'Enter the account number';
    if (digits.length < 6) return 'The account number looks too short';
    return null;
  }

  Future<void> _save() async {
    clearServerErrors();
    if (!(_form.currentState?.validate() ?? false)) return;
    final result = await context.read<DriverProfileController>().saveProfile(
      DriverProfileInput(bankName: _bank.text, bankAccountNo: _account.text),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
    } else if (result.ok) {
      showSuccessSnack(context, context.tr('Bank account saved'));
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<DriverProfileController>().busy;
    return AppPage(
      title: context.tr('Payout bank'),
      body: Form(
        key: _form,
        child: FormFrame(
          submitLabel: context.tr('Save'),
          onSubmit: _save,
          busy: busy,
          error: formError,
          children: [
            InfoBanner(
              tone: StatusTone.info,
              icon: Icons.account_balance_outlined,
              message: context.tr(
                'NovaSys pays your monthly payout into this account. '
                'Check the number carefully.',
              ),
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Bank'),
              controller: _bank,
              hint: 'Bank of Ceylon',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (value) =>
                  Validators.required(value, 'Enter the name of the bank'),
              errorText: fieldError('bankName'),
              onChanged: (_) => clearFieldError('bankName'),
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Account number'),
              controller: _account,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(20),
              ],
              validator: _checkAccount,
              errorText: fieldError('bankAccountNo'),
              onChanged: (_) => clearFieldError('bankAccountNo'),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
    );
  }
}
