import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';

/// The red-tinted line with a child's allergies and medical notes. It is
/// large and always visible, because the driver must see it before the
/// child gets on.
class HealthNote extends StatelessWidget {
  const HealthNote({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: context.tr('Health note: {note}', {'note': note}),
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: palette.dangerSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.medical_services_rounded,
              size: 18,
              color: palette.danger,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                note,
                style: TextStyle(
                  color: palette.danger,
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
