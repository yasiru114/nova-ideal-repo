import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/connectivity_controller.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';

/// The strip shown above every screen while the device is offline or the
/// server cannot be reached. It disappears by itself when a request
/// succeeds again.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final connectivity = context.watch<ConnectivityController>();
    final palette = context.palette;
    final message = connectivity.deviceOnline
        ? context.tr('Cannot reach the NovaSys server. Trying again…')
        : context.tr('No internet connection');
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: !connectivity.offline
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              container: true,
              child: Material(
                color: palette.warningSoft,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.wifi_off_rounded,
                          size: 16,
                          color: palette.warning,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            message,
                            style: TextStyle(
                              color: palette.warning,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
