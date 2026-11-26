import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/server_settings_controller.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../common/app_text_field.dart';
import '../common/buttons.dart';
import '../common/error_text.dart';
import '../common/status_chip.dart';

/// Opens the sheet where a tester points the app at another backend, for
/// example the laptop's address when running on a real phone.
Future<void> showServerSettingsSheet(BuildContext context) {
  context.read<ServerSettingsController>().clearResult();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _ServerSettingsSheet(),
  );
}

class _ServerSettingsSheet extends StatefulWidget {
  const _ServerSettingsSheet();

  @override
  State<_ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends State<_ServerSettingsSheet> {
  late final TextEditingController _url = TextEditingController(
    text: context.read<ServerSettingsController>().currentUrl,
  );
  String? _problem;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final problem = await context.read<ServerSettingsController>().save(
      _url.text,
    );
    if (!mounted) return;
    setState(() => _problem = problem);
  }

  Future<void> _useDefault() async {
    final controller = context.read<ServerSettingsController>();
    await controller.useDefault();
    if (!mounted) return;
    setState(() {
      _problem = null;
      _url.text = controller.currentUrl;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ServerSettingsController>();
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('Server settings'), style: theme.titleLarge),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'The address of the NovaSys server this app talks '
                'to. Change it only if you were asked to.',
              ),
              style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: context.tr('Server address'),
              controller: _url,
              hint: 'http://192.168.1.20:8085',
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              errorText: _problem == null ? null : context.tr(_problem!),
              onChanged: (_) {
                if (_problem != null) setState(() => _problem = null);
              },
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            if (controller.serverAnswers == true)
              InfoBanner(
                tone: StatusTone.success,
                message: context.tr('Connected. The server answered.'),
              ),
            if (controller.serverAnswers == false)
              InfoBanner(
                tone: StatusTone.danger,
                title: context.tr('No answer from this address'),
                message: controller.testError == null
                    ? context.tr(
                        'The server did not report that it is '
                        'running.',
                      )
                    : context.errorMessage(controller.testError!),
              ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: context.tr('Save and test'),
              busy: controller.busy,
              onPressed: _save,
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              label: context.tr('Use the default address'),
              onPressed: controller.busy ? null : _useDefault,
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('Default: {url}', {'url': controller.defaultUrl}),
              style: theme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
