import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../../models/trip_phase.dart';

/// Where one part of a trip stands.
enum _PartState { planned, now, done, next }

_PartState _stateOf(
  TripPhase phase, {
  required bool started,
  TripPhase? current,
}) {
  if (!started) return _PartState.planned;
  if (current == phase) return _PartState.now;
  // No current part means every stop is done.
  return current == null || current.index > phase.index
      ? _PartState.done
      : _PartState.next;
}

/// The state in a word, so it is never told by colour alone.
String _wordFor(BuildContext context, _PartState state, int number) =>
    switch (state) {
      _PartState.planned =>
        number == 1 ? context.tr('First') : context.tr('Then'),
      _PartState.now => context.tr('Now'),
      _PartState.done => context.tr('Done'),
      _PartState.next => context.tr('Next'),
    };

String _spoken(BuildContext context, int number, String label, String word) =>
    context.tr('Part {n} of 2: {name}. {state}', {
      'n': number,
      'name': label,
      'state': word,
    });

/// The two parts of a trip side by side, so that the morning and the
/// afternoon cannot be confused: "1 Pick up at homes, 2 Drop at schools"
/// or "1 Collect at schools, 2 Drop at homes".
class PhaseStrip extends StatelessWidget {
  const PhaseStrip({
    super.key,
    required this.tripType,
    this.current,
    this.started = false,
  });

  final TripType? tripType;

  /// The part that is under way. Null with [started] when every stop is
  /// done.
  final TripPhase? current;

  /// False for a plan (a preview, My route): the parts are then only
  /// named "First" and "Then".
  final bool started;

  @override
  Widget build(BuildContext context) {
    // IntrinsicHeight keeps the two boxes the same height when only one
    // of the names needs a second line.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _box(context, TripPhase.collecting)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: context.palette.textSecondary,
            ),
          ),
          Expanded(child: _box(context, TripPhase.delivering)),
        ],
      ),
    );
  }

  Widget _box(BuildContext context, TripPhase phase) {
    final palette = context.palette;
    final number = phase.index + 1;
    final state = _stateOf(phase, started: started, current: current);
    final label = context.tr(Labels.tripPhase(tripType, phase));
    final word = _wordFor(context, state, number);
    final (Color background, Color foreground) = switch (state) {
      _PartState.now => (palette.hero, palette.onHero),
      _PartState.done => (palette.successSoft, palette.success),
      _PartState.planned => (palette.soft, palette.onSoft),
      _PartState.next => (palette.neutralSoft, palette.textSecondary),
    };
    return Semantics(
      // Each part is read on its own, not run together with the other.
      container: true,
      label: _spoken(context, number, label, word),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            _Number(
              number: number,
              done: state == _PartState.done,
              color: foreground,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    word,
                    style: TextStyle(
                      color: foreground.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The same two parts on one line, for the deep-teal banner of a running
/// trip: the part under way is the white one, a finished part is ticked.
class PhaseLine extends StatelessWidget {
  const PhaseLine({super.key, required this.tripType, required this.current});

  final TripType? tripType;

  /// Null when every stop is done.
  final TripPhase? current;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(child: _chip(context, TripPhase.collecting)),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: Colors.white70,
          ),
        ),
        Flexible(child: _chip(context, TripPhase.delivering)),
      ],
    );
  }

  Widget _chip(BuildContext context, TripPhase phase) {
    final number = phase.index + 1;
    final state = _stateOf(phase, started: true, current: current);
    final label = context.tr(Labels.tripPhase(tripType, phase));
    final now = state == _PartState.now;
    final foreground = now ? AppColors.deepTeal : Colors.white;
    return Semantics(
      container: true,
      label: _spoken(context, number, label, _wordFor(context, state, number)),
      excludeSemantics: true,
      // Shrinks to fit a narrow phone instead of cutting the words.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
          decoration: BoxDecoration(
            color: now ? Colors.white : null,
            borderRadius: BorderRadius.circular(999),
            border: now ? null : Border.all(color: Colors.white38),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Number(
                number: number,
                done: state == _PartState.done,
                color: foreground,
                size: 20,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: foreground,
                  fontWeight: now ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 12.5,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 1 or 2 in a small circle; a tick once that part is done.
class _Number extends StatelessWidget {
  const _Number({
    required this.number,
    required this.done,
    required this.color,
    this.size = 24,
  });

  final int number;
  final bool done;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: done
          ? Icon(Icons.check_rounded, size: size * 0.68, color: color)
          : Text(
              '$number',
              // The circle has a fixed size, so its number must not grow.
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: size * 0.54,
                height: 1,
              ),
            ),
    );
  }
}
