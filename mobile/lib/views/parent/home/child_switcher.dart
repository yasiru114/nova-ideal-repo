import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/student.dart';
import '../../common/choices.dart';

/// The row of child pills on Home and Track. Tapping one changes which
/// child both tabs show.
class ChildSwitcher extends StatelessWidget {
  const ChildSwitcher({
    super.key,
    required this.children,
    required this.selectedId,
    required this.onSelected,
    this.onAdd,
  });

  final List<Student> children;
  final int selectedId;
  final ValueChanged<int> onSelected;

  /// Shows a round "+" button at the end when given.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final child in children) ...[
            ChoicePill(
              label: child.firstName,
              selected: child.id == selectedId,
              leading: InitialsAvatar(
                name: child.fullName,
                size: 32,
                onHero: child.id == selectedId,
              ),
              onTap: () => onSelected(child.id),
            ),
            const SizedBox(width: 8),
          ],
          if (onAdd != null)
            Semantics(
              button: true,
              label: context.tr('Add a child'),
              child: Material(
                color: palette.card,
                shape: CircleBorder(side: BorderSide(color: palette.border)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onAdd,
                  child: SizedBox(
                    width: AppSizes.tapTarget,
                    height: AppSizes.tapTarget,
                    child: Icon(Icons.add_rounded, color: palette.link),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
