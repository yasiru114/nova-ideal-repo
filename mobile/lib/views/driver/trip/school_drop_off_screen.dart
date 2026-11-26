import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'trip_actions.dart';
import 'trip_header.dart';

/// Arriving at a school in the morning: tick each child as they walk
/// through the gate, then record the drop-off for the ticked ones.
class SchoolDropOffScreen extends StatefulWidget {
  const SchoolDropOffScreen({super.key, required this.args});

  final TripStopArgs args;

  @override
  State<SchoolDropOffScreen> createState() => _SchoolDropOffScreenState();
}

class _SchoolDropOffScreenState extends State<SchoolDropOffScreen>
    with LoadOnStart<SchoolDropOffScreen> {
  final Set<int> _ticked = {};

  /// The school and its students, remembered from the first time the
  /// stop was seen, so the screen still makes sense after it is finished.
  String? _schoolName;
  List<int> _studentIds = const [];

  @override
  void onStart() =>
      context.read<ActiveTripController>().open(widget.args.tripId);

  Stop? _stopIn(TripDetail trip) {
    for (final stop in trip.stops) {
      if (stop.key == widget.args.stopKey) return stop;
    }
    return null;
  }

  Future<void> _dropOff(List<int> studentIds) async {
    await attemptOnTrip(
      context,
      context.read<ActiveTripController>().dropOffAll(studentIds),
      failureTitle: context.tr('Not everyone was dropped off'),
    );
    if (!mounted) return;
    // Whoever was dropped off before a failure stays dropped off.
    final trip = context.read<ActiveTripController>().trip;
    setState(
      () => _ticked.removeWhere(
        (id) => !(trip?.entry(id)?.isBoarded ?? false),
      ),
    );
  }

  void _leave() {
    context.read<ActiveTripController>().continueToNext();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final trip = controller.tripId == widget.args.tripId
        ? controller.trip
        : null;
    if (trip == null) {
      final error = controller.error;
      return AppPage(
        title: context.tr('School drop-off'),
        body: error != null && !controller.loading
            ? ScrollableFill(
                child: ErrorState(
                  error: error,
                  onRetry: () => context.read<ActiveTripController>().open(
                    widget.args.tripId,
                  ),
                ),
              )
            : const SkeletonList(count: 4),
      );
    }
    final stop = _stopIn(trip);
    if (stop != null) {
      _schoolName = stop.name;
      _studentIds = stop.studentIds;
    }
    if (_schoolName == null) {
      return AppPage(
        title: context.tr('School drop-off'),
        body: ScrollableFill(
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: context.tr('This stop is no longer on the trip'),
            message: context.tr(
              'The trip changed since you opened it. Go back to see the '
              'current stops.',
            ),
            actionLabel: context.tr('Back to the trip'),
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ),
      );
    }

    final students = [
      for (final id in _studentIds)
        if (trip.entry(id) != null) trip.entry(id)!,
    ];
    final onBoard = [
      for (final entry in students)
        if (entry.isBoarded) entry,
    ];
    final dropped = students.where((entry) => entry.isDroppedOff).length;
    final notTravelling = [
      if (stop != null)
        for (final entry in trip.notTravellingTo(stop))
          if (!_studentIds.contains(entry.studentId)) entry,
    ];
    final offline = tripIsOffline(context);
    final ticked = [
      for (final entry in onBoard)
        if (_ticked.contains(entry.studentId)) entry.studentId,
    ];
    final next = controller.stopAfterCurrent;
    final theme = Theme.of(context).textTheme;

    return Scaffold(
      body: Column(
        children: [
          TripHeader(
            tripId: trip.id,
            overline: context.tr('School drop-off'),
            title: _schoolName ?? '',
            subtitle: context.tr(
              'Confirm each child as they walk through the gate.',
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                if (offline)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InfoBanner(
                      tone: StatusTone.warning,
                      icon: Icons.wifi_off_rounded,
                      title: context.tr('No connection'),
                      message: context.tr(
                        'Drop-offs cannot be recorded until the connection '
                        'is back.',
                      ),
                      action: TextButton(
                        onPressed: context.read<ActiveTripController>().refresh,
                        child: Text(context.tr('Retry')),
                      ),
                    ),
                  ),
                // A Wrap: with large text "Select all" moves under the
                // count instead of off screen.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      context.tr('{done} of {total} dropped off', {
                        'done': dropped,
                        'total': students.length,
                      }),
                      style: theme.titleMedium,
                    ),
                    if (onBoard.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() {
                          if (ticked.length == onBoard.length) {
                            _ticked.clear();
                          } else {
                            _ticked.addAll([
                              for (final entry in onBoard) entry.studentId,
                            ]);
                          }
                        }),
                        child: Text(
                          ticked.length == onBoard.length
                              ? context.tr('Clear')
                              : context.tr('Select all'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final entry in students)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _StudentRow(
                      entry: entry,
                      ticked: _ticked.contains(entry.studentId),
                      onChanged: controller.busy
                          ? null
                          : (value) => setState(() {
                              if (value) {
                                _ticked.add(entry.studentId);
                              } else {
                                _ticked.remove(entry.studentId);
                              }
                            }),
                    ),
                  ),
                for (final entry in notTravelling)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _StudentRow(
                      entry: entry,
                      ticked: false,
                      onChanged: null,
                    ),
                  ),
                if (onBoard.isEmpty && students.isNotEmpty)
                  InfoBanner(
                    tone: StatusTone.success,
                    message: context.tr(
                      'All students dropped off at {school}. Each parent '
                      'has been notified.',
                      {'school': _schoolName ?? ''},
                    ),
                  ),
              ],
            ),
          ),
          BottomBar(
            child: onBoard.isEmpty
                ? PrimaryButton(
                    label: next == null
                        ? context.tr('Back to the trip')
                        : context.tr('Next stop · {name}', {
                            'name': next.name ?? '',
                          }),
                    icon: Icons.arrow_forward_rounded,
                    onPressed: _leave,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.tr('{n} still on board for this school', {
                          'n': onBoard.length,
                        }),
                        style: theme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      PrimaryButton(
                        label: ticked.isEmpty
                            ? context.tr('Tick who got off')
                            : ticked.length == 1
                            ? context.tr('Drop off {name}', {
                                'name':
                                    trip.entry(ticked.single)?.firstName ?? '',
                              })
                            : context.tr('Drop off {n} students', {
                                'n': ticked.length,
                              }),
                        icon: Icons.school_rounded,
                        busy: controller.busy,
                        onPressed: ticked.isEmpty || offline
                            ? null
                            : () => _dropOff(ticked),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// One student on the checklist. Only a child who is on board can be
/// ticked; the others are listed so nobody is looked for in vain.
class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.entry,
    required this.ticked,
    required this.onChanged,
  });

  final RosterEntry entry;
  final bool ticked;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final grade = entry.grade ?? '';
    if (entry.isBoarded) {
      final detail = [
        if (grade.isNotEmpty) grade,
        if (entry.boardedAt != null)
          context.tr('boarded {time}', {'time': Fmt.time(entry.boardedAt)}),
      ].join(' · ');
      return AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        borderColor: ticked ? palette.link : null,
        child: CheckboxListTile(
          value: ticked,
          onChanged: onChanged == null
              ? null
              : (value) => onChanged!(value ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(
            entry.studentName ?? '',
            style: theme.titleMedium?.copyWith(fontSize: 17),
          ),
          subtitle: detail.isEmpty ? null : Text(detail),
          secondary: StatusChip(
            label: context.tr('On board'),
            tone: StatusTone.info,
          ),
        ),
      );
    }
    final dropped = entry.isDroppedOff;
    final label = dropped
        ? context.tr('Dropped off {time}', {'time': Fmt.time(entry.droppedAt)})
        : entry.isAbsent
        ? context.tr('Absent today')
        : context.tr(Labels.rosterStatus(entry.status));
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      color: dropped ? null : palette.neutralSoft,
      child: Row(
        children: [
          Icon(
            dropped ? Icons.check_circle_rounded : Icons.close_rounded,
            color: dropped ? palette.success : palette.textSecondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              entry.studentName ?? '',
              style: theme.titleSmall?.copyWith(
                color: dropped ? palette.text : palette.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: theme.bodyMedium?.copyWith(
              color: dropped ? palette.success : palette.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
