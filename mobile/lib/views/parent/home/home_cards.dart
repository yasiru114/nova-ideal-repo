import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/payments_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../../models/student.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import '../payments/due_text.dart';

/// Mark absent, Find driver (or My driver) and History for the selected
/// child.
class QuickActions extends StatelessWidget {
  const QuickActions({super.key, required this.child});

  final Student child;

  void _openDriver(BuildContext context) {
    final navigator = Navigator.of(context);
    final driverId = child.assignment?.driverId;
    if (driverId != null) {
      navigator.pushNamed(
        Routes.driverProfile,
        arguments: DriverArgs(driverId: driverId, studentId: child.id),
      );
      return;
    }
    final pending = context.read<RequestsController>().pendingFor(child.id);
    if (pending != null) {
      navigator.pushNamed(Routes.requestStatus, arguments: pending.id);
    } else {
      navigator.pushNamed(Routes.findDriver, arguments: child.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _ActionTile(
            icon: Icons.event_busy_rounded,
            label: context.tr('Mark absent'),
            onTap: () =>
                Navigator.of(context)
                    .pushNamed(Routes.markAbsent, arguments: child.id),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionTile(
            icon: child.hasDriver
                ? Icons.badge_outlined
                : Icons.person_search_rounded,
            label: child.hasDriver
                ? context.tr('My driver')
                : context.tr('Find driver'),
            onTap: () => _openDriver(context),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionTile(
            icon: Icons.calendar_month_rounded,
            label: context.tr('History'),
            onTap: () =>
                Navigator.of(context)
                    .pushNamed(Routes.attendance, arguments: child.id),
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: palette.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: palette.onSoft, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Shown on Home while an invoice is waiting to be paid.
class PaymentDueCard extends StatelessWidget {
  const PaymentDueCard({super.key});

  @override
  Widget build(BuildContext context) {
    final invoice = context.watch<PaymentsController>().currentInvoice;
    if (invoice == null) return const SizedBox.shrink();
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final today = ColomboTime.today();
    final late = invoice.isOverdue || isPastDue(invoice.dueDate, today);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        borderColor: late ? palette.danger : null,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: late ? palette.dangerSoft : palette.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.receipt_long_rounded,
                color: late ? palette.danger : palette.warning,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    late
                        ? context.tr('{month} fee is overdue', {
                            'month': Fmt.month(invoice.billingMonth),
                          })
                        : context.tr('{month} fee due', {
                            'month': Fmt.month(invoice.billingMonth),
                          }),
                    style: theme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${Fmt.moneyShort(invoice.amount)} · '
                    '${dueText(context, invoice.dueDate, today)}',
                    style: theme.bodySmall?.copyWith(
                      color: late ? palette.danger : palette.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PrimaryButton(
              label: context.tr('Pay'),
              expand: false,
              tone: ButtonTone.accent,
              onPressed: () =>
                  Navigator.of(context)
                      .pushNamed(Routes.checkout, arguments: invoice.id),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Questions? Ask the assistant".
class AssistantCard extends StatelessWidget {
  const AssistantCard({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return AppCard(
      onTap: () => Navigator.of(context).pushNamed(Routes.assistant),
      child: Row(
        children: [
          Icon(Icons.chat_bubble_outline_rounded, color: palette.link),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('Questions?'), style: theme.titleSmall),
                Text(context.tr('Ask the assistant'), style: theme.bodySmall),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
        ],
      ),
    );
  }
}

/// Shown instead of the status card while the selected child has no
/// driver: find one, or follow the request that was already sent.
class FindVanCard extends StatelessWidget {
  const FindVanCard({super.key, required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final latest = context.watch<RequestsController>().latestFor(child.id);
    final theme = Theme.of(context).textTheme;
    if (latest != null && latest.isPending) {
      return AppCard(
        onTap: () =>
            Navigator.of(context)
                .pushNamed(Routes.requestStatus, arguments: latest.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusChip(
              label: context.tr(Labels.requestStatus(latest.status)),
              tone: StatusTone.warning,
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('Request sent to {driver}', {
                'driver': latest.driverName ?? context.tr('the driver'),
              }),
              style: theme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              context.tr(
                'We will tell you as soon as the driver answers. '
                'Tap to see the request.',
              ),
              style: theme.bodySmall,
            ),
          ],
        ),
      );
    }
    final declined = latest?.status == RequestStatus.rejected;
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('Find a school van for {name}', {
              'name': child.firstName,
            }),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            declined
                ? context.tr(
                    'The last driver could not take the seat. '
                    'Choose another driver near your home.',
                  )
                : context.tr(
                    'See verified drivers who serve {school}, with '
                    'their price, rating and free seats.',
                    {'school': child.school?.name ?? context.tr('the school')},
                  ),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: context.tr('Find driver'),
            icon: Icons.person_search_rounded,
            tone: ButtonTone.accent,
            onPressed: () =>
                Navigator.of(context)
                    .pushNamed(Routes.findDriver, arguments: child.id),
          ),
        ],
      ),
    );
  }
}
