import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/support_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/support.dart';
import '../app_card.dart';
import '../app_top_bar.dart';
import '../fallback_screens.dart';
import '../load_on_start.dart';
import '../skeleton.dart';
import '../state_views.dart';
import '../status_chip.dart';
import 'ticket_tile.dart';

/// One complaint or service request with the reply from NovaSys.
class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({super.key, required this.ticketRef});

  /// The reference shown to the user, for example `C-12`.
  final String ticketRef;

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen>
    with LoadOnStart<TicketDetailScreen> {
  @override
  void onStart() {
    // Opened from a notification the list may not be loaded yet.
    final support = context.read<SupportController>();
    if (support.byRef(widget.ticketRef) == null) support.load();
  }

  @override
  Widget build(BuildContext context) {
    final support = context.watch<SupportController>();
    final ticket = support.byRef(widget.ticketRef);
    final title = context.tr('Ticket #{ref}', {'ref': widget.ticketRef});
    if (ticket == null) {
      if (support.loaded && !support.loading) {
        return NotFoundScreen(
          message: context.tr('This ticket could not be found.'),
        );
      }
      final error = support.error;
      return AppPage(
        title: title,
        body: error != null && !support.loading
            ? ScrollableFill(
                child: ErrorState(
                  error: error,
                  onRetry: context.read<SupportController>().load,
                ),
              )
            : const SkeletonList(count: 2, lines: 3, avatar: false),
      );
    }
    return AppPage(
      title: title,
      body: RefreshIndicator(
        onRefresh: context.read<SupportController>().load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _TicketCard(ticket: ticket),
            const SizedBox(height: 12),
            _ReplyCard(ticket: ticket),
          ],
        ),
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final dates = [
      if (ticket.dateFrom != null) Fmt.date(ticket.dateFrom),
      if (ticket.dateTo != null) Fmt.date(ticket.dateTo),
    ].join(' – ');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  ticketKindLine(context, ticket),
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
          const SizedBox(height: 8),
          if ((ticket.subject ?? '').isNotEmpty)
            Text(ticket.subject!, style: theme.titleMedium),
          if ((ticket.message ?? '').isNotEmpty &&
              ticket.message != ticket.subject) ...[
            const SizedBox(height: 6),
            Text(ticket.message!, style: theme.bodyMedium),
          ],
          Divider(height: 24, color: palette.border),
          DetailRow(
            label: context.tr('Opened'),
            value: Fmt.dateTime(ticket.createdAt),
          ),
          if ((ticket.studentName ?? '').isNotEmpty)
            DetailRow(label: context.tr('Child'), value: ticket.studentName!),
          if ((ticket.againstDriverName ?? '').isNotEmpty)
            DetailRow(
              label: context.tr('Driver'),
              value: ticket.againstDriverName!,
            ),
          if (dates.isNotEmpty)
            DetailRow(label: context.tr('Dates'), value: dates),
        ],
      ),
    );
  }
}

class _ReplyCard extends StatelessWidget {
  const _ReplyCard({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final response = (ticket.response ?? '').trim();
    if (response.isEmpty) {
      return InfoBanner(
        tone: StatusTone.neutral,
        icon: Icons.schedule_rounded,
        title: context.tr('No reply yet'),
        message: context.tr(
          'You get an alert as soon as NovaSys support '
          'answers. Pull down to check again.',
        ),
      );
    }
    return AppCard(
      color: context.palette.soft,
      borderColor: context.palette.soft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('Reply from {name}', {
              'name': ticket.respondedByName ?? context.tr('NovaSys support'),
            }),
            style: theme.titleSmall?.copyWith(color: context.palette.onSoft),
          ),
          if (ticket.respondedAt != null)
            Text(
              Fmt.dateTime(ticket.respondedAt),
              style: theme.bodySmall?.copyWith(color: context.palette.onSoft),
            ),
          const SizedBox(height: 8),
          Text(
            response,
            style: theme.bodyMedium?.copyWith(color: context.palette.onSoft),
          ),
        ],
      ),
    );
  }
}
