import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// The white rounded card every list row and panel sits on.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;

  /// Read instead of the content when the whole card is one button.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(AppSizes.cardRadius);
    final card = Material(
      color: color ?? palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: borderColor ?? palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
    if (semanticLabel == null) return card;
    return Semantics(
      // One card, one thing to read: cards in a column are not run
      // together into a single long sentence.
      container: true,
      button: onTap != null,
      label: semanticLabel,
      // The label replaces the content, so the tap is named here too:
      // without it a screen reader could read the card but not press it.
      onTap: onTap,
      excludeSemantics: true,
      child: card,
    );
  }
}

/// The deep-teal card used for the most important thing on a screen
/// (the child's status, the trip summary, the fee).
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: palette.hero,
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: palette.onHero),
        child: IconTheme.merge(
          data: IconThemeData(color: palette.onHero),
          child: child,
        ),
      ),
    );
  }
}

/// A small heading above a group of cards, with an optional action on the
/// right ("See all", "+ Add child").
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.caps = false,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// The small spaced-out capitals used on the Account tab.
  final bool caps;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final style = caps
        ? theme.labelMedium?.copyWith(
            letterSpacing: 0.8,
            fontWeight: FontWeight.w700,
            color: palette.textSecondary,
          )
        : theme.titleMedium;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(caps ? title.toUpperCase() : title, style: style),
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// One "label ...... value" line inside a card.
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.bodyMedium?.copyWith(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: valueColor ?? palette.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
