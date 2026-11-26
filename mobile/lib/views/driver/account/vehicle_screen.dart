import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../../common/app_top_bar.dart';
import '../../common/dialogs.dart';
import '../setup/vehicle_form.dart';

/// Account > My vehicle. The same form as the first setup step.
class VehicleScreen extends StatelessWidget {
  const VehicleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: context.tr('My vehicle'),
      body: VehicleForm(
        submitLabel: context.tr('Save'),
        onSaved: () {
          showSuccessSnack(context, context.tr('Vehicle saved'));
          Navigator.of(context).pop();
        },
      ),
    );
  }
}
