import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_requests_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../../models/transport_request.dart';
import '../../common/app_card.dart';
import '../../common/app_text_field.dart';
import '../../common/buttons.dart';
import '../../common/call_button.dart';
import '../../common/choices.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../../common/status_chip.dart';

/// A request waiting for the driver's answer: the child, the trips, the
/// pickup address, the distance and fee, with Decline and Approve seat.
class PendingRequestCard extends StatelessWidget {
  const PendingRequestCard({super.key, required this.request});

  final TransportRequest request;

  Future<void> _approve(BuildContext context) async {
    final controller = context.read<DriverRequestsController>();
    final name = request.studentName ?? '';
    final confirmed = await confirmDialog(
      context,
      title: context.tr('Approve a seat for {name}?', {'name': name}),
      message: context.tr(
        'The parent is told at once and {name} is added to your trips.',
        {'name': name},
      ),
      confirmLabel: context.tr('Approve seat'),
    );
    if (!confirmed || !context.mounted) return;
    final result = await controller.approve(request.id);
    if (!context.mounted) return;
    final error = result.error;
    if (error != null) {
      // The server checks the seats again: "No seats are left on the
      // morning trip ..." arrives here.
      await messageDialog(
        context,
        title: context.tr('The seat was not approved'),
        message: context.errorMessage(error),
      );
    } else if (result.ok) {
      showSuccessSnack(
        context,
        context.tr('Seat approved. The parent has been notified.'),
      );
    }
  }

  Future<void> _decline(BuildContext context) async {
    final controller = context.read<DriverRequestsController>();
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DeclineSheet(studentName: request.studentName ?? ''),
    );
    // Null means the sheet was closed without declining.
    if (note == null || !context.mounted) return;
    final result = await controller.decline(
      request.id,
      note: note.trim().isEmpty ? null : note.trim(),
    );
    if (!context.mounted) return;
    final error = result.error;
    if (error != null) {
      await messageDialog(
        context,
        title: context.tr('The request was not declined'),
        message: context.errorMessage(error),
      );
    } else if (result.ok) {
      showSuccessSnack(
        context,
        context.tr('Request declined. The parent has been notified.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverRequestsController>();
    final theme = Theme.of(context).textTheme;
    final deciding = controller.decidingId == request.id;
    final hasRoom = controller.seats.hasRoomFor(request.plan);
    final message = (request.message ?? '').trim();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: request.studentName, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.studentName ?? '',
                      style: theme.titleMedium,
                    ),
                    Text(
                      [
                        if ((request.grade ?? '').isNotEmpty) request.grade!,
                        if ((request.schoolName ?? '').isNotEmpty)
                          request.schoolName!,
                      ].join(' · '),
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              if ((request.parentPhone ?? '').isNotEmpty)
                CallButton(
                  phone: request.parentPhone,
                  name: request.parentName ?? context.tr('Parent'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          DetailRow(
            label: context.tr('Trips'),
            value: context.tr(Labels.plan(request.plan)),
          ),
          DetailRow(
            label: context.tr('Pickup address'),
            value: request.pickupAddress ?? '—',
          ),
          DetailRow(
            label: context.tr('Distance · fee'),
            value: context.tr('{distance} · {amount} / month', {
              'distance': Fmt.km(request.distanceKm),
              'amount': Fmt.moneyShort(request.monthlyFee),
            }),
            bold: true,
          ),
          if ((request.parentName ?? '').isNotEmpty)
            DetailRow(
              label: context.tr('Parent'),
              value: request.parentName!,
            ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 6),
            InfoBanner(
              tone: StatusTone.neutral,
              icon: Icons.chat_bubble_outline_rounded,
              title: context.tr('Message from the parent'),
              message: message,
            ),
          ],
          if (!hasRoom) ...[
            const SizedBox(height: 6),
            InfoBanner(
              tone: StatusTone.warning,
              message: context.tr(
                'Your van has no free seat for these trips. Approval '
                'will be refused unless a seat is freed.',
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: context.tr('Decline'),
                  danger: true,
                  onPressed: controller.busy ? null : () => _decline(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  label: context.tr('Approve seat'),
                  busy: deciding,
                  onPressed: controller.busy ? null : () => _approve(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A request that was already answered or withdrawn: one compact row.
class DecidedRequestTile extends StatelessWidget {
  const DecidedRequestTile({super.key, required this.request});

  final TransportRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final note = (request.decisionNote ?? '').trim();
    final (String label, StatusTone tone) = switch (request.status) {
      RequestStatus.approved => (
        context.tr('Approved · parent notified'),
        StatusTone.success,
      ),
      RequestStatus.rejected => (context.tr('Declined'), StatusTone.danger),
      RequestStatus.cancelled => (
        context.tr('Withdrawn by the parent'),
        StatusTone.neutral,
      ),
      _ => (context.tr(Labels.requestStatus(request.status)), StatusTone.neutral),
    };
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsAvatar(name: request.studentName, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.studentName ?? '', style: theme.titleSmall),
                Text(
                  [
                    context.tr(Labels.plan(request.plan)),
                    if (request.decidedAt != null)
                      Fmt.listTime(request.decidedAt),
                  ].join(' · '),
                  style: theme.bodySmall,
                ),
                const SizedBox(height: 6),
                StatusChip(label: label, tone: tone),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      context.tr('Reason: {reason}', {'reason': note}),
                      style: theme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Decline this request?" with an optional reason for the parent.
class _DeclineSheet extends StatefulWidget {
  const _DeclineSheet({required this.studentName});

  final String studentName;

  @override
  State<_DeclineSheet> createState() => _DeclineSheetState();
}

class _DeclineSheetState extends State<_DeclineSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Decline the request for {name}?', {
                'name': widget.studentName,
              }),
              style: theme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'The parent is told that you declined, with your reason '
                'if you give one.',
              ),
              style: theme.bodyMedium,
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: context.tr('Reason'),
              optional: true,
              controller: _reason,
              hint: context.tr('For example: the pickup point is off my route'),
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              maxLength: 300,
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: context.tr('Decline request'),
              tone: ButtonTone.danger,
              onPressed: () => Navigator.of(context).pop(_reason.text),
            ),
            const SizedBox(height: 6),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.tr('Keep the request')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
