import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_students_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/assignment.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/call_button.dart';
import '../../common/choices.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../widgets/counts.dart';

/// "My students": every child who holds a seat in the van, with the
/// parent to call.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen>
    with LoadOnStart<StudentsScreen> {
  @override
  void onStart() => context.read<DriverStudentsController>().load();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverStudentsController>();
    final students = controller.students;
    return AppPage(
      title: context.tr('My students'),
      subtitle: controller.loaded
          ? studentCount(context, students.length)
          : null,
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.of(context).pushNamed(Routes.driverRoute),
          icon: const Icon(Icons.route_outlined, size: 20),
          label: Text(context.tr('My route')),
        ),
      ],
      body: AsyncBody(
        loading: controller.loading,
        loaded: controller.loaded,
        error: controller.error,
        onRetry: context.read<DriverStudentsController>().load,
        skeleton: const SkeletonList(count: 5),
        isEmpty: students.isEmpty,
        empty: EmptyState(
          icon: Icons.groups_outlined,
          title: context.tr('No students yet'),
          message: context.tr(
            'A child appears here after you approve their seat request.',
          ),
        ),
        builder: (context) => ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          itemCount: students.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) =>
              _StudentCard(student: students[index]),
        ),
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.student});

  final Assignment student;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: student.studentName, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(student.studentName ?? '', style: theme.titleMedium),
                    Text(
                      [
                        if ((student.grade ?? '').isNotEmpty) student.grade!,
                        if ((student.schoolName ?? '').isNotEmpty)
                          student.schoolName!,
                      ].join(' · '),
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              CallButton(
                phone: student.parentPhone,
                name: student.parentName ?? context.tr('Parent'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DetailRow(
            label: context.tr('Trips'),
            value: context.tr(Labels.plan(student.plan)),
          ),
          DetailRow(
            label: context.tr('Pickup address'),
            value: student.pickupAddress ?? '—',
          ),
          DetailRow(
            label: context.tr('Distance · fee'),
            value: context.tr('{distance} · {amount} / month', {
              'distance': Fmt.km(student.distanceKm),
              'amount': Fmt.moneyShort(student.monthlyFee),
            }),
          ),
          if ((student.parentName ?? '').isNotEmpty)
            DetailRow(label: context.tr('Parent'), value: student.parentName!),
          if (student.startDate != null)
            DetailRow(
              label: context.tr('With you since'),
              value: Fmt.date(student.startDate),
            ),
        ],
      ),
    );
  }
}
