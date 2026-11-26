import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student.dart';
import '../../common/app_card.dart';
import '../../common/app_map.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../../common/status_chip.dart';
import '../../common/call_button.dart';

/// The Details tab of a child's profile: school and pickup point, the
/// driver, and the actions for this child.
class ChildDetailsTab extends StatelessWidget {
  const ChildDetailsTab({super.key, required this.child});

  final Student child;

  Future<void> _remove(BuildContext context) async {
    final controller = context.read<ChildrenController>();
    final navigator = Navigator.of(context);
    final confirmed = await confirmDialog(
      context,
      title: context.tr('Remove {name}?', {'name': child.firstName}),
      message: context.tr(
        'The profile, health notes and pickup people are '
        'deleted. This cannot be undone.',
      ),
      confirmLabel: context.tr('Remove'),
      danger: true,
    );
    if (!confirmed) return;
    final result = await controller.remove(child.id);
    if (!context.mounted) return;
    final error = result.error;
    if (error != null) {
      // The server refuses while the child has a driver and says why.
      await messageDialog(
        context,
        title: context.tr('{name} cannot be removed', {
          'name': child.firstName,
        }),
        message: context.errorMessage(error),
      );
      return;
    }
    if (!result.ok) return;
    showSuccessSnack(
      context,
      context.tr('{name} was removed', {'name': child.firstName}),
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<ChildrenController>().busy;
    final point = child.pickupPoint;
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AppCard(
          child: Column(
            children: [
              DetailRow(
                label: context.tr('Date of birth'),
                value: child.dateOfBirth == null
                    ? context.tr('Not given')
                    : Fmt.date(child.dateOfBirth),
              ),
              DetailRow(
                label: context.tr('Grade'),
                value: (child.grade ?? '').isEmpty
                    ? context.tr('Not given')
                    : child.grade!,
              ),
              DetailRow(
                label: context.tr('School'),
                value: child.school?.name ?? context.tr('Not given'),
              ),
              DetailRow(
                label: context.tr('Pickup address'),
                value: (child.pickupAddress ?? '').isEmpty
                    ? context.tr('Not given')
                    : child.pickupAddress!,
              ),
            ],
          ),
        ),
        if (point != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 160,
              child: AppMap(
                key: ValueKey(point),
                center: point,
                zoom: 16,
                interactive: false,
                pins: [MapPin(point: point, kind: MapPinKind.home)],
                semanticLabel: context.tr('Map of the pickup point'),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        SectionHeader(title: context.tr('Driver')),
        const SizedBox(height: 4),
        _DriverSection(child: child),
        const SizedBox(height: 16),
        SecondaryButton(
          label: context.tr('Trip history'),
          icon: Icons.calendar_month_rounded,
          onPressed: () =>
              Navigator.of(context)
                  .pushNamed(Routes.attendance, arguments: child.id),
        ),
        const SizedBox(height: 4),
        Center(
          child: TextButton(
            onPressed: busy ? null : () => _remove(context),
            style: TextButton.styleFrom(foregroundColor: palette.danger),
            child: Text(context.tr('Remove this child')),
          ),
        ),
      ],
    );
  }
}

class _DriverSection extends StatelessWidget {
  const _DriverSection({required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final assignment = child.assignment;
    final theme = Theme.of(context).textTheme;
    if (assignment == null) {
      final pending = context.watch<RequestsController>().pendingFor(child.id);
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pending == null
                  ? context.tr('No driver yet')
                  : context.tr('Request sent to {driver}', {
                      'driver': pending.driverName ?? context.tr('the driver'),
                    }),
              style: theme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              pending == null
                  ? context.tr(
                      'Find a verified driver who serves this '
                      'school.',
                    )
                  : context.tr('Waiting for the driver to answer.'),
              style: theme.bodySmall,
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: pending == null
                  ? context.tr('Find driver')
                  : context.tr('View request'),
              onPressed: () => pending == null
                  ? Navigator.of(context)
                        .pushNamed(Routes.findDriver, arguments: child.id)
                  : Navigator.of(context)
                        .pushNamed(Routes.requestStatus, arguments: pending.id),
            ),
          ],
        ),
      );
    }
    final driverId = assignment.driverId;
    return AppCard(
      onTap: driverId == null
          ? null
          : () => Navigator.of(context).pushNamed(
              Routes.driverProfile,
              arguments: DriverArgs(driverId: driverId, studentId: child.id),
            ),
      child: Column(
        children: [
          Row(
            children: [
              InitialsAvatar(name: assignment.driverName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(assignment.driverName ?? '', style: theme.titleSmall),
                    Text(
                      [
                        assignment.vehicleRegistrationNo,
                        assignment.vehicleModel,
                      ].whereType<String>().join(' · '),
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              CallButton(
                phone: assignment.driverPhone,
                name: assignment.driverName,
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Side by side when there is room; on a narrow screen (or with
          // large text) the fee moves to its own line.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                StatusChip(
                  label: context.tr(Labels.plan(assignment.plan)),
                  tone: StatusTone.info,
                ),
                Text(
                  context.tr('{amount} / month', {
                    'amount': Fmt.moneyShort(assignment.monthlyFee),
                  }),
                  style: theme.titleSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
