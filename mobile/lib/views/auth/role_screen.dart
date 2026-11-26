import 'package:material_ui/material_ui.dart';

import '../../core/routing/routes.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../models/enums.dart';
import '../common/app_top_bar.dart';
import '../common/buttons.dart';
import '../common/choices.dart';

/// "I am a": parent or driver. The choice decides which registration
/// form follows and which side of the app opens after sign-in.
class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});

  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  UserRole _role = UserRole.parent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return AppPage(
      title: context.tr('Create an account'),
      subtitle: context.tr('Step 1 of 2'),
      bottomBar: PrimaryButton(
        label: context.tr('Continue'),
        onPressed: () =>
            Navigator.of(context).pushNamed(Routes.register, arguments: _role),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(context.tr('I am a'), style: theme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            context.tr('Choose how you will use NovaSys.'),
            style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: 20),
          OptionTile(
            title: context.tr('Parent'),
            subtitle: context.tr('Find a van for my child'),
            leading: _RoleIcon(
              icon: Icons.family_restroom_rounded,
              selected: _role == UserRole.parent,
            ),
            selected: _role == UserRole.parent,
            onTap: () => setState(() => _role = UserRole.parent),
          ),
          const SizedBox(height: 12),
          OptionTile(
            title: context.tr('Driver'),
            subtitle: context.tr('I drive a school van'),
            leading: _RoleIcon(
              icon: Icons.airport_shuttle_rounded,
              selected: _role == UserRole.driver,
            ),
            selected: _role == UserRole.driver,
            onTap: () => setState(() => _role = UserRole.driver),
          ),
        ],
      ),
    );
  }
}

class _RoleIcon extends StatelessWidget {
  const _RoleIcon({required this.icon, required this.selected});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: selected ? palette.primary : palette.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: selected ? Colors.white : palette.onSoft),
    );
  }
}
