import 'package:material_ui/material_ui.dart';

import '../../core/formatters/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// A circle with a person's initials, used wherever a photo would be.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.onHero = false,
  });

  final String? name;
  final double size;

  /// On a deep-teal card the avatar is drawn light on dark.
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onHero ? Colors.white.withValues(alpha: 0.16) : palette.soft,
          shape: BoxShape.circle,
        ),
        child: Text(
          Fmt.initials(name),
          style: TextStyle(
            color: onHero ? Colors.white : palette.onSoft,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.36,
          ),
        ),
      ),
    );
  }
}

/// One choice in a list where exactly one can be picked (role, bank,
/// which trip). Shows a radio mark; a disabled tile says
/// why in [note].
class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.note,
    this.noteIsWarning = false,
    this.leading,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;

  /// A second line such as "Until 06:00 · 4 h 12 min left".
  final String? note;
  final bool noteIsWarning;
  final Widget? leading;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final borderColor = selected ? palette.link : palette.border;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      button: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: Material(
          color: selected ? palette.soft : palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
            side: BorderSide(color: borderColor, width: selected ? 1.5 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.titleSmall?.copyWith(
                              fontSize: 15,
                              color: selected ? palette.onSoft : palette.text,
                            ),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                subtitle!,
                                style: theme.bodySmall?.copyWith(
                                  color: selected
                                      ? palette.onSoft
                                      : palette.textSecondary,
                                ),
                              ),
                            ),
                          if (note != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                note!,
                                style: theme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: noteIsWarning
                                      ? palette.danger
                                      : (selected
                                            ? palette.onSoft
                                            : palette.textSecondary),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: selected ? palette.link : palette.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pill that can be switched on: filter chips, reason chips, the child
/// switcher.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.dark = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;

  /// The dark pill used for the one stronger choice ("Talk to an admin").
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final Color background;
    final Color foreground;
    if (dark) {
      background = palette.hero;
      foreground = palette.onHero;
    } else if (selected) {
      background = palette.primary;
      foreground = Colors.white;
    } else {
      background = palette.card;
      foreground = palette.text;
    }
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: background,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected || dark ? background : palette.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Padding(
              padding: EdgeInsets.only(
                left: leading == null ? 16 : 8,
                right: 16,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 8)],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of equal segments where one is selected (sort order, plan, theme).
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.neutralSoft,
        borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
      ),
      child: Row(
        children: [
          for (final value in values)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                child: Material(
                  color: value == selected ? palette.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: value == selected ? null : () => onChanged(value),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Text(
                            labelOf(value),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: value == selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: value == selected
                                  ? palette.link
                                  : palette.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A settings-style row: icon, title, optional value and a chevron.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.icon,
    required this.title,
    this.value,
    this.onTap,
    this.danger = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = danger ? palette.danger : palette.text;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 22, color: danger ? color : palette.link),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ),
              if (value != null)
                Flexible(
                  child: Text(
                    value!,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              if (trailing != null)
                trailing!
              else if (onTap != null && !danger)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: palette.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
