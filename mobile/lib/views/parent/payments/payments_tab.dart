import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/payments_controller.dart';
import '../../../controllers/rules_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/billing.dart';
import '../../common/app_card.dart';
import '../../common/async_body.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'invoice_card.dart';

/// The Payments tab: what is due, the Pay button and the payment history.
class PaymentsTab extends StatelessWidget {
  const PaymentsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PaymentsController>();
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Payments'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                DemoBadge(label: context.tr('Demo mode')),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              loading: controller.loading,
              loaded: controller.loaded,
              error: controller.error,
              onRetry: context.read<PaymentsController>().load,
              isEmpty:
                  controller.invoices.isEmpty && controller.payments.isEmpty,
              empty: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: context.tr('No invoices yet'),
                message: context.tr(
                  'Your first invoice appears here at the '
                  'start of the month after your child gets a driver.',
                ),
              ),
              builder: (context) => _PaymentsList(controller: controller),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentsList extends StatelessWidget {
  const _PaymentsList({required this.controller});

  final PaymentsController controller;

  @override
  Widget build(BuildContext context) {
    final payable = controller.payable;
    final dueDay = context.watch<RulesController>().rules.paymentDueDay;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (payable.isEmpty)
          const _AllPaidCard()
        else
          for (final invoice in payable) ...[
            InvoiceCard(invoice: invoice),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 4),
        InfoBanner(
          tone: StatusTone.neutral,
          icon: Icons.notifications_none_rounded,
          message: context.tr(
            'Invoices are due on day {day} of the month. '
            'We remind you before the due date and stop once you pay.',
            {'day': dueDay},
          ),
        ),
        const SizedBox(height: 18),
        SectionHeader(title: context.tr('Payment history')),
        const SizedBox(height: 8),
        if (controller.payments.isEmpty)
          Text(
            context.tr('No payments yet.'),
            style: TextStyle(color: context.palette.textSecondary),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final payment in controller.payments)
                  _PaymentRow(payment: payment),
              ],
            ),
          ),
      ],
    );
  }
}

class _AllPaidCard extends StatelessWidget {
  const _AllPaidCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.successSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, color: palette.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('You are all paid up'),
                  style: theme.titleMedium,
                ),
                Text(
                  context.tr('Nothing is due right now.'),
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One payment attempt. A successful one opens its receipt.
class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final ok = payment.succeeded;
    final when = payment.createdAt == null
        ? ''
        : Fmt.dayMonth(ColomboTime.dayOf(payment.createdAt!));
    // "Card ending 4242" or the bank or wallet; older payments only know
    // the kind of method.
    final method =
        payment.methodDetail ??
        context.tr(Labels.paymentMethodShort(payment.method));
    return InkWell(
      onTap: ok
          ? () =>
                Navigator.of(context)
                    .pushNamed(Routes.receipt, arguments: payment.id)
          : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ok ? palette.successSoft : palette.dangerSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  ok ? Icons.check_rounded : Icons.close_rounded,
                  size: 20,
                  color: ok ? palette.success : palette.danger,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Fmt.month(payment.billingMonth),
                      style: theme.titleSmall,
                    ),
                    Text(
                      ok
                          ? context.tr('Paid {date} · {method}', {
                              'date': when,
                              'method': method,
                            })
                          : context.tr('Failed {date} · {method}', {
                              'date': when,
                              'method': method,
                            }),
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(Fmt.amount(payment.amount), style: theme.titleSmall),
                  Text(
                    ok ? context.tr('Receipt') : context.tr('Not charged'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: ok ? palette.link : palette.danger,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
