import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import '../widgets/counts.dart';
import '../widgets/stop_badge.dart';
import 'school_gate_card.dart';
import 'sharing_pill.dart';
import 'stop_panel_footer.dart';
import 'stop_panel_notices.dart';
import 'trip_actions.dart';
import 'trip_student_tile.dart';

/// The panel over the bottom of the trip map: what to do at the current
/// stop.
///
/// It names the stop, lists its students with their buttons, says what
/// is wrong when something is (no connection, no GPS, an open SOS), and
/// ends with the way to the next stop or to the end of the trip. The
/// driver can fold it down to its title to see more of the map.
class StopPanel extends StatefulWidget {
  const StopPanel({super.key, required this.trip});

  final TripDetail trip;

  @override
  State<StopPanel> createState() => _StopPanelState();
}

class _StopPanelState extends State<StopPanel> {
  /// A panel lower than this cannot keep its title and its buttons in
  /// place and still show a student, so everything scrolls together.
  static const double _roomToPin = 300;

  /// False once the driver folded the panel down.
  bool _open = true;

  /// The stop and the arrival the panel last showed. When either
  /// changes there is something new to do, so the panel opens again.
  String? _shownFor;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final stop = controller.currentStop;
    final offline = tripIsOffline(context);
    final showing = '${stop?.key}|${controller.arrivedStopKey}';
    if (showing != _shownFor) {
      _shownFor = showing;
      _open = true;
    }

    final details = [
      const TripSosNotice(),
      if (offline) const TripOfflineNotice(),
      const SharingNotice(),
      if (stop == null)
        const AllStopsDoneNotice()
      else
        ..._stop(context, controller, stop, offline),
    ];
    const sides = EdgeInsets.symmetric(horizontal: 16);
    final footer = Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: StopPanelFooter(stop: stop, offline: offline),
    );

    return Material(
      color: context.palette.background,
      elevation: 12,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: LayoutBuilder(
            builder: (context, box) {
              final pinned = box.maxHeight >= _roomToPin;
              final title = _PanelTitle(
                trip: widget.trip,
                stop: stop,
                open: _open,
                onToggle: _toggle,
                // Where the title scrolls with the students, a drag on
                // it has to scroll too.
                dragToFold: pinned || !_open,
              );
              if (!pinned) {
                return ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    title,
                    if (_open)
                      for (final detail in details)
                        Padding(padding: sides, child: detail),
                    footer,
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (_open)
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: sides,
                        children: details,
                      ),
                    ),
                  footer,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _stop(
    BuildContext context,
    ActiveTripController controller,
    Stop stop,
    bool offline,
  ) {
    final trip = widget.trip;
    final theme = Theme.of(context).textTheme;
    final arrived = controller.arrivedStopKey == stop.key;
    final students = trip.studentsAt(stop);
    final boarding = trip.isBoardingStop(stop);
    final atSchoolGate = stop.isSchool && !boarding;
    return [
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusChip(
            label: arrived
                ? context.tr('Arrived · stop {n} of {total}', {
                    'n': controller.numberOf(stop),
                    'total': trip.stops.length,
                  })
                : context.tr('Stop {n} of {total}', {
                    'n': controller.numberOf(stop),
                    'total': trip.stops.length,
                  }),
            tone: arrived ? StatusTone.success : StatusTone.info,
            icon: arrived ? Icons.place_rounded : null,
          ),
          StatusChip(
            label: context.tr('{on} of {total} on board', {
              'on': trip.onBoard.length,
              'total': trip.trip.totalStudents - trip.trip.absent,
            }),
            tone: StatusTone.neutral,
            icon: Icons.airline_seat_recline_normal_rounded,
          ),
          if (stop.done)
            StatusChip(
              label: context.tr('Done'),
              tone: StatusTone.success,
              icon: Icons.check_rounded,
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (atSchoolGate)
        SchoolGateCard(trip: trip, stop: stop, offline: offline)
      else
        for (final entry in students)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TripStudentTile(
              entry: entry,
              action: boarding ? StopAction.board : StopAction.handOver,
              offline: offline,
            ),
          ),
      if (students.isEmpty && !atSchoolGate)
        Text(
          context.tr('Nobody is waiting at this stop.'),
          style: theme.bodyLarge,
        ),
      if (arrived)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            context.tr(
              'Arrival detected by GPS. Nothing is recorded until you tap.',
            ),
            style: theme.bodySmall,
          ),
        ),
    ];
  }
}

/// The top of the panel: the grip, which stop this is, and the button
/// that folds the panel down or opens it again. A tap on it does the
/// same, and so does dragging it when [dragToFold] is set.
class _PanelTitle extends StatelessWidget {
  const _PanelTitle({
    required this.trip,
    required this.stop,
    required this.open,
    required this.onToggle,
    required this.dragToFold,
  });

  final TripDetail trip;

  /// Null when every stop is done.
  final Stop? stop;
  final bool open;
  final VoidCallback onToggle;
  final bool dragToFold;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final controller = context.watch<ActiveTripController>();
    final shown = stop;
    final students = shown == null ? 0 : trip.studentsAt(shown).length;
    void fold(DragEndDetails drag) {
      final speed = drag.primaryVelocity ?? 0;
      // Down folds the panel, up opens it.
      if ((speed > 0 && open) || (speed < 0 && !open)) onToggle();
    }

    return GestureDetector(
      onVerticalDragEnd: dragToFold ? fold : null,
      child: InkWell(
        onTap: onToggle,
        // The button on the right is the one a screen reader presses.
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (shown != null)
                    StopBadge(
                      number: controller.numberOf(shown),
                      atSchool: shown.isSchool,
                      progress: shown.done
                          ? StopProgress.done
                          : StopProgress.next,
                      size: 42,
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            shown == null
                                ? context.tr('Every stop is done')
                                : shown.name ?? '',
                            key: const Key('panel-stop'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.titleMedium?.copyWith(fontSize: 17),
                          ),
                        ),
                        if (shown != null)
                          Text(
                            [
                              shown.isSchool
                                  ? context.tr('School')
                                  : context.tr('Home'),
                              studentCount(context, students),
                            ].join(' · '),
                            style: theme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  SquareIconButton(
                    icon: open
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    label: open
                        ? context.tr('Show more of the map')
                        : context.tr('Show the students of this stop'),
                    onPressed: onToggle,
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
