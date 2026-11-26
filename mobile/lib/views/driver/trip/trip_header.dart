import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/buttons.dart';
import 'sos_button.dart';

/// The deep-teal top of the handover and school drop-off screens: Back,
/// where the driver is (a small line and a large one), and the SOS
/// button.
class TripHeader extends StatelessWidget {
  const TripHeader({
    super.key,
    required this.tripId,
    required this.title,
    this.overline,
    this.subtitle,
  });

  final int tripId;

  /// The large line: the school or the child.
  final String title;

  /// The small line above it, for example "SCHOOL DROP-OFF".
  final String? overline;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return Material(
      color: palette.hero,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SquareIconButton(
                icon: Icons.arrow_back_ios_new_rounded,
                label: context.tr('Back'),
                background: Colors.white.withValues(alpha: 0.14),
                foreground: Colors.white,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (overline != null)
                        Text(
                          overline!.toUpperCase(),
                          style: theme.labelMedium?.copyWith(
                            color: palette.onHero.withValues(alpha: 0.85),
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.titleLarge?.copyWith(
                          color: palette.onHero,
                          height: 1.2,
                        ),
                      ),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            subtitle!,
                            style: theme.bodyMedium?.copyWith(
                              color: palette.onHero.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SosButton(tripId: tripId),
            ],
          ),
        ),
      ),
    );
  }
}
