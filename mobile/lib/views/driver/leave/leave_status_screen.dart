import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_nav_controller.dart';
import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/support_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../../models/leave_request.dart';
import '../../../models/support.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/fallback_screens.dart';
import '../../common/load_on_start.dart';
import '../../common/progress_steps.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import '../../common/support/ticket_tile.dart';
import 'leave_screen.dart';

/// "Request sent": where an "I can't drive" request stands. It follows
/// the support ticket behind the request, which an admin answers.
class LeaveStatusScreen extends StatefulWidget {
  const LeaveStatusScreen({super.key, required this.ticketRef});

  /// The reference of the request, for example `S-12`.
  final String ticketRef;

  @override
  State<LeaveStatusScreen> createState() => _LeaveStatusScreenState();
}

class _LeaveStatusScreenState extends State<LeaveStatusScreen>
    with LoadOnStart<LeaveStatusScreen> {
  @override
  void onStart() {
    // Opened from a notification the list may not be loaded yet.
    final support = context.read<SupportController>();
    if (support.byRef(widget.ticketRef) == null) support.load();
  }

  void _backToToday() {
    context.read<DriverNavController>().goTo(DriverTab.today);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  static String _title(TicketStatus? status) => switch (status) {
    TicketStatus.resolved || TicketStatus.closed => 'Request answered',
    TicketStatus.rejected => 'Request declined',
    _ => 'Request sent',
  };

  @override
  Widget build(BuildContext context) {
    final support = context.watch<SupportController>();
    final ticket = support.byRef(widget.ticketRef);
    if (ticket == null) {
      if (support.loaded && !support.loading) {
        return NotFoundScreen(
          message: context.tr('This request could not be found.'),
        );
      }
      final error = support.error;
      return AppPage(
        title: context.tr('Request sent'),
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
    // Only a driver with tabs has a Today tab to go back to.
    final hasTabs =
        context.watch<DriverProfileController>().stage == DriverStage.active;
    return AppPage(
      title: context.tr(_title(ticket.status)),
      bottomBar: hasTabs
          ? PrimaryButton(
              label: context.tr('Back to today'),
              onPressed: _backToToday,
            )
          : null,
      body: RefreshIndicator(
        onRefresh: context.read<SupportController>().load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _RequestCard(ticket: ticket),
            const SizedBox(height: 12),
            _ProgressCard(ticket: ticket),
            const SizedBox(height: 12),
            _AnswerCard(ticket: ticket),
            if (support.error != null) ...[
              const SizedBox(height: 12),
              InfoBanner(
                tone: StatusTone.warning,
                icon: Icons.wifi_off_rounded,
                message: context.tr(
                  'Could not check for an answer. Pull down to try again.',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What was asked: reason, dates and trips.
class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.ticket});

  final Ticket ticket;

  static const _tripsText = {
    TripPlan.both: 'Morning + afternoon',
    TripPlan.morning: 'Morning only',
    TripPlan.afternoon: 'Afternoon only',
  };

  @override
  Widget build(BuildContext context) {
    final details = LeaveDetails.fromTicket(ticket);
    final dates = leaveDates(ticket);
    final note = (details.note ?? '').trim();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SectionHeader(
                  title: context.tr('Your request · #{ref}', {
                    'ref': ticket.ref,
                  }),
                  caps: true,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                label: context.tr(Labels.ticketStatus(ticket.status)),
                tone: ticketTone(ticket.status),
              ),
            ],
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Fact(
                    label: context.tr('Reason'),
                    value: details.reason == null
                        ? context.tr('Not given')
                        : context.tr(details.reason!.label),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Fact(
                    label: context.tr('Dates'),
                    value: dates.isEmpty ? context.tr('Not given') : dates,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _Fact(
            label: context.tr('Trips'),
            value: context.tr(_tripsText[details.trips ?? TripPlan.both]!),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            _Fact(label: context.tr('Note for the admin'), value: note),
          ],
        ],
      ),
    );
  }
}

/// A small labelled box inside the request card.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: BoxDecoration(
        color: palette.field,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
              color: palette.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// The three steps a request goes through, following the ticket status.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final status = ticket.status;
    final answered =
        status == TicketStatus.resolved || status == TicketStatus.closed;
    final declined = status == TicketStatus.rejected;
    final working = status == TicketStatus.inProgress;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: context.tr('Progress'), caps: true),
          const SizedBox(height: 10),
          ProgressStep(
            title: context.tr('Sent to admin'),
            detail: Fmt.dateTime(ticket.createdAt),
            state: StepProgress.done,
          ),
          ProgressStep(
            title: answered || declined
                ? context.tr('An admin looked at it')
                : working
                ? context.tr('An admin is arranging cover')
                : context.tr('Waiting for an admin'),
            detail: answered || declined
                ? null
                : context.tr('You get an alert when there is an answer'),
            state: answered || declined
                ? StepProgress.done
                : StepProgress.current,
          ),
          ProgressStep(
            title: declined
                ? context.tr('Request declined')
                : answered
                ? context.tr('Answered')
                : context.tr('Answer from the admin'),
            detail: answered || declined
                ? Fmt.dateTime(ticket.respondedAt)
                : context.tr('Who covers your trips, or why not'),
            state: declined
                ? StepProgress.failed
                : answered
                ? StepProgress.done
                : StepProgress.waiting,
            last: true,
          ),
        ],
      ),
    );
  }
}

/// What the admin wrote back, or what to do while waiting.
class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final response = (ticket.response ?? '').trim();
    if (response.isEmpty) {
      final waiting =
          ticket.status == TicketStatus.open ||
          ticket.status == TicketStatus.inProgress;
      return InfoBanner(
        tone: StatusTone.neutral,
        icon: Icons.schedule_rounded,
        title: context.tr('No reply yet'),
        message: waiting
            ? context.tr(
                'Your trips stay yours until an admin answers. If it is '
                'urgent, contact support from the Account tab.',
              )
            : context.tr('The admin closed this request without a message.'),
      );
    }
    return AppCard(
      color: palette.soft,
      borderColor: palette.soft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('Reply from {name}', {
              'name': ticket.respondedByName ?? context.tr('NovaSys support'),
            }),
            style: theme.titleSmall?.copyWith(color: palette.onSoft),
          ),
          if (ticket.respondedAt != null)
            Text(
              Fmt.dateTime(ticket.respondedAt),
              style: theme.bodySmall?.copyWith(color: palette.onSoft),
            ),
          const SizedBox(height: 8),
          Text(
            response,
            style: theme.bodyMedium?.copyWith(color: palette.onSoft),
          ),
        ],
      ),
    );
  }
}
