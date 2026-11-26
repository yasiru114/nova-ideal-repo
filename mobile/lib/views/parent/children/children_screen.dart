import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';

/// "My children": every child on the account, each opening its profile.
class ChildrenScreen extends StatelessWidget {
  const ChildrenScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChildrenController>();
    return AppPage(
      title: context.tr('My children'),
      bottomBar: PrimaryButton(
        label: context.tr('Add a child'),
        icon: Icons.add_rounded,
        onPressed: () => Navigator.of(context).pushNamed(Routes.childAdd),
      ),
      body: AsyncBody(
        loading: controller.loading,
        loaded: controller.loaded,
        error: controller.error,
        onRetry: context.read<ChildrenController>().load,
        isEmpty: controller.children.isEmpty,
        empty: EmptyState(
          icon: Icons.child_care_rounded,
          title: context.tr('No children yet'),
          message: context.tr(
            'Add your child to find a school van and '
            'follow every trip.',
          ),
        ),
        builder: (context) => ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: controller.children.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) =>
              ChildCard(child: controller.children[index]),
        ),
      ),
    );
  }
}

/// A child's row: name, school and whether a driver is assigned.
class ChildCard extends StatelessWidget {
  const ChildCard({super.key, required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return AppCard(
      onTap: () =>
          Navigator.of(context)
              .pushNamed(Routes.childProfile, arguments: child.id),
      child: Row(
        children: [
          InitialsAvatar(name: child.fullName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(child.fullName, style: theme.titleSmall),
                if (child.school != null)
                  Text(child.school!.name, style: theme.bodySmall),
                const SizedBox(height: 6),
                StatusChip(
                  label: child.hasDriver
                      ? context.tr('Driver: {name}', {
                          'name': child.assignment?.driverName ?? '',
                        })
                      : context.tr('No driver yet'),
                  tone: child.hasDriver
                      ? StatusTone.success
                      : StatusTone.warning,
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
        ],
      ),
    );
  }
}
