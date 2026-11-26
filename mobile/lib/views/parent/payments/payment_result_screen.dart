import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/billing.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';

/// What happened to the payment that was just made: confirmed, with the
/// receipt number, or failed, with the reason and "Try again".
class PaymentResultScreen extends StatelessWidget {
  const PaymentResultScreen({super.key, required this.args});

  final PaymentResultArgs args;

  @override
  Widget build(BuildContext context) {
    final payment = args.payment;
    return AppPage(
      title: context.tr('Payments'),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: DemoBadge(label: context.tr('Demo mode')),
        ),
      ],
      bottomBar: payment.succeeded
          ? _ConfirmedButtons(payment: payment)
          : _FailedButtons(invoiceId: args.invoiceId),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
        children: payment.succeeded
            ? _confirmed(context, payment)
            : _failed(context, payment),
      ),
    );
  }

  List<Widget> _confirmed(BuildContext context, Payment payment) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return [
      _ResultIcon(
        icon: Icons.check_rounded,
        color: palette.success,
        background: palette.successSoft,
      ),
      const SizedBox(height: 18),
      Text(
        context.tr('Payment confirmed'),
        textAlign: TextAlign.center,
        style: theme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(
        context.tr(
          'Your receipt is saved in the payment history. Payment '
          'reminders have stopped.',
        ),
        textAlign: TextAlign.center,
        style: theme.bodyLarge?.copyWith(color: palette.textSecondary),
      ),
      const SizedBox(height: 18),
      AppCard(
        child: Column(
          children: [
            DetailRow(
              label: context.tr('Receipt no.'),
              value: payment.receiptNo ?? '—',
              bold: true,
            ),
            DetailRow(
              label: context.tr('Paid'),
              value: Fmt.dateTime(payment.createdAt),
            ),
            DetailRow(
              label: context.tr('Amount'),
              value: Fmt.money(payment.amount),
              bold: true,
            ),
            DetailRow(
              label: context.tr('Method'),
              value: context.tr(Labels.paymentMethod(payment.method)),
            ),
            if (payment.methodDetail != null)
              DetailRow(
                label: context.tr('Paid with'),
                value: payment.methodDetail!,
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _failed(BuildContext context, Payment payment) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return [
      _ResultIcon(
        icon: Icons.close_rounded,
        color: palette.danger,
        background: palette.dangerSoft,
      ),
      const SizedBox(height: 18),
      Text(
        context.tr('Payment failed'),
        textAlign: TextAlign.center,
        style: theme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(
        // The reason comes from the server ("Your bank declined ...").
        payment.failureReason ??
            context.tr('The payment did not go through. No money was taken.'),
        textAlign: TextAlign.center,
        style: theme.bodyLarge?.copyWith(color: palette.textSecondary),
      ),
      const SizedBox(height: 18),
      AppCard(
        child: Column(
          children: [
            DetailRow(
              label: context.tr('Amount'),
              value: Fmt.money(payment.amount),
              bold: true,
            ),
            DetailRow(
              label: context.tr('Method'),
              value: context.tr(Labels.paymentMethod(payment.method)),
            ),
            if (payment.methodDetail != null)
              DetailRow(
                label: context.tr('Tried with'),
                value: payment.methodDetail!,
              ),
            DetailRow(
              label: context.tr('Invoice'),
              value: payment.invoiceNo ?? '—',
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      InfoBanner(
        tone: StatusTone.neutral,
        message: context.tr(
          'Your invoice is still open. You can try again '
          'with the same or another payment method.',
        ),
      ),
    ];
  }
}

class _ResultIcon extends StatelessWidget {
  const _ResultIcon({
    required this.icon,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Icon(icon, size: 38, color: color),
      ),
    );
  }
}

class _ConfirmedButtons extends StatelessWidget {
  const _ConfirmedButtons({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(
          label: context.tr('Done'),
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 10),
        SecondaryButton(
          label: context.tr('View receipt'),
          icon: Icons.receipt_long_outlined,
          onPressed: () =>
              Navigator.of(context)
                  .pushReplacementNamed(Routes.receipt, arguments: payment.id),
        ),
      ],
    );
  }
}

class _FailedButtons extends StatelessWidget {
  const _FailedButtons({required this.invoiceId});

  final int invoiceId;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(
          label: context.tr('Try again'),
          icon: Icons.refresh_rounded,
          onPressed: () =>
              Navigator.of(context)
                  .pushReplacementNamed(Routes.checkout, arguments: invoiceId),
        ),
        const SizedBox(height: 10),
        SecondaryButton(
          label: context.tr('Back to payments'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
