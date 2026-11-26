import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/route_plan.dart';
import '../../common/buttons.dart';
import 'phase_strip.dart';
import 'route_map.dart';
import 'stop_timeline.dart';

/// A planned route the way a navigation app shows one before setting
/// off: the map fills the screen, and a panel over its lower part names
/// the two parts of the trip, the totals and every stop in driving order.
/// The panel can be pulled up over the map or pushed down out of its way.
class RouteOverview extends StatefulWidget {
  const RouteOverview({
    super.key,
    required this.plan,
    this.chips = const [],
    this.notices = const [],
    this.below = const [],
  });

  final RoutePlan plan;

  /// More chips after the totals ("Starts 06:15").
  final List<Widget> chips;

  /// Shown above the list of stops.
  final List<Widget> notices;

  /// Shown under the list of stops.
  final List<Widget> below;

  @override
  State<RouteOverview> createState() => _RouteOverviewState();
}

class _RouteOverviewState extends State<RouteOverview> {
  // The share of the height the panel takes: when the screen opens, when
  // it is pushed down and when it is pulled up.
  static const double _resting = 0.46;
  static const double _lowest = 0.18;
  static const double _highest = 0.94;

  final DraggableScrollableController _panel = DraggableScrollableController();
  bool _raised = false;

  @override
  void initState() {
    super.initState();
    _panel.addListener(_onPanelMoved);
  }

  @override
  void dispose() {
    _panel.dispose();
    super.dispose();
  }

  void _onPanelMoved() {
    final raised = _panel.size > _resting + 0.05;
    if (raised != _raised) setState(() => _raised = raised);
  }

  /// The button on the panel does what a drag does, for people who
  /// cannot drag.
  void _toggle() {
    if (!_panel.isAttached) return;
    final size = _raised ? _resting : _highest;
    if (MediaQuery.disableAnimationsOf(context)) {
      _panel.jumpTo(size);
    } else {
      _panel.animateTo(
        size,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fill(
            child: RouteMap(
              plan: plan,
              bottomInset: box.maxHeight * _resting,
            ),
          ),
          // In a browser the panel is dragged with the mouse, which
          // Flutter does not treat as a drag unless it is told to.
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: DraggableScrollableSheet(
              controller: _panel,
              initialChildSize: _resting,
              minChildSize: _lowest,
              maxChildSize: _highest,
              snap: true,
              snapSizes: const [_resting],
              builder: (context, scroll) => _Panel(
                scroll: scroll,
                children: [
                  _PanelTitle(raised: _raised, onToggle: _toggle),
                  PhaseStrip(tripType: plan.tripType),
                  const SizedBox(height: 12),
                  RouteTotals(plan: plan, extra: widget.chips),
                  if (!plan.roadBased) ...[
                    const SizedBox(height: 8),
                    const StraightLinesNotice(),
                  ],
                  for (final notice in widget.notices) ...[
                    const SizedBox(height: 12),
                    notice,
                  ],
                  const SizedBox(height: 10),
                  StopTimeline(plan: plan),
                  ...widget.below,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The white sheet with rounded top corners that lies over the map.
class _Panel extends StatelessWidget {
  const _Panel({required this.scroll, required this.children});

  final ScrollController scroll;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.card,
      elevation: 12,
      shadowColor: const Color(0x40000000),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: children,
      ),
    );
  }
}

/// The grip, the heading and the button that raises or lowers the panel.
class _PanelTitle extends StatelessWidget {
  const _PanelTitle({required this.raised, required this.onToggle});

  final bool raised;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      children: [
        const SizedBox(height: 8),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: palette.border,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  context.tr('Stops in order'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            SquareIconButton(
              icon: raised
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.keyboard_arrow_up_rounded,
              label: raised
                  ? context.tr('Show more of the map')
                  : context.tr('Show more of the list'),
              onPressed: onToggle,
            ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}
