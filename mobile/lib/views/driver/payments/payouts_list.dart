import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/earnings.dart';
import '../../common/app_card.dart';
import '../../common/status_chip.dart';

/// "••4417": the last four characters of an account number. The server
/// masks the number in a payout; the driver's own profile has it in full.
String maskedAccount(String? accountNo) {
  final text = (accountNo ?? '').trim();
  if (text.isEmpty) return '';
  return '••${text.length <= 4 ? text : text.substring(text.length - 4)}';
}

/// The "My payouts" half of Payments: what was collected this month, the
/// NovaSys fee, what the driver receives, the bank account and the
/// payouts already made.
class PayoutsList extends StatelessWidget {
  const PayoutsList({super.key, required this.earnings});

  final Earnings earnings;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // Payouts of other months; this month's one is in the card on top.
    final past = [
      for (final payout in earnings.payouts)
        if (payout.payoutMonth != earnings.month) payout,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        _MonthCard(earnings: earnings),
        const SizedBox(height: 12),
        const _BankCard(),
        const SizedBox(height: 18),
        SectionHeader(title: context.tr('Past payouts')),
        const SizedBox(height: 8),
        if (past.isEmpty)
          Text(
            context.tr(
              'No payouts yet. A payout is made after parents have paid '
              'for a month.',
            ),
            style: TextStyle(color: palette.textSecondary),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final payout in past) ...[
                  if (payout != past.first)
                    Divider(height: 1, indent: 14, color: palette.border),
                  _PayoutRow(payout: payout),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// The deep-teal card: this month's money, line by line.
class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.earnings});

  final Earnings earnings;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final payout = earnings.payoutOfMonth;
    final faded = palette.onHero.withValues(alpha: 0.8);
    final percent = ((earnings.commissionRate ?? 0) * 100).round();
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('Payout for {month}', {
                    'month': Fmt.month(earnings.month),
                  }),
                  style: TextStyle(color: faded, fontWeight: FontWeight.w600),
                ),
              ),
              StatusChip(
                label: payout == null
                    ? context.tr('Not paid out yet')
                    : context.tr(Labels.payoutStatus(payout.status)),
                tone: payout == null
                    ? StatusTone.neutral
                    : payout.isPaid
                    ? StatusTone.success
                    : StatusTone.warning,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            Fmt.money(payout?.netAmount ?? earnings.netPayout),
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: palette.onHero.withValues(alpha: 0.2)),
          const SizedBox(height: 10),
          _Line(
            label: context.tr('Paid by parents ({n})', {
              'n': earnings.paidCount,
            }),
            value: Fmt.amount(earnings.collected),
          ),
          _Line(
            label: context.tr('NovaSys service fee {percent}%', {
              'percent': percent,
            }),
            value: '− ${Fmt.amount(earnings.commission)}',
          ),
          _Line(
            label: context.tr('Still unpaid ({n}) · paid out later', {
              'n': earnings.unpaidCount,
            }),
            value: Fmt.amount(earnings.outstanding),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final onHero = context.palette.onHero;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: onHero.withValues(alpha: 0.85)),
            ),
          ),
          const SizedBox(width: 12),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// The account the payouts go to, with a way to change it.
class _BankCard extends StatelessWidget {
  const _BankCard();

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<DriverProfileController>().profile;
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final bank = (profile?.bankName ?? '').trim();
    final hasBank = bank.isNotEmpty;
    return AppCard(
      borderColor: hasBank ? null : palette.warning,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: hasBank ? palette.soft : palette.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.account_balance_outlined,
              size: 22,
              color: hasBank ? palette.onSoft : palette.warning,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasBank
                      ? '$bank ${maskedAccount(profile?.bankAccountNo)}'
                      : context.tr('No bank account yet'),
                  style: theme.titleSmall,
                ),
                Text(
                  hasBank
                      ? context.tr('Your payouts are sent to this account')
                      : context.tr('Add it so NovaSys can pay you'),
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed(Routes.driverBank),
            child: Text(hasBank ? context.tr('Change') : context.tr('Add')),
          ),
        ],
      ),
    );
  }
}

/// One payout of an earlier month.
class _PayoutRow extends StatelessWidget {
  const _PayoutRow({required this.payout});

  final Payout payout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final paidAt = payout.paidAt;
    final account = [
      if ((payout.bankName ?? '').isNotEmpty) payout.bankName!,
      if ((payout.bankAccountNo ?? '').isNotEmpty)
        maskedAccount(payout.bankAccountNo),
    ].join(' ');
    final received = paidAt == null
        ? context.tr('Not sent yet')
        : context.tr('Received {date}', {
            'date': Fmt.dayMonth(ColomboTime.dayOf(paidAt)),
          });
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Fmt.month(payout.payoutMonth), style: theme.titleSmall),
                  Text(
                    [received, if (account.isNotEmpty) account].join(' · '),
                    style: theme.bodySmall,
                  ),
                  if ((payout.reference ?? '').isNotEmpty)
                    Text(payout.reference!, style: theme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(Fmt.amount(payout.netAmount), style: theme.titleSmall),
                const SizedBox(height: 4),
                StatusChip(
                  label: context.tr(Labels.payoutStatus(payout.status)),
                  tone: payout.isPaid ? StatusTone.success : StatusTone.warning,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
