import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// The meaning of a status; it decides the colour pair.
enum StatusTone { success, warning, danger, info, neutral }

/// The foreground and background colours for a [StatusTone].
({Color foreground, Color background}) toneColors(
  AppPalette palette,
  StatusTone tone,
) {
  return switch (tone) {
    StatusTone.success => (
      foreground: palette.success,
      background: palette.successSoft,
    ),
    StatusTone.warning => (
      foreground: palette.warning,
      background: palette.warningSoft,
    ),
    StatusTone.danger => (
      foreground: palette.danger,
      background: palette.dangerSoft,
    ),
    StatusTone.info => (foreground: palette.onSoft, background: palette.soft),
    StatusTone.neutral => (
      foreground: palette.neutral,
      background: palette.neutralSoft,
    ),
  };
}

/// A small coloured label such as "Pending" or "Paid". The status is
/// always written out, so it never depends on colour alone.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.tone = StatusTone.neutral,
    this.icon,
    this.dot = false,
  });

  final String label;
  final StatusTone tone;
  final IconData? icon;

  /// Shows a small filled circle before the label ("● Live").
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(context.palette, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: colors.foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 14, color: colors.foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: colors.foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tinted note with an icon: information, a warning or an error.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.tone = StatusTone.info,
    this.icon,
    this.title,
    this.action,
  });

  final String message;
  final StatusTone tone;
  final IconData? icon;
  final String? title;

  /// An optional button shown under the message.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(context.palette, tone);
    final defaultIcon = switch (tone) {
      StatusTone.success => Icons.check_circle_outline,
      StatusTone.warning => Icons.warning_amber_rounded,
      StatusTone.danger => Icons.error_outline,
      StatusTone.info => Icons.info_outline,
      StatusTone.neutral => Icons.info_outline,
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? defaultIcon, size: 20, color: colors.foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      title!,
                      style: TextStyle(
                        color: colors.foreground,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                Text(
                  message,
                  style: TextStyle(
                    color: colors.foreground,
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The amber badge on every payment screen: nothing here is real money.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return StatusChip(
      label: label.toUpperCase(),
      tone: StatusTone.warning,
      icon: Icons.science_outlined,
    );
  }
}
