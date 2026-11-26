import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';

/// What the checkout shows between "Pay" and the result: a spinner, the
/// amount and how it is being paid.
class PaymentProcessingView extends StatelessWidget {
  const PaymentProcessingView({
    super.key,
    required this.amount,
    required this.paidWith,
  });

  /// Already formatted: "LKR 10,560.00".
  final String amount;

  /// "Debit / credit card", "Sampath Bank" ...
  final String paidWith;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: CircularProgressIndicator(
                  strokeWidth: 5,
                  color: palette.primary,
                  backgroundColor: palette.soft,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                context.tr('Processing payment'),
                textAlign: TextAlign.center,
                style: theme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('{amount} · {method}', {
                  'amount': amount,
                  'method': paidWith,
                }),
                textAlign: TextAlign.center,
                style: theme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('Please keep this screen open.'),
                textAlign: TextAlign.center,
                style: theme.bodyLarge?.copyWith(color: palette.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
