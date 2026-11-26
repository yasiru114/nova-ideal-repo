import 'package:material_ui/material_ui.dart';

import '../../../controllers/checkout_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/billing.dart';
import '../../../models/enums.dart';
import '../../../models/payment_options.dart';
import '../../common/app_card.dart';
import '../../common/choices.dart';
import '../../common/error_text.dart';
import '../../common/status_chip.dart';
import 'card_form.dart';
import 'checkout_fields.dart';
import 'provider_forms.dart';

/// The body of the checkout: what is being paid, the ways of paying the
/// server offers, and the demo form of the chosen one.
class CheckoutForm extends StatelessWidget {
  const CheckoutForm({
    super.key,
    required this.invoice,
    required this.checkout,
    required this.fields,
  });

  final Invoice invoice;
  final CheckoutController checkout;
  final CheckoutFields fields;

  static const _icons = {
    PaymentMethod.card: Icons.credit_card_rounded,
    PaymentMethod.onlineBanking: Icons.account_balance_rounded,
    PaymentMethod.mobileWallet: Icons.phone_iphone_rounded,
  };

  void _useTestCard(TestCard card) {
    fields.fill(checkout.entryFor(card, holder: invoice.parentName));
    checkout.clearErrors();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final options = checkout.options;
    final failure = checkout.failure;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _Summary(invoice: invoice),
        if (options != null && options.demo) ...[
          const SizedBox(height: 12),
          InfoBanner(
            tone: StatusTone.warning,
            icon: Icons.science_outlined,
            // The server's own words: "Demo mode: no real payment ...".
            message:
                options.notice ??
                context.tr('Demo mode: no real payment is taken.'),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          context.tr('How would you like to pay?'),
          style: theme.titleMedium,
        ),
        const SizedBox(height: 8),
        for (final option in checkout.methods) ...[
          OptionTile(
            title:
                option.label ??
                context.tr(Labels.paymentMethod(option.method)),
            subtitle: option.description,
            leading: Icon(_icons[option.method], color: palette.link),
            selected: checkout.method == option.method,
            onTap: () => checkout.chooseMethod(option.method!),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 10),
        // The form changes with the method; the switch is animated so the
        // page does not jump.
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(
              key: ValueKey(checkout.method),
              child: _methodForm(),
            ),
          ),
        ),
        if (failure != null) ...[
          const SizedBox(height: 12),
          InfoBanner(
            tone: StatusTone.danger,
            title: context.errorTitle(failure),
            message: context.errorMessage(failure),
          ),
        ],
      ],
    );
  }

  Widget _methodForm() {
    final providers = checkout.selected?.providers ?? const <String>[];
    switch (checkout.method) {
      case PaymentMethod.card:
        return CardForm(
          fields: fields,
          errors: checkout.fieldErrors,
          onEdited: checkout.clearError,
          testCards: checkout.options?.testCards ?? const [],
          onUseTestCard: _useTestCard,
        );
      case PaymentMethod.onlineBanking:
        return BankForm(
          banks: providers,
          selected: checkout.provider,
          onChoose: checkout.chooseProvider,
          error: checkout.fieldErrors[CheckoutField.provider],
        );
      case PaymentMethod.mobileWallet:
        return WalletForm(
          wallets: providers,
          selected: checkout.provider,
          onChoose: checkout.chooseProvider,
          number: fields.walletNumber,
          errors: checkout.fieldErrors,
          onNumberEdited: () => checkout.clearError(CheckoutField.walletNumber),
        );
      case null:
        return const SizedBox.shrink();
    }
  }
}

/// Who is paid, for which month, and how much.
class _Summary extends StatelessWidget {
  const _Summary({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return AppCard(
      // Side by side; on a narrow phone or with large text, where the
      // amount would squeeze the words, the amount goes underneath.
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('Paying to NovaSys'), style: theme.bodySmall),
                Text(Fmt.month(invoice.billingMonth), style: theme.bodySmall),
              ],
            ),
            Text(Fmt.money(invoice.amount), style: theme.titleLarge),
          ],
        ),
      ),
    );
  }
}
