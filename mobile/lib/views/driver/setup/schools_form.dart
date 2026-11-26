import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/driver_profile.dart';
import '../../../models/school.dart';
import '../../common/app_card.dart';
import '../../common/app_text_field.dart';
import '../../common/buttons.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'form_frame.dart';

/// "Schools & route": the schools the driver travels to and the areas
/// students are picked up from.
class SchoolsForm extends StatefulWidget {
  const SchoolsForm({
    super.key,
    required this.submitLabel,
    required this.onSaved,
    this.onBack,
  });

  final String submitLabel;
  final VoidCallback onSaved;
  final VoidCallback? onBack;

  @override
  State<SchoolsForm> createState() => _SchoolsFormState();
}

class _SchoolsFormState extends State<SchoolsForm>
    with ServerErrors<SchoolsForm> {
  final _area = TextEditingController();
  late List<School> _schools;
  late List<String> _areas;
  bool _schoolsMissing = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<DriverProfileController>().profile;
    _schools = [...?profile?.schools];
    _areas = [...?profile?.pickupAreaList];
  }

  @override
  void dispose() {
    _area.dispose();
    super.dispose();
  }

  Future<void> _addSchools() async {
    final chosen = await showModalBottomSheet<List<School>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SchoolsSheet(selected: _schools),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _schools = chosen;
      _schoolsMissing = false;
    });
    clearFieldError('schoolIds');
  }

  void _addArea() {
    final name = _area.text.trim();
    if (name.isEmpty) return;
    final exists = _areas.any(
      (area) => area.toLowerCase() == name.toLowerCase(),
    );
    setState(() {
      if (!exists) _areas = [..._areas, name];
      _area.clear();
    });
  }

  Future<void> _save() async {
    clearServerErrors();
    // An area that was typed but not added yet still counts.
    _addArea();
    if (_schools.isEmpty) {
      setState(() => _schoolsMissing = true);
      return;
    }
    final result = await context.read<DriverProfileController>().saveProfile(
      DriverProfileInput(
        schoolIds: [for (final school in _schools) school.id],
        pickupAreas: _areas.join(', '),
      ),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
    } else if (result.ok) {
      widget.onSaved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<DriverProfileController>().busy;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final schoolsError = _schoolsMissing
        ? context.tr('Choose at least one school')
        : fieldError('schoolIds');
    return FormFrame(
      submitLabel: widget.submitLabel,
      onSubmit: _save,
      onBack: widget.onBack,
      busy: busy,
      error: formError,
      children: [
        SectionHeader(title: context.tr('Schools you travel to')),
        if (_schools.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              context.tr(
                'Parents only find you when their child goes to one of '
                'your schools.',
              ),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
          ),
        for (final school in _schools)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
              child: Row(
                children: [
                  Icon(Icons.school_rounded, color: palette.link, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(school.name, style: theme.titleSmall),
                  ),
                  IconButton(
                    tooltip: context.tr('Remove {name}', {'name': school.name}),
                    onPressed: () => setState(
                      () => _schools = [
                        for (final other in _schools)
                          if (other.id != school.id) other,
                      ],
                    ),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
          ),
        SecondaryButton(
          label: context.tr('Add school'),
          icon: Icons.add_rounded,
          onPressed: _addSchools,
        ),
        if (schoolsError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              schoolsError,
              style: theme.bodySmall?.copyWith(
                color: palette.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 20),
        SectionHeader(title: context.tr('Areas you pick up from')),
        if (_areas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final area in _areas)
                  InputChip(
                    label: Text(area),
                    deleteButtonTooltipMessage: context.tr('Remove {name}', {
                      'name': area,
                    }),
                    onDeleted: () => setState(
                      () => _areas = [
                        for (final other in _areas)
                          if (other != area) other,
                      ],
                    ),
                  ),
              ],
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: AppTextField(
                label: context.tr('Area'),
                optional: true,
                controller: _area,
                hint: context.tr('For example Rajagiriya'),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                errorText: fieldError('pickupAreas'),
                onChanged: (_) => clearFieldError('pickupAreas'),
                onSubmitted: (_) => _addArea(),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: _addArea,
                child: Text(context.tr('Add area')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        InfoBanner(
          tone: StatusTone.neutral,
          message: context.tr(
            'Parents see these areas on your profile when they look for '
            'a driver.',
          ),
        ),
      ],
    );
  }
}

/// The list of schools NovaSys serves, with a tick on each chosen one.
class _SchoolsSheet extends StatefulWidget {
  const _SchoolsSheet({required this.selected});

  final List<School> selected;

  @override
  State<_SchoolsSheet> createState() => _SchoolsSheetState();
}

class _SchoolsSheetState extends State<_SchoolsSheet> {
  late final Set<int> _ids = {for (final school in widget.selected) school.id};
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<DriverProfileController>().loadSchools();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverProfileController>();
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
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  context.tr('Choose your schools'),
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
              Expanded(child: _list(context, controller, schools)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: PrimaryButton(
                  label: _ids.length == 1
                      ? context.tr('Use 1 school')
                      : context.tr('Use {n} schools', {'n': _ids.length}),
                  onPressed: controller.schools.isEmpty
                      ? null
                      : () => Navigator.of(context).pop([
                          for (final school in controller.schools)
                            if (_ids.contains(school.id)) school,
                        ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    DriverProfileController controller,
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
              context.read<DriverProfileController>().loadSchools(force: true),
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
      separatorBuilder: (_, _) => Divider(height: 1, color: palette.border),
      itemBuilder: (context, index) {
        final school = schools[index];
        final chosen = _ids.contains(school.id);
        return CheckboxListTile(
          value: chosen,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: Text(
            school.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: school.address == null ? null : Text(school.address!),
          onChanged: (value) => setState(() {
            if (value ?? false) {
              _ids.add(school.id);
            } else {
              _ids.remove(school.id);
            }
          }),
        );
      },
    );
  }
}
