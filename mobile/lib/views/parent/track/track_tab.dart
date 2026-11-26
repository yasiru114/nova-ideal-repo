import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../controllers/tracking_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../models/student.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../home/child_switcher.dart';
import 'track_map.dart';
import 'track_sheet.dart';

/// The Track tab: where the school van is for the selected child.
class TrackTab extends StatelessWidget {
  const TrackTab({super.key});

  @override
  Widget build(BuildContext context) {
    final children = context.watch<ChildrenController>();
    final child = children.selected;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Track'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (children.children.length > 1 && child != null) ...[
                  const SizedBox(height: 10),
                  ChildSwitcher(
                    children: children.children,
                    selectedId: child.id,
                    onSelected: context.read<ChildrenController>().select,
                  ),
                ],
              ],
            ),
          ),
          Expanded(child: _body(context, children, child)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    ChildrenController children,
    Student? child,
  ) {
    if (!children.loaded) {
      final error = children.error;
      if (error != null && !children.loading) {
        return ScrollableFill(
          child: ErrorState(
            error: error,
            onRetry: context.read<ChildrenController>().load,
          ),
        );
      }
      return const _MapSkeleton();
    }
    if (child == null) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.map_outlined,
          title: context.tr('Nothing to track yet'),
          message: context.tr(
            'Add your child and find a school van. The van '
            'then appears here on every trip.',
          ),
          actionLabel: context.tr('Add a child'),
          onAction: () => Navigator.of(context).pushNamed(Routes.childAdd),
        ),
      );
    }
    if (!child.hasDriver) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.airport_shuttle_outlined,
          title: context.tr('No driver yet'),
          message: context.tr(
            '{name} does not have a school van yet. Once a '
            'driver accepts your request, you can follow every trip here.',
            {'name': child.firstName},
          ),
          actionLabel: context.tr('Find a driver'),
          onAction: () =>
              Navigator.of(context)
                  .pushNamed(Routes.findDriver, arguments: child.id),
        ),
      );
    }
    return _TrackedChild(child: child);
  }
}

/// The map and the sheet for a child who has a driver.
class _TrackedChild extends StatelessWidget {
  const _TrackedChild({required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TrackingController>();
    final tracking = controller.tracking;
    if (tracking == null || tracking.studentId != child.id) {
      final error = controller.error;
      if (error != null && !controller.loading) {
        return ScrollableFill(
          child: ErrorState(
            error: error,
            onRetry: () => context.read<TrackingController>().watch(child.id),
          ),
        );
      }
      return const _MapSkeleton();
    }
    return Column(
      children: [
        // The map is recreated for another child so it opens on their route.
        Expanded(
          child: TrackMap(key: ValueKey(child.id), child: child),
        ),
        TrackSheet(child: child),
      ],
    );
  }
}

class _MapSkeleton extends StatelessWidget {
  const _MapSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.tr('Loading'),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          children: [
            Expanded(child: SkeletonBox(height: double.infinity, radius: 16)),
            SizedBox(height: 12),
            SkeletonCard(lines: 2, avatar: true),
          ],
        ),
      ),
    );
  }
}
