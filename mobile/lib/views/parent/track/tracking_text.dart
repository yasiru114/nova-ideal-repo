import 'package:flutter/widgets.dart';

import '../../../controllers/tracking_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../models/enums.dart';
import '../../../models/tracking.dart';
import '../../common/status_chip.dart';

/// The words the Home card and the Track tab use for the state of a trip.
/// Kept in one place so both always say the same thing.
class TrackingText {
  const TrackingText._();

  /// "8s ago" or "2 min ago".
  static String age(BuildContext context, int seconds) => seconds < 60
      ? context.tr('{n}s ago', {'n': seconds})
      : context.tr('{n} min ago', {'n': seconds ~/ 60});

  /// The pill on the map: live, stale or no position yet. These three are
  /// worded and coloured differently on purpose, so an old position can
  /// never be mistaken for a live one.
  static String signalLabel(BuildContext context, TrackingController c) {
    final seconds = c.secondsSinceFix ?? 0;
    return switch (c.signal) {
      BusSignal.live => context.tr('Live · {age}', {
        'age': age(context, seconds),
      }),
      BusSignal.stale => context.tr('Updated {age}', {
        'age': age(context, seconds),
      }),
      BusSignal.unavailable => context.tr('Location unavailable'),
      null => '',
    };
  }

  static StatusTone signalTone(BusSignal? signal) => switch (signal) {
    BusSignal.live => StatusTone.success,
    BusSignal.stale => StatusTone.warning,
    BusSignal.unavailable || null => StatusTone.neutral,
  };

  /// The arrival time: exact when live, "about" (~) when the position is
  /// old, a dash when there is nothing to base it on.
  static String eta(TrackingController c) {
    final eta = c.eta;
    if (eta == null || c.signal == BusSignal.unavailable) return '—';
    final time = Fmt.time(eta);
    return c.signal == BusSignal.stale ? '~$time' : time;
  }

  /// The short state shown as a pill on the Home status card.
  static (String, StatusTone) state(
    BuildContext context,
    TrackingController c,
  ) {
    final tracking = c.tracking;
    if (tracking == null) return ('', StatusTone.neutral);
    final attendance = tracking.attendanceStatus;
    if (attendance == AttendanceStatus.absent) {
      return (context.tr('Marked absent'), StatusTone.warning);
    }
    if (attendance == AttendanceStatus.droppedOff) {
      return (context.tr('Dropped off'), StatusTone.success);
    }
    switch (c.signal) {
      case BusSignal.live:
        return (
          attendance == AttendanceStatus.boarded
              ? context.tr('On the van · live')
              : context.tr('Van on the way · live'),
          StatusTone.success,
        );
      case BusSignal.stale:
        return (signalLabel(context, c), StatusTone.warning);
      case BusSignal.unavailable:
        return (context.tr('Location unavailable'), StatusTone.neutral);
      case null:
        break;
    }
    final trip = tracking.trip;
    if (trip == null) return (context.tr('No trip today'), StatusTone.neutral);
    return switch (trip.status) {
      TripStatus.scheduled => (
        context.tr('Starts at {time}', {
          'time': trip.scheduledStart?.format() ?? '—',
        }),
        StatusTone.info,
      ),
      TripStatus.completed => (context.tr('Trip finished'), StatusTone.neutral),
      TripStatus.cancelled => (context.tr('Trip cancelled'), StatusTone.danger),
      _ => (context.tr('Trip today'), StatusTone.info),
    };
  }

  /// "Sanuli arrives at school", "Van arrives at your home" ...
  static String arrivalTitle(BuildContext context, Tracking tracking) {
    final name = Fmt.firstName(tracking.studentName);
    final toSchool = tracking.childStop?.isSchool ?? true;
    final onBoard = tracking.attendanceStatus == AttendanceStatus.boarded;
    if (onBoard) {
      return toSchool
          ? context.tr('{name} arrives at school', {'name': name})
          : context.tr('{name} arrives home', {'name': name});
    }
    return toSchool
        ? context.tr('Van arrives at school to collect {name}', {'name': name})
        : context.tr('Van arrives at your home');
  }
}
