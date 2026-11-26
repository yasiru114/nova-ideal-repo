import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/earnings.dart';
import '../../../models/enums.dart';
import '../../common/app_card.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';

/// The "Students" half of Payments: how many fees are paid, due and
/// overdue, then one row per student.
class StudentFeesList extends StatelessWidget {
  const StudentFeesList({
    super.key,
    required this.earnings,
    required this.today,
  });

  final Earnings earnings;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final lines = earnings.lines;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Count(
                  value: earnings.paidCount,
                  label: context.tr('Paid'),
                  tone: StatusTone.success,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Count(
                  value: earnings.dueCount,
                  label: context.tr('Due'),
                  tone: StatusTone.warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Count(
                  value: earnings.overdueCount,
                  label: context.tr('Overdue'),
                  tone: StatusTone.danger,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (lines.isEmpty)
          AppCard(
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 36,
                  color: palette.textSecondary,
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('No fees for this month'),
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    'Fees appear here once your students are invoiced '
                    'for the month.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.textSecondary),
                ),
              ],
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final line in lines) ...[
                  if (line != lines.first)
                    Divider(height: 1, indent: 68, color: palette.border),
                  _FeeRow(line: line, today: today),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        InfoBanner(
          tone: StatusTone.neutral,
          icon: Icons.info_outline_rounded,
          message: context.tr(
            'Parents pay NovaSys in the app. NovaSys reminds them before '
            'and after the due date; you do not have to collect anything.',
          ),
        ),
      ],
    );
  }
}

/// One of the three numbers on top.
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.tone});

  final int value;
  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = toneColors(palette, tone);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      semanticLabel: '$label: $value',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.1,
              color: value == 0 ? palette.text : colors.foreground,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// One student's fee for the month and whether it has been paid.
class _FeeRow extends StatelessWidget {
  const _FeeRow({required this.line, required this.today});

  final EarningLine line;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final (String label, StatusTone tone) = _state(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            InitialsAvatar(name: line.studentName, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.studentName ?? '', style: theme.titleSmall),
                  Text(
                    [
                      Fmt.moneyShort(line.amount),
                      if ((line.parentName ?? '').isNotEmpty) line.parentName!,
                    ].join(' · '),
                    style: theme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(label: label, tone: tone),
          ],
        ),
      ),
    );
  }

  (String, StatusTone) _state(BuildContext context) {
    final due = line.dueDate;
    switch (line.status) {
      case InvoiceStatus.paid:
        return (context.tr('Paid'), StatusTone.success);
      case InvoiceStatus.overdue:
        final days = due == null ? 0 : today.differenceInDays(due);
        return (
          days > 1
              ? context.tr('Overdue {n} days', {'n': days})
              : context.tr('Overdue'),
          StatusTone.danger,
        );
      case InvoiceStatus.unpaid:
        return (
          due == null
              ? context.tr('Due')
              : context.tr('Due {date}', {'date': Fmt.dayMonth(due)}),
          StatusTone.warning,
        );
      case InvoiceStatus.cancelled:
        return (context.tr('Cancelled'), StatusTone.neutral);
      case null:
        return (context.tr('Unknown'), StatusTone.neutral);
    }
  }
}
