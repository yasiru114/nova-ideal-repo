import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/checkout_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/card_rules.dart';
import '../../../models/payment_options.dart';
import '../../common/app_text_field.dart';
import '../../common/status_chip.dart';
import 'card_input_formatters.dart';
import 'card_preview.dart';
import 'checkout_fields.dart';

/// The demo card form: number, expiry date, security code and name, with
/// the server's test cards one tap away.
class CardForm extends StatelessWidget {
  const CardForm({
    super.key,
    required this.fields,
    required this.errors,
    required this.onEdited,
    required this.testCards,
    required this.onUseTestCard,
  });

  final CheckoutFields fields;

  /// The problem of each field, by [CheckoutField].
  final Map<String, String> errors;

  /// Called with the [CheckoutField] the parent is typing in.
  final ValueChanged<String> onEdited;
  final List<TestCard> testCards;
  final ValueChanged<TestCard> onUseTestCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final expiry = AppTextField(
      label: context.tr('Expiry date'),
      controller: fields.expiry,
      hint: 'MM/YY',
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: const [ExpiryFormatter()],
      errorText: errors[CheckoutField.expiry],
      onChanged: (_) => onEdited(CheckoutField.expiry),
    );
    final securityCode = AppTextField(
      label: context.tr('Security code'),
      controller: fields.securityCode,
      hint: '123',
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(CardRules.securityCodeLength),
      ],
      errorText: errors[CheckoutField.securityCode],
      onChanged: (_) => onEdited(CheckoutField.securityCode),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardPreview(
          number: fields.cardNumber,
          expiry: fields.expiry,
          holder: fields.holder,
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: context.tr('Card number'),
          controller: fields.cardNumber,
          hint: '0000 0000 0000 0000',
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: const [CardNumberFormatter()],
          prefixIcon: Icons.credit_card_rounded,
          suffix: _BrandMark(number: fields.cardNumber),
          errorText: errors[CheckoutField.cardNumber],
          onChanged: (_) => onEdited(CheckoutField.cardNumber),
        ),
        const SizedBox(height: 12),
        _SideBySide(first: expiry, second: securityCode),
        const SizedBox(height: 12),
        AppTextField(
          label: context.tr('Name on card'),
          controller: fields.holder,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          errorText: errors[CheckoutField.holder],
          onChanged: (_) => onEdited(CheckoutField.holder),
        ),
        if (testCards.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(context.tr('Test cards'), style: theme.titleSmall),
          const SizedBox(height: 2),
          Text(
            context.tr('Tap one to fill in the form.'),
            style: theme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final card in testCards)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _TestCardTile(
                card: card,
                onTap: () => onUseTestCard(card),
              ),
            ),
        ],
        const SizedBox(height: 4),
        InfoBanner(
          icon: Icons.lock_outline_rounded,
          message: context.tr(
            'Your card number stays on this phone. NovaSys receives only '
            'its last 4 digits, and this form is cleared after the payment.',
          ),
        ),
      ],
    );
  }
}

/// Two fields next to each other; on a narrow phone or with large text,
/// where their labels would not fit, one above the other.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) {
        final half = (constraints.maxWidth - 12) / 2;
        if (half < 128 * scale) {
          return Column(children: [first, const SizedBox(height: 12), second]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

/// "Visa" or "Mastercard" at the end of the number field, as soon as the
/// first digits tell which it is.
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.number});

  final TextEditingController number;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: number,
      builder: (context, value, _) {
        final brand = CardRules.brandOf(value.text);
        if (brand == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
            widthFactor: 1,
            child: Text(
              brand.label,
              style: TextStyle(
                color: context.palette.link,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                fontSize: 14,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One of the server's test cards: what it does, its number and "Use".
class _TestCardTile extends StatelessWidget {
  const _TestCardTile({required this.card, required this.onTap});

  final TestCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final colors = toneColors(
      palette,
      card.approves ? StatusTone.success : StatusTone.danger,
    );
    final outcome =
        card.label ??
        (card.approves
            ? context.tr('Payment approved')
            : context.tr('Payment declined'));
    return Semantics(
      button: true,
      label: context.tr('Use the test card {number}: {outcome}', {
        'number': card.number,
        'outcome': outcome,
      }),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: colors.background,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      card.approves ? Icons.check_rounded : Icons.close_rounded,
                      size: 18,
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(outcome, style: theme.titleSmall),
                        Text(card.number, style: theme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.tr('Use'),
                    style: TextStyle(
                      color: palette.link,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
