import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/school.dart';
import '../../common/state_views.dart';

/// Opens the list of schools NovaSys serves (from `GET /api/schools`) and
/// returns the one that was tapped.
Future<School?> showSchoolPicker(BuildContext context) {
  return showModalBottomSheet<School>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _SchoolPickerSheet(),
  );
}

class _SchoolPickerSheet extends StatefulWidget {
  const _SchoolPickerSheet();

  @override
  State<_SchoolPickerSheet> createState() => _SchoolPickerSheetState();
}

class _SchoolPickerSheetState extends State<_SchoolPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChildrenController>();
    final theme = Theme.of(context).textTheme;
    final query = _query.trim().toLowerCase();
    final schools = [
      for (final school in controller.schools)
        if (query.isEmpty ||
            school.name.toLowerCase().contains(query) ||
            (school.address ?? '').toLowerCase().contains(query))
          school,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  context.tr('Choose the school'),
                  style: theme.titleLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: context.tr('Search schools'),
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(child: _body(context, controller, schools)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    ChildrenController controller,
    List<School> schools,
  ) {
    if (controller.schoolsLoading && controller.schools.isEmpty) {
      return Center(
        child: Semantics(
          label: context.tr('Loading'),
          child: const CircularProgressIndicator(),
        ),
      );
    }
    if (controller.schoolsError != null && controller.schools.isEmpty) {
      return SingleChildScrollView(
        child: ErrorState(
          error: controller.schoolsError!,
          onRetry: () =>
              context.read<ChildrenController>().loadSchools(force: true),
        ),
      );
    }
    if (schools.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.school_outlined,
          title: controller.schools.isEmpty
              ? context.tr('No schools yet')
              : context.tr('No school matches your search'),
          message: context.tr(
            'If your school is missing, ask NovaSys '
            'support to add it.',
          ),
        ),
      );
    }
    final palette = context.palette;
    return ListView.separated(
      itemCount: schools.length,
      separatorBuilder: (_, _) => Divider(color: palette.border),
      itemBuilder: (context, index) {
        final school = schools[index];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: Icon(Icons.school_rounded, color: palette.link),
          title: Text(
            school.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: school.address == null ? null : Text(school.address!),
          onTap: () => Navigator.of(context).pop(school),
        );
      },
    );
  }
}
