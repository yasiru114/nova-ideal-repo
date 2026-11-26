import 'package:material_ui/material_ui.dart';

import '../../../models/directions.dart';

/// The arrow for one step of the directions.
///
/// The server sends each step with the kind of manoeuvre (`turn`,
/// `roundabout`, `arrive` ...) and its direction (`left`, `slight
/// right`, `uturn` ...); see docs/CLIENT_GUIDE.md, section 5a.
IconData maneuverIcon(DirectionStep step) {
  final toLeft = (step.modifier ?? '').contains('left');
  final toRight = (step.modifier ?? '').contains('right');
  switch (step.maneuver) {
    case 'arrive':
      return Icons.place_rounded;
    case 'depart':
      return Icons.straight_rounded;
    case 'roundabout' ||
        'rotary' ||
        'roundabout turn' ||
        'exit roundabout' ||
        'exit rotary':
      // Traffic keeps left in Sri Lanka, so a roundabout turns clockwise.
      return Icons.roundabout_left_rounded;
    case 'merge':
      return Icons.merge_rounded;
    case 'fork':
      if (toLeft) return Icons.fork_left_rounded;
      if (toRight) return Icons.fork_right_rounded;
    case 'on ramp' || 'off ramp':
      if (toLeft) return Icons.ramp_left_rounded;
      if (toRight) return Icons.ramp_right_rounded;
  }
  return switch (step.modifier) {
    'left' => Icons.turn_left_rounded,
    'right' => Icons.turn_right_rounded,
    'slight left' => Icons.turn_slight_left_rounded,
    'slight right' => Icons.turn_slight_right_rounded,
    'sharp left' => Icons.turn_sharp_left_rounded,
    'sharp right' => Icons.turn_sharp_right_rounded,
    'uturn' => Icons.u_turn_right_rounded,
    _ => Icons.straight_rounded,
  };
}
