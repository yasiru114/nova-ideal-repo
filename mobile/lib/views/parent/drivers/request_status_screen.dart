import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../../models/transport_request.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/dialogs.dart';
import '../../common/fallback_screens.dart';
import '../../common/load_on_start.dart';
import '../../common/progress_steps.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';

/// The colour used for each request status, shared with the request list.
StatusTone requestTone(RequestStatus? status) => switch (status) {
  RequestStatus.pending => StatusTone.warning,
  RequestStatus.approved => StatusTone.success,
  RequestStatus.rejected => StatusTone.danger,
  RequestStatus.cancelled || null => StatusTone.neutral,
};

/// Follows one seat request: sent, the driver reviews, accepted or declined.
class RequestStatusScreen extends StatefulWidget {
  const RequestStatusScreen({super.key, required this.requestId});

  final int requestId;

  @override
  State<RequestStatusScreen> createState() => _RequestStatusScreenState();
}

class _RequestStatusScreenState extends State<RequestStatusScreen>
    with LoadOnStart<RequestStatusScreen> {
  @override
  void onStart() => _refresh();

  Future<void> _refresh() async {
    final children = context.read<ChildrenController>();
    await context.read<RequestsController>().load();
    // An accepted request gives the child a driver; show that everywhere.
    await children.load();
  }

  Future<void> _cancel(TransportRequest request) async {
    final confirmed = await confirmDialog(
      context,
      title: context.tr('Cancel this request?'),
      message: context.tr(
        '{driver} will no longer see your request. You can '
        'ask another driver afterwards.',
        {'driver': request.driverName ?? context.tr('The driver')},
      ),
      confirmLabel: context.tr('Cancel request'),
      cancelLabel: context.tr('Keep request'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final result = await context.read<RequestsController>().cancel(request.id);
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showApiErrorSnack(context, error);
    } else if (result.ok) {
      showSuccessSnack(context, context.tr('Request cancelled'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RequestsController>();
    final request = controller.byId(widget.requestId);
    if (request == null) {
      if (!controller.loaded) {
        final error = controller.error;
        return AppPage(
          title: context.tr('Seat request'),
          body: error != null && !controller.loading
              ? ScrollableFill(
                  child: ErrorState(error: error, onRetry: _refresh),
                )
              : const SkeletonList(count: 2, header: true),
        );
      }
      return NotFoundScreen(
        message: context.tr('This request could not be found.'),
      );
    }
    return AppPage(
      title: context.tr('Seat request'),
      subtitle: request.studentName,
      bottomBar: request.isPending
          ? SecondaryButton(
              label: context.tr('Cancel request'),
              danger: true,
              busy: controller.busy,
              onPressed: () => _cancel(request),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _Summary(request: request),
            const SizedBox(height: 18),
            SectionHeader(title: context.tr('Progress')),
            const SizedBox(height: 6),
            _Timeline(request: request),
            if (request.isPending) ...[
              const SizedBox(height: 16),
              InfoBanner(
                tone: StatusTone.info,
                message: context.tr(
                  'We will send you an alert as soon as the '
                  'driver answers. Pull down to check again.',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.request});

  final TransportRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final plan = request.plan;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  request.driverName ?? context.tr('Driver'),
                  style: theme.titleMedium,
                ),
              ),
              StatusChip(
                label: context.tr(Labels.requestStatus(request.status)),
                tone: requestTone(request.status),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if ((request.vehicleRegistrationNo ?? '').isNotEmpty)
            DetailRow(
              label: context.tr('Vehicle'),
              value: request.vehicleRegistrationNo!,
            ),
          DetailRow(
            label: context.tr('Child'),
            value: request.studentName ?? '—',
          ),
          if (plan != null)
            DetailRow(
              label: context.tr('Plan'),
              value: context.tr(Labels.plan(plan)),
            ),
          if (request.monthlyFee != null)
            DetailRow(
              label: context.tr('Monthly fee'),
              value: Fmt.moneyShort(request.monthlyFee),
              bold: true,
            ),
          if ((request.message ?? '').isNotEmpty)
            DetailRow(
              label: context.tr('Your message'),
              value: request.message!,
            ),
        ],
      ),
    );
  }
}

/// The three steps of a request, with the current one highlighted.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.request});

  final TransportRequest request;

  @override
  Widget build(BuildContext context) {
    final status = request.status;
    final decided = request.decidedAt;
    final decidedText = decided == null ? null : Fmt.dateTime(decided);
    final note = (request.decisionNote ?? '').trim();
    final (String title, String? detail, StepProgress state) = switch (status) {
      RequestStatus.approved => (
        context.tr('Accepted · seat reserved'),
        note.isEmpty || decidedText == null
            ? decidedText
            : '$decidedText\n“$note”',
        StepProgress.done,
      ),
      RequestStatus.rejected => (
        context.tr('Declined'),
        note.isEmpty
            ? context.tr(
                'The driver could not take this request. You can '
                'ask another driver.',
              )
            : '“$note”',
        StepProgress.failed,
      ),
      RequestStatus.cancelled => (
        context.tr('Cancelled by you'),
        decidedText,
        StepProgress.failed,
      ),
      _ => (
        context.tr('Accepted or declined'),
        context.tr('Waiting for the driver'),
        StepProgress.waiting,
      ),
    };
    final pending = status == RequestStatus.pending || status == null;
    return AppCard(
      child: Column(
        children: [
          ProgressStep(
            title: context.tr('Request sent'),
            detail: request.createdAt == null
                ? null
                : Fmt.dateTime(request.createdAt!),
            state: StepProgress.done,
          ),
          ProgressStep(
            title: context.tr('Driver reviews'),
            detail: pending
                ? context.tr('The driver is looking at your request')
                : null,
            state: pending ? StepProgress.current : StepProgress.done,
          ),
          ProgressStep(title: title, detail: detail, state: state, last: true),
        ],
      ),
    );
  }
}
