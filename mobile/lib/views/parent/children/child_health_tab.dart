import 'package:material_ui/material_ui.dart';

import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/status_chip.dart';
import '../../common/call_button.dart';

/// The Health tab of a child's profile.
class ChildHealthTab extends StatelessWidget {
  const ChildHealthTab({super.key, required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final hasContact =
        (child.emergencyContactName ?? '').isNotEmpty ||
        (child.emergencyContactPhone ?? '').isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        InfoBanner(
          icon: Icons.lock_outline_rounded,
          message: context.tr(
            "Only {name}'s driver and NovaSys admins can "
            'see this.',
            {'name': child.firstName},
          ),
        ),
        const SizedBox(height: 12),
        _NoteCard(
          icon: Icons.warning_amber_rounded,
          title: context.tr('Allergies'),
          text: child.allergies,
        ),
        const SizedBox(height: 12),
        _NoteCard(
          icon: Icons.medical_information_outlined,
          title: context.tr('Medical notes'),
          text: child.medicalNotes,
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Emergency contact'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasContact
                          ? [
                                  child.emergencyContactName,
                                  child.emergencyContactPhone,
                                ]
                                .where((part) => (part ?? '').isNotEmpty)
                                .join(' · ')
                          : context.tr('None recorded'),
                    ),
                  ],
                ),
              ),
              if ((child.emergencyContactPhone ?? '').isNotEmpty)
                CallButton(
                  phone: child.emergencyContactPhone,
                  name: child.emergencyContactName,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SecondaryButton(
          label: context.tr('Edit health details'),
          icon: Icons.edit_outlined,
          onPressed: () =>
              Navigator.of(context)
                  .pushNamed(Routes.childEdit, arguments: child.id),
        ),
      ],
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasText = (text ?? '').trim().isNotEmpty;
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: palette.link),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  hasText ? text!.trim() : context.tr('None recorded'),
                  style: TextStyle(
                    color: hasText ? palette.text : palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
