import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/billing.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import 'due_text.dart';

/// The rows of an invoice or a receipt: one child per line.
class InvoiceLines extends StatelessWidget {
  const InvoiceLines({super.key, required this.lines});

  final List<InvoiceLine> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    line.description ?? line.studentName ?? '',
                    style: theme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  Fmt.amount(line.amount),
                  style: theme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// An invoice that still has to be paid, with its lines and the Pay button.
class InvoiceCard extends StatelessWidget {
  const InvoiceCard({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final today = ColomboTime.today();
    final late = invoice.isOverdue || isPastDue(invoice.dueDate, today);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr('Invoice {number}', {
                  'number': invoice.invoiceNo ?? '—',
                }),
                style: theme.bodySmall,
              ),
              if (invoice.dueDate != null)
                StatusChip(
                  label: context.tr('Due {date} · {when}', {
                    'date': Fmt.dayMonth(invoice.dueDate),
                    'when': dueText(context, invoice.dueDate, today),
                  }),
                  tone: late ? StatusTone.danger : StatusTone.warning,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('{month} total', {
              'month': Fmt.month(invoice.billingMonth),
            }),
            style: theme.bodySmall,
          ),
          Text(
            Fmt.money(invoice.amount),
            style: theme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (invoice.lines.isNotEmpty) ...[
            Divider(height: 24, color: palette.border),
            InvoiceLines(lines: invoice.lines),
          ],
          const SizedBox(height: 12),
          PrimaryButton(
            label: context.tr('Pay {amount}', {
              'amount': Fmt.moneyShort(invoice.amount),
            }),
            tone: ButtonTone.accent,
            onPressed: () =>
                Navigator.of(context)
                    .pushNamed(Routes.checkout, arguments: invoice.id),
          ),
        ],
      ),
    );
  }
}
