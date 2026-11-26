import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// The round SOS button that must be held down before it acts.
///
/// A ring fills around it while the finger stays on it. Letting go early
/// empties the ring and nothing is sent, so a bump in a moving van cannot
/// raise an alert. A screen reader cannot "hold", so for it the button
/// acts on the long-press action, which is just as deliberate.
class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.duration,
    required this.onHeld,
    required this.semanticLabel,
    this.enabled = true,
    this.busy = false,
    this.size = 196,
  });

  /// How long the button must be held.
  final Duration duration;

  /// Called once, when the button was held for the whole [duration].
  final VoidCallback onHeld;
  final String semanticLabel;
  final bool enabled;

  /// True while the alert is being sent: a spinner replaces the label.
  final bool busy;

  /// The diameter, ring included.
  final double size;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener(_onStatus);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  bool get _usable => widget.enabled && !widget.busy;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _progress.reset();
    widget.onHeld();
  }

  void _press() {
    if (_usable) _progress.forward(from: 0);
  }

  void _release() {
    if (_progress.isAnimating) _progress.reset();
  }

  @override
  Widget build(BuildContext context) {
    final usable = _usable;
    return Semantics(
      button: true,
      enabled: usable,
      label: widget.semanticLabel,
      onLongPress: usable ? widget.onHeld : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => _press(),
        onTapUp: (_) => _release(),
        onTapCancel: _release,
        child: Opacity(
          opacity: widget.enabled ? 1 : 0.45,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: AnimatedBuilder(
              animation: _progress,
              builder: (context, child) => Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: _progress.value,
                      strokeWidth: 10,
                      color: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child!,
                ],
              ),
              child: Container(
                width: widget.size - 30,
                height: widget.size - 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                ),
                child: widget.busy
                    ? const SizedBox(
                        width: 40,
                        height: 40,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 4,
                        ),
                      )
                    : const Text(
                        'SOS',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 46,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
