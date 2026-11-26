import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/links_controller.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'dialogs.dart';

/// Starts a phone call to [phone]. On a device that cannot place calls
/// (a browser) it shows the number instead, so it can be dialled by hand.
Future<void> placeCall(BuildContext context, String? phone) async {
  final started = await context.read<LinksController>().call(phone);
  if (started || !context.mounted) return;
  await messageDialog(
    context,
    title: context.tr('Calling is not available here'),
    message: context.tr(
      'This device cannot place calls. The number is '
      '{phone}.',
      {'phone': phone ?? ''},
    ),
  );
}

/// The round teal phone button next to a person's name.
class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.phone, this.name});

  final String? phone;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasNumber = (phone ?? '').trim().isNotEmpty;
    final label = name == null
        ? context.tr('Call the driver')
        : context.tr('Call {name}', {'name': name});
    return Semantics(
      button: true,
      enabled: hasNumber,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          color: hasNumber ? palette.primary : palette.neutralSoft,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: hasNumber ? () => placeCall(context, phone) : null,
            child: SizedBox(
              width: AppSizes.tapTarget,
              height: AppSizes.tapTarget,
              child: Icon(
                Icons.call_rounded,
                color: hasNumber ? Colors.white : palette.textSecondary,
                size: 22,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
