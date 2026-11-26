import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/sos_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';

/// The red SOS button, on every screen of a running trip. It opens the
/// emergency screen; nothing is sent until the driver holds the button
/// there. While an alert is open it leads to the alert's status instead.
class SosButton extends StatelessWidget {
  const SosButton({super.key, required this.tripId});

  final int tripId;

  @override
  Widget build(BuildContext context) {
    final open = context.watch<SosController>().hasOpenAlert;
    void openScreen() {
      final navigator = Navigator.of(context);
      if (open) {
        navigator.pushNamed(Routes.driverSosStatus);
      } else {
        navigator.pushNamed(Routes.driverSos, arguments: tripId);
      }
    }

    return Semantics(
      button: true,
      label: open
          ? context.tr('SOS is active. Open its status.')
          : context.tr('SOS: report an emergency'),
      // The label replaces what is inside, so the tap is named here too:
      // without it a screen reader could read the button but not press it.
      onTap: openScreen,
      excludeSemantics: true,
      child: Material(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: openScreen,
          child: const SizedBox(
            width: 56,
            height: 56,
            child: Center(
              child: Text(
                'SOS',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
