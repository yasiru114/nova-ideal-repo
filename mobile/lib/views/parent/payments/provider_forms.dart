import 'package:material_ui/material_ui.dart';

import '../../../controllers/checkout_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/app_text_field.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';

/// The demo online-banking form: choose one of the server's banks.
class BankForm extends StatelessWidget {
  const BankForm({
    super.key,
    required this.banks,
    required this.selected,
    required this.onChoose,
    this.error,
  });

  final List<String> banks;
  final String? selected;
  final ValueChanged<String> onChoose;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProviderPills(
          title: context.tr('Choose your bank'),
          names: banks,
          selected: selected,
          onChoose: onChoose,
          error: error,
        ),
        const SizedBox(height: 12),
        InfoBanner(
          icon: Icons.account_balance_rounded,
          message: context.tr(
            'In the live service you would sign in on your bank\'s own '
            'page. This demo approves the payment at once.',
          ),
        ),
      ],
    );
  }
}

/// The demo mobile-wallet form: choose one of the server's wallets and
/// give the wallet's mobile number.
class WalletForm extends StatelessWidget {
  const WalletForm({
    super.key,
    required this.wallets,
    required this.selected,
    required this.onChoose,
    required this.number,
    required this.errors,
    required this.onNumberEdited,
  });

  final List<String> wallets;
  final String? selected;
  final ValueChanged<String> onChoose;
  final TextEditingController number;

  /// The problem of each field, by [CheckoutField].
  final Map<String, String> errors;
  final VoidCallback onNumberEdited;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProviderPills(
          title: context.tr('Choose your wallet'),
          names: wallets,
          selected: selected,
          onChoose: onChoose,
          error: errors[CheckoutField.provider],
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Wallet mobile number'),
          controller: number,
          hint: '+94 77 123 4567',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          prefixIcon: Icons.phone_iphone_rounded,
          helper: context.tr(
            'Demo: the number is checked but not sent, and no message '
            'goes to it.',
          ),
          errorText: errors[CheckoutField.walletNumber],
          onChanged: (_) => onNumberEdited(),
        ),
      ],
    );
  }
}

/// The banks or wallets as pills; one can be chosen.
class _ProviderPills extends StatelessWidget {
  const _ProviderPills({
    required this.title,
    required this.names,
    required this.selected,
    required this.onChoose,
    required this.error,
  });

  final String title;
  final List<String> names;
  final String? selected;
  final ValueChanged<String> onChoose;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.labelLarge?.copyWith(color: palette.text),
          ),
        ),
        const SizedBox(height: 8),
        if (names.isEmpty)
          Text(
            context.tr('None is available right now.'),
            style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in names)
                ChoicePill(
                  label: name,
                  selected: name == selected,
                  onTap: () => onChoose(name),
                ),
            ],
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: theme.bodySmall?.copyWith(
                  color: palette.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
