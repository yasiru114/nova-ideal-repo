import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/call_button.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';
import '../widgets/health_note.dart';
import 'trip_actions.dart';

/// What the driver does with the students at a stop.
enum StopAction {
  /// They get on: a home in the morning, a school in the afternoon.
  board,

  /// They are handed to an adult: a home in the afternoon.
  handOver,
}

/// One student at the current stop, with the buttons for that student.
class TripStudentTile extends StatelessWidget {
  const TripStudentTile({
    super.key,
    required this.entry,
    required this.action,
    required this.offline,
  });

  final RosterEntry entry;
  final StopAction action;

  /// True while the server cannot be reached; the buttons are then off.
  final bool offline;

  Future<void> _board(BuildContext context) => attemptOnTrip(
    context,
    context.read<ActiveTripController>().board(entry.studentId),
    failureTitle: context.tr('Boarding was not recorded'),
  );

  Future<void> _undo(BuildContext context) => attemptOnTrip(
    context,
    context.read<ActiveTripController>().undo(entry.studentId),
    failureTitle: context.tr('It could not be undone'),
  );

  /// Marks the child as not at the stop. The stop may then leave the
  /// list, so the way back is offered at once at the bottom of the screen.
  Future<void> _notAtStop(BuildContext context) async {
    final controller = context.read<ActiveTripController>();
    final messenger = ScaffoldMessenger.of(context);
    final done = context.tr('{name} marked as not at the stop', {
      'name': entry.firstName,
    });
    final undo = context.tr('Undo');
    final undoFailed = context.tr('It could not be undone');
    final ok = await attemptOnTrip(
      context,
      controller.noShow(entry.studentId),
      failureTitle: context.tr('It was not recorded'),
    );
    if (!ok) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(done),
          action: SnackBarAction(
            label: undo,
            onPressed: () async {
              final result = await controller.undo(entry.studentId);
              final error = result.error;
              if (error == null) return;
              messenger.showSnackBar(
                SnackBar(content: Text(error.message ?? undoFailed)),
              );
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final theme = Theme.of(context).textTheme;
    final working = controller.busyStudentId == entry.studentId;
    // One request at a time; the others wait.
    final enabled = !offline && !controller.busy;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: entry.studentName, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.studentName ?? '',
                      style: theme.titleMedium?.copyWith(fontSize: 17),
                    ),
                    Text(
                      [
                        if ((entry.grade ?? '').isNotEmpty) entry.grade!,
                        if ((entry.schoolName ?? '').isNotEmpty)
                          entry.schoolName!,
                      ].join(' · '),
                      style: theme.bodyMedium,
                    ),
                  ],
                ),
              ),
              CallButton(
                phone: entry.parentPhone,
                name: entry.parentName ?? context.tr('the parent'),
              ),
            ],
          ),
          if (entry.hasHealthNote) ...[
            const SizedBox(height: 10),
            HealthNote(note: entry.healthNote),
          ],
          const SizedBox(height: 10),
          ..._actions(context, enabled: enabled, working: working),
        ],
      ),
    );
  }

  List<Widget> _actions(
    BuildContext context, {
    required bool enabled,
    required bool working,
  }) {
    switch (entry.status) {
      case AttendanceStatus.expected:
        if (action == StopAction.handOver) {
          return [
            InfoBanner(
              tone: StatusTone.neutral,
              message: context.tr(
                '{name} is not on board. Collect them at school first.',
                {'name': entry.firstName},
              ),
            ),
          ];
        }
        return [
          Row(
            children: [
              Expanded(
                flex: 4,
                child: SecondaryButton(
                  label: context.tr('Not at stop'),
                  onPressed: enabled ? () => _notAtStop(context) : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: PrimaryButton(
                  label: context.tr('Board'),
                  icon: Icons.check_rounded,
                  busy: working,
                  onPressed: enabled ? () => _board(context) : null,
                ),
              ),
            ],
          ),
        ];
      case AttendanceStatus.boarded:
        if (action == StopAction.handOver) {
          return [
            if (entry.handoverIssue) ...[
              StatusChip(
                label: context.tr('Nobody was home earlier'),
                tone: StatusTone.warning,
                icon: Icons.warning_amber_rounded,
              ),
              const SizedBox(height: 8),
            ],
            PrimaryButton(
              label: context.tr('Hand over {name}', {'name': entry.firstName}),
              icon: Icons.handshake_outlined,
              onPressed: enabled
                  ? () => Navigator.of(context).pushNamed(
                      Routes.driverHandover,
                      arguments: HandoverArgs(
                        tripId: context.read<ActiveTripController>().tripId!,
                        studentId: entry.studentId,
                      ),
                    )
                  : null,
            ),
          ];
        }
        return [
          _Recorded(
            label: entry.boardedAt == null
                ? context.tr('Boarded')
                : context.tr('Boarded {time}', {
                    'time': Fmt.time(entry.boardedAt),
                  }),
            tone: StatusTone.success,
            working: working,
            onUndo: enabled ? () => _undo(context) : null,
          ),
        ];
      case AttendanceStatus.noShow:
        return [
          _Recorded(
            label: context.tr('Not at stop'),
            tone: StatusTone.warning,
            working: working,
            onUndo: enabled ? () => _undo(context) : null,
          ),
        ];
      case AttendanceStatus.droppedOff:
        final receivedBy = (entry.receivedBy ?? '').trim();
        return [
          StatusChip(
            label: receivedBy.isEmpty
                ? context.tr('Dropped off {time}', {
                    'time': Fmt.time(entry.droppedAt),
                  })
                : context.tr('Handed over to {name} · {time}', {
                    'name': receivedBy,
                    'time': Fmt.time(entry.droppedAt),
                  }),
            tone: StatusTone.success,
            icon: Icons.check_circle_rounded,
          ),
        ];
      case AttendanceStatus.absent || null:
        return [
          StatusChip(
            label: context.tr(Labels.rosterStatus(entry.status)),
            tone: StatusTone.neutral,
          ),
        ];
    }
  }
}

/// What was recorded for a student, with Undo next to it.
class _Recorded extends StatelessWidget {
  const _Recorded({
    required this.label,
    required this.tone,
    required this.working,
    required this.onUndo,
  });

  final String label;
  final StatusTone tone;
  final bool working;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(context.palette, tone);
    return Row(
      children: [
        Icon(
          tone == StatusTone.success
              ? Icons.check_circle_rounded
              : Icons.person_off_outlined,
          color: colors.foreground,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: colors.foreground,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
        if (working)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          )
        else
          OutlinedButton(
            onPressed: onUndo,
            child: Text(context.tr('Undo')),
          ),
      ],
    );
  }
}
