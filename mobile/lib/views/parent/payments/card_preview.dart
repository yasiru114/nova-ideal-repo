import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/card_rules.dart';

/// A picture of the card that fills in while the form is typed. Only the
/// last four digits are drawn, the same four that are sent.
class CardPreview extends StatelessWidget {
  const CardPreview({
    super.key,
    required this.number,
    required this.expiry,
    required this.holder,
  });

  final TextEditingController number;
  final TextEditingController expiry;
  final TextEditingController holder;

  @override
  Widget build(BuildContext context) {
    // The picture repeats what the fields say, so a screen reader skips it.
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: ListenableBuilder(
          listenable: Listenable.merge([number, expiry, holder]),
          builder: (context, _) => _card(context),
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final digits = CardRules.digitsOf(number.text);
    final brand = CardRules.brandOf(digits);
    final complete = digits.length == CardRules.numberLength;
    final ending = complete ? CardRules.last4(digits) : '••••';
    final name = holder.text.trim();
    const faint = Color(0xB3FFFFFF);
    const caption = TextStyle(
      color: faint,
      fontSize: 10,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
    );
    const value = TextStyle(
      color: Colors.white,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.deepTeal, AppColors.primaryTeal],
        ),
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.contactless_rounded, color: faint, size: 26),
              const Spacer(),
              Text(
                brand?.label ?? context.tr('Card'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '••••  ••••  ••••  $ending',
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 21,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Name on card').toUpperCase(),
                      style: caption,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name.isEmpty ? '—' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: value,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('Expires').toUpperCase(), style: caption),
                  const SizedBox(height: 2),
                  Text(
                    expiry.text.isEmpty ? 'MM/YY' : expiry.text,
                    style: value,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
