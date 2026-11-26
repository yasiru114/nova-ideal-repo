import 'package:material_ui/material_ui.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/text/app_text.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/error_text.dart';
import '../../common/status_chip.dart';

/// The frame every driver account form shares: scrolling fields, the
/// failure of the last save above the buttons, and the buttons pinned to
/// the bottom. In the setup steps there is also a Back button.
class FormFrame extends StatelessWidget {
  const FormFrame({
    super.key,
    required this.children,
    required this.submitLabel,
    required this.onSubmit,
    this.busy = false,
    this.error,
    this.onBack,
  });

  final List<Widget> children;
  final String submitLabel;
  final VoidCallback? onSubmit;
  final bool busy;

  /// Why the last save failed. Field messages are shown under the fields;
  /// this banner carries the general one.
  final ApiException? error;

  /// Set in the setup steps: shows "Back" next to the submit button.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final failure = error;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              ...children,
              if (failure != null) ...[
                const SizedBox(height: 14),
                InfoBanner(
                  tone: StatusTone.danger,
                  title: context.errorTitle(failure),
                  message: context.errorMessage(failure),
                ),
              ],
            ],
          ),
        ),
        BottomBar(
          child: Row(
            children: [
              if (onBack != null) ...[
                Expanded(
                  flex: 2,
                  child: SecondaryButton(
                    label: context.tr('Back'),
                    onPressed: busy ? null : onBack,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 3,
                child: PrimaryButton(
                  label: submitLabel,
                  busy: busy,
                  onPressed: onSubmit,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
