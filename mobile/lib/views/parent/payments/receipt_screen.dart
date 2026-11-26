import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/payments_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/billing.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'invoice_card.dart';

/// The receipt of one successful payment.
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key, required this.paymentId});

  final int paymentId;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen>
    with LoadOnStart<ReceiptScreen> {
  @override
  void onStart() => _load();

  Future<void> _load() =>
      context.read<PaymentsController>().loadReceipt(widget.paymentId);

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PaymentsController>();
    final receipt = controller.receipt;
    final error = controller.receiptError;
    final Widget body;
    if (receipt != null && !controller.receiptLoading) {
      body = _ReceiptBody(receipt: receipt);
    } else if (error != null) {
      body = ScrollableFill(
        child: ErrorState(error: error, onRetry: _load),
      );
    } else {
      body = const SkeletonList(count: 2, lines: 3, avatar: false);
    }
    return AppPage(
      title: context.tr('Receipt'),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: DemoBadge(label: context.tr('Demo mode')),
        ),
      ],
      body: body,
    );
  }
}

class _ReceiptBody extends StatelessWidget {
  const _ReceiptBody({required this.receipt});

  final Receipt receipt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('NovaSys', style: theme.titleLarge)),
                  StatusChip(
                    label: context.tr('Paid'),
                    tone: StatusTone.success,
                    icon: Icons.check_rounded,
                  ),
                ],
              ),
              Text(
                context.tr('Smart school transport'),
                style: theme.bodySmall,
              ),
              const SizedBox(height: 14),
              Text(context.tr('Amount paid'), style: theme.bodySmall),
              Text(
                Fmt.money(receipt.amount),
                style: theme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Divider(height: 28, color: palette.border),
              DetailRow(
                label: context.tr('Receipt no.'),
                value: receipt.receiptNo ?? '—',
                bold: true,
              ),
              DetailRow(
                label: context.tr('Paid'),
                value: Fmt.dateTime(receipt.paidAt),
              ),
              DetailRow(
                label: context.tr('Method'),
                value: context.tr(Labels.paymentMethod(receipt.method)),
              ),
              if (receipt.methodDetail != null)
                DetailRow(
                  label: context.tr('Paid with'),
                  value: receipt.methodDetail!,
                ),
              DetailRow(
                label: context.tr('Invoice'),
                value: receipt.invoiceNo ?? '—',
              ),
              DetailRow(
                label: context.tr('Month'),
                value: Fmt.month(receipt.billingMonth),
              ),
              DetailRow(
                label: context.tr('Paid by'),
                value: [
                  receipt.parentName,
                  receipt.parentPhone,
                ].whereType<String>().join(' · '),
              ),
              if (receipt.lines.isNotEmpty) ...[
                Divider(height: 28, color: palette.border),
                InvoiceLines(lines: receipt.lines),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        InfoBanner(
          tone: StatusTone.warning,
          icon: Icons.science_outlined,
          message: context.tr(
            'This receipt comes from a simulated payment. '
            'No money was moved.',
          ),
        ),
      ],
    );
  }
}
