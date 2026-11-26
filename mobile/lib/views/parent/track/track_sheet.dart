import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/tracking_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../../models/student.dart';
import '../../../models/tracking.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';
import '../../common/call_button.dart';
import 'tracking_text.dart';

/// The white sheet under the map: what is happening, when the van
/// arrives, and the driver with a call button.
class TrackSheet extends StatelessWidget {
  const TrackSheet({super.key, required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TrackingController>();
    final tracking = controller.tracking;
    if (tracking == null) return const SizedBox.shrink();
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final headline = _Headline.of(context, controller, tracking);
    final attendance = tracking.attendanceStatus;
    return Material(
      color: palette.card,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: ConstrainedBox(
        // On a short screen the sheet scrolls instead of hiding the map.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.5,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (headline.note != null) ...[
                InfoBanner(
                  key: const Key('track-note'),
                  tone: headline.noteTone,
                  message: headline.note!,
                ),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(headline.title, style: theme.bodyMedium),
                        if (headline.big != null)
                          Text(
                            headline.big!,
                            key: const Key('track-eta'),
                            style: theme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (attendance != null) ...[
                    const SizedBox(width: 8),
                    StatusChip(
                      label: context.tr(Labels.attendance(attendance)),
                      tone: _attendanceTone(attendance),
                    ),
                  ],
                ],
              ),
              if (headline.detail != null) ...[
                const SizedBox(height: 6),
                Text(headline.detail!, style: theme.bodyMedium),
              ],
              if (headline.absent) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(Routes.absences),
                    child: Text(context.tr('View absences')),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              _Legend(vanIsLive: controller.signal == BusSignal.live),
              const SizedBox(height: 12),
              _DriverCard(tracking: tracking, child: child),
              const SizedBox(height: 10),
              Text(
                context.tr(
                  'The bus position comes from the driver’s phone '
                  'GPS. “On the bus” is confirmed by the driver at pickup.',
                ),
                style: theme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static StatusTone _attendanceTone(AttendanceStatus status) =>
      switch (status) {
        AttendanceStatus.boarded => StatusTone.info,
        AttendanceStatus.droppedOff => StatusTone.success,
        AttendanceStatus.absent => StatusTone.warning,
        AttendanceStatus.noShow => StatusTone.danger,
        AttendanceStatus.expected => StatusTone.neutral,
      };
}

/// The words at the top of the sheet for each situation of a trip.
class _Headline {
  const _Headline({
    required this.title,
    this.big,
    this.detail,
    this.note,
    this.noteTone = StatusTone.warning,
    this.absent = false,
  });

  /// The small line, for example "Sanuli arrives at school".
  final String title;

  /// The large line under it: a time, or a dash when it is not known.
  final String? big;

  /// The server's sentence, shown when no trip is running.
  final String? detail;

  /// The tinted note above everything (weak signal, no position yet).
  final String? note;
  final StatusTone noteTone;
  final bool absent;

  static _Headline of(
    BuildContext context,
    TrackingController controller,
    Tracking tracking,
  ) {
    final name = Fmt.firstName(tracking.studentName);
    final trip = tracking.trip;
    if (tracking.attendanceStatus == AttendanceStatus.absent) {
      return _Headline(
        title: context.tr('{name} is marked absent', {'name': name}),
        detail: tracking.statusText,
        absent: true,
      );
    }
    if (tracking.attendanceStatus == AttendanceStatus.droppedOff) {
      final at = tracking.droppedAt;
      return _Headline(
        title: context.tr('{name} was dropped off', {'name': name}),
        big: at == null ? null : Fmt.time(at),
        detail: tracking.statusText,
      );
    }
    if (trip == null) {
      return _Headline(
        title: context.tr('No trip today'),
        detail: tracking.statusText,
      );
    }
    switch (controller.signal) {
      case BusSignal.live:
        return _Headline(
          title: TrackingText.arrivalTitle(context, tracking),
          big: TrackingText.eta(controller),
        );
      case BusSignal.stale:
        final fix = tracking.lastLocation?.recordedAt;
        return _Headline(
          title: TrackingText.arrivalTitle(context, tracking),
          big: TrackingText.eta(controller),
          note: fix == null
              ? context.tr('Weak GPS signal. The bus may be further along.')
              : context.tr(
                  'Weak GPS signal. The bus may be further along. '
                  'Last position at {time}.',
                  {'time': Fmt.time(fix)},
                ),
        );
      case BusSignal.unavailable:
        return _Headline(
          title: TrackingText.arrivalTitle(context, tracking),
          big: TrackingText.eta(controller),
          note: context.tr(
            'No location from the van yet. The map shows '
            'home and school until the first position arrives.',
          ),
          noteTone: StatusTone.neutral,
        );
      case null:
        break;
    }
    return switch (trip.status) {
      TripStatus.scheduled => _Headline(
        title: context.tr('The trip has not started. It starts at'),
        big: trip.scheduledStart?.format() ?? '—',
        detail: tracking.statusText,
      ),
      TripStatus.completed => _Headline(
        title: context.tr('Trip finished'),
        big: trip.completedAt == null ? null : Fmt.time(trip.completedAt!),
        detail: tracking.statusText,
      ),
      TripStatus.cancelled => _Headline(
        title: context.tr('Trip cancelled'),
        detail: tracking.statusText,
      ),
      _ => _Headline(
        title: context.tr('Trip today'),
        detail: tracking.statusText,
      ),
    };
  }
}

/// What the coloured markers on the map mean.
class _Legend extends StatelessWidget {
  const _Legend({required this.vanIsLive});

  final bool vanIsLive;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        _LegendItem(
          color: vanIsLive ? AppColors.primaryTeal : palette.neutral,
          label: context.tr('Bus'),
        ),
        _LegendItem(color: AppColors.coral, label: context.tr('Home')),
        _LegendItem(color: AppColors.deepTeal, label: context.tr('School')),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.white24),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// The driver's name and vehicle with the call button.
class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.tracking, required this.child});

  final Tracking tracking;
  final Student child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final assignment = tracking.assignment ?? child.assignment;
    final name =
        tracking.trip?.driverName ??
        assignment?.driverName ??
        context.tr('Driver');
    final phone = tracking.trip?.driverPhone ?? assignment?.driverPhone;
    final vehicle = [
      assignment?.vehicleRegistrationNo ?? tracking.trip?.vehicleRegistrationNo,
      assignment?.vehicleModel,
    ].whereType<String>().join(' · ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.field,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          InitialsAvatar(name: name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.titleSmall),
                if (vehicle.isNotEmpty) Text(vehicle, style: theme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CallButton(phone: phone, name: Fmt.firstName(name)),
        ],
      ),
    );
  }
}
