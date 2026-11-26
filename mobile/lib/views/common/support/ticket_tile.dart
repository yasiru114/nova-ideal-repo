import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../../models/support.dart';
import '../app_card.dart';
import '../status_chip.dart';

/// The colour for each ticket status.
StatusTone ticketTone(TicketStatus? status) => switch (status) {
  TicketStatus.open => StatusTone.info,
  TicketStatus.inProgress => StatusTone.warning,
  TicketStatus.resolved => StatusTone.success,
  TicketStatus.rejected => StatusTone.danger,
  TicketStatus.closed || null => StatusTone.neutral,
};

/// "Complaint · Payment" or "Service request · Pickup change".
String ticketKindLine(BuildContext context, Ticket ticket) => [
  context.tr(Labels.ticketKind(ticket.kind)),
  if (ticket.isComplaint && (ticket.category ?? '').isNotEmpty)
    context.tr(ticket.category!),
  if (!ticket.isComplaint && ticket.requestType != null)
    context.tr(Labels.requestType(ticket.requestType)),
].join(' · ');

/// One ticket in "My tickets".
class TicketTile extends StatelessWidget {
  const TicketTile({super.key, required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final opened = ticket.createdAt == null
        ? ''
        : context.tr('Opened {date}', {
            'date': Fmt.dayMonth(ColomboTime.dayOf(ticket.createdAt!)),
          });
    final replied = (ticket.response ?? '').isEmpty
        ? context.tr('No reply yet')
        : context.tr('{name} replied', {
            'name': ticket.respondedByName ?? context.tr('NovaSys support'),
          });
    return AppCard(
      onTap: () =>
          Navigator.of(context)
              .pushNamed(Routes.ticketDetail, arguments: ticket.ref),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '#${ticket.ref} · ${ticketKindLine(context, ticket)}',
                  style: theme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                label: context.tr(Labels.ticketStatus(ticket.status)),
                tone: ticketTone(ticket.status),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            ticket.subject ?? ticket.message ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            [opened, replied].where((part) => part.isNotEmpty).join(' · '),
            style: theme.bodySmall,
          ),
        ],
      ),
    );
  }
}
