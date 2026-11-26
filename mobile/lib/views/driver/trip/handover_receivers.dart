import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_text_field.dart';
import '../../common/call_button.dart';
import '../../common/choices.dart';
import '../../common/status_chip.dart';

/// The choice the driver makes at the door: which adult is receiving the
/// child. The parent comes first, then the people the parent listed, then
/// "Someone else" with a field for that adult's name.
class HandoverReceivers extends StatelessWidget {
  const HandoverReceivers({
    super.key,
    required this.entry,
    required this.selected,
    required this.onChoose,
    required this.otherName,
    required this.onOtherNameChanged,
    this.error,
  });

  /// The value of [selected] when the adult is not on the family's list.
  static const String someoneElse = '\u0000someone-else';

  /// The longest name the server accepts.
  static const int _maxNameLength = 120;

  final RosterEntry entry;

  /// The name of the chosen adult, [someoneElse], or null.
  final String? selected;
  final ValueChanged<String> onChoose;
  final TextEditingController otherName;
  final VoidCallback onOtherNameChanged;

  /// Shown under the list: nothing chosen yet, or the server's refusal.
  final String? error;

  /// The adult chosen when the screen opens. A family that listed nobody
  /// leaves the parent as the only adult the driver knows of, so the
  /// parent starts chosen; with no name at all the driver types one. With
  /// several people on the list the driver has to choose.
  static String? startingChoice(RosterEntry entry) {
    final parent = (entry.parentName ?? '').trim();
    final others = entry.pickupPeople.where((p) => p.name.trim() != parent);
    if (others.isNotEmpty) return null;
    return parent.isEmpty ? someoneElse : parent;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final parent = (entry.parentName ?? '').trim();
    final others = [
      for (final person in entry.pickupPeople)
        if (person.name.trim() != parent) person,
    ];
    // The parent's own entry in the list says how they are related.
    final parentRelation = [
      for (final person in entry.pickupPeople)
        if (person.name.trim() == parent && (person.relation ?? '').isNotEmpty)
          person.relation!,
    ].firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (parent.isNotEmpty)
          _PersonTile(
            name: parent,
            relation: parentRelation ?? context.tr('Parent'),
            selected: selected == parent,
            onTap: () => onChoose(parent),
          ),
        for (final person in others)
          _PersonTile(
            name: person.name,
            relation: person.relation,
            selected: selected == person.name,
            onTap: () => onChoose(person.name),
          ),
        _PersonTile(
          name: context.tr('Someone else'),
          relation: context.tr('Not on the family\'s list'),
          selected: selected == someoneElse,
          onTap: () => onChoose(someoneElse),
          showInitials: false,
        ),
        if (selected == someoneElse) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 10),
            child: AppTextField(
              label: context.tr('Name of the adult'),
              controller: otherName,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                LengthLimitingTextInputFormatter(_maxNameLength),
              ],
              onChanged: (_) => onOtherNameChanged(),
            ),
          ),
          InfoBanner(
            tone: StatusTone.warning,
            icon: Icons.shield_outlined,
            title: context.tr('Check before you hand over'),
            message: parent.isEmpty
                ? context.tr(
                    'The family did not name this adult. Call the parent '
                    'first if you are not sure.',
                  )
                : context.tr(
                    'The family did not name this adult. Call {parent} '
                    'first if you are not sure.',
                    {'parent': parent},
                  ),
            action: (entry.parentPhone ?? '').trim().isEmpty
                ? null
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => placeCall(context, entry.parentPhone),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.warning,
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(Icons.call_rounded, size: 20),
                      label: Text(context.tr('Call the parent')),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
        ],
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: theme.bodyMedium?.copyWith(
                  color: palette.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One adult who may receive the child.
class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.name,
    required this.relation,
    required this.selected,
    required this.onTap,
    this.showInitials = true,
  });

  final String name;
  final String? relation;
  final bool selected;
  final VoidCallback onTap;
  final bool showInitials;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OptionTile(
        title: name,
        subtitle: (relation ?? '').isEmpty ? null : relation,
        selected: selected,
        onTap: onTap,
        leading: showInitials
            ? InitialsAvatar(name: name, size: 40)
            : Icon(
                Icons.person_add_alt_outlined,
                size: 28,
                color: context.palette.textSecondary,
              ),
      ),
    );
  }
}
