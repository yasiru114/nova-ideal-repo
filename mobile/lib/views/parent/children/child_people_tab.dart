import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student.dart';
import '../../common/dialogs.dart';
import '../../common/status_chip.dart';
import 'pickup_people_list.dart';
import 'pickup_person_sheet.dart';

/// The Pickup people tab: the adults allowed to receive the child at the
/// afternoon drop-off.
class ChildPeopleTab extends StatelessWidget {
  const ChildPeopleTab({super.key, required this.child});

  final Student child;

  Future<void> _removePerson(BuildContext context, PickupPerson person) async {
    final controller = context.read<ChildrenController>();
    final confirmed = await confirmDialog(
      context,
      title: context.tr('Remove {name}?', {'name': person.name}),
      message: context.tr(
        'The driver will no longer hand {child} to this '
        'person.',
        {'child': child.firstName},
      ),
      confirmLabel: context.tr('Remove'),
      danger: true,
    );
    if (!confirmed) return;
    final result = await controller.removePickupPerson(child.id, person.id);
    if (!context.mounted) return;
    if (result.error != null) showApiErrorSnack(context, result.error!);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          context.tr('Who can pick up {name}', {'name': child.firstName}),
          style: theme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          context.tr(
            'At the afternoon drop-off the driver sees this list and '
            'records who received {name}.',
            {'name': child.firstName},
          ),
          style: theme.bodySmall,
        ),
        const SizedBox(height: 12),
        InfoBanner(
          icon: Icons.verified_user_outlined,
          message: context.tr(
            'You are told the name of the adult as soon as {name} is '
            'handed over.',
            {'name': child.firstName},
          ),
        ),
        const SizedBox(height: 14),
        if (child.pickupPeople.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              context.tr('Nobody has been added yet.'),
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
        for (final person in child.pickupPeople)
          PickupPersonTile(
            name: person.name,
            relation: person.relation,
            phone: person.phone,
            onRemove: () => _removePerson(context, person),
          ),
        AddPersonButton(
          onTap: () => showPickupPersonSheet(
            context,
            onSubmit: (person) async {
              final result = await context
                  .read<ChildrenController>()
                  .addPickupPerson(child.id, person);
              return result.error;
            },
          ),
        ),
      ],
    );
  }
}
