import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// What a filled button is for; it decides the colour.
enum ButtonTone {
  /// The normal action (teal).
  primary,

  /// The one action the screen wants the user to take (coral).
  accent,

  /// Deleting or cancelling something (red).
  danger,
}

/// The main button of a screen. While [busy] it shows a spinner and cannot
/// be pressed, so a form is never sent twice.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.tone = ButtonTone.primary,
    this.expand = true,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final ButtonTone tone;

  /// Fill the available width (the default for form buttons).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // The danger fill is the same red in both themes so that the white
    // label stays readable.
    final background = switch (tone) {
      ButtonTone.primary => palette.primary,
      ButtonTone.accent => palette.coral,
      ButtonTone.danger => AppColors.danger,
    };
    final button = FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: Colors.white,
        // A busy button keeps its colour so the screen does not flicker.
        disabledBackgroundColor: busy
            ? background.withValues(alpha: 0.7)
            : null,
        disabledForegroundColor: busy ? Colors.white : null,
      ),
      child: _ButtonContent(label: label, icon: icon, busy: busy),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// The quieter, outlined button next to or under a [PrimaryButton].
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.danger = false,
    this.color,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool danger;

  /// The colour of the outline and the label, for a button that sits on
  /// a coloured card. The link colour (or red, with [danger]) otherwise.
  final Color? color;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = this.color ?? (danger ? palette.danger : palette.link);
    final button = OutlinedButton(
      onPressed: busy ? null : onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color),
      ),
      child: _ButtonContent(
        label: label,
        icon: icon,
        busy: busy,
        spinnerColor: color,
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.busy,
    this.spinnerColor = Colors.white,
  });

  final String label;
  final IconData? icon;
  final bool busy;
  final Color spinnerColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: spinnerColor,
            ),
          ),
          const SizedBox(width: 10),
        ] else if (icon != null) ...[
          Icon(icon, size: 20),
          const SizedBox(width: 8),
        ],
        // Flexible lets a long label wrap instead of overflowing.
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
  }
}

/// The rounded-square icon button used for Back and for map controls.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.background,
    this.foreground,
  });

  final IconData icon;

  /// Read by screen readers and shown as a tooltip.
  final String label;
  final VoidCallback? onPressed;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      // A button of its own for a screen reader, also when it sits in a
      // row next to a heading.
      container: true,
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: AppSizes.tapTarget,
            height: AppSizes.tapTarget,
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: background ?? palette.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.border),
                ),
                child: Icon(icon, size: 20, color: foreground ?? palette.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
