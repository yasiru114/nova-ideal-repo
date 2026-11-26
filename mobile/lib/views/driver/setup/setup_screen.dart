import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/buttons.dart';
import '../../common/dialogs.dart';
import 'home_point_form.dart';
import 'price_form.dart';
import 'schools_form.dart';
import 'vehicle_form.dart';

/// "Finish your account" in four steps: vehicle, price, schools and
/// pickup areas, home point. Each step is saved when "Next" is tapped, so
/// "Finish later" never loses what was already entered.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  static const int _stepCount = 4;

  static const List<String> _titles = [
    'Your vehicle',
    'Your price',
    'Schools & route',
    'Your home point',
  ];

  int _step = 0;

  void _next() {
    if (_step < _stepCount - 1) {
      setState(() => _step++);
      return;
    }
    // The server decides whether the account is complete.
    final stillMissing = context.read<DriverProfileController>().needsSetup;
    showSuccessSnack(
      context,
      stillMissing
          ? context.tr('Saved. Some account details are still missing.')
          : context.tr('Your account is complete. Parents can now find you.'),
    );
    Navigator.of(context).pop();
  }

  void _back() => setState(() => _step--);

  /// Leaves the steps for now; the Today tab keeps a reminder.
  void _finishLater() {
    context.read<DriverProfileController>().postponeSetup();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final onBack = _step == 0 ? null : _back;
    final nextLabel = _step == _stepCount - 1
        ? context.tr('Finish setup')
        : context.tr('Next');
    return PopScope(
      // The system Back button goes one step back before leaving.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Row(
                  children: [
                    SquareIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      label: context.tr('Back'),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        context.tr('Step {n} of {total}', {
                          'n': _step + 1,
                          'total': _stepCount,
                        }),
                        style: theme.labelLarge?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _finishLater,
                      child: Text(context.tr('Finish later')),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Semantics(
                  label: context.tr('Step {n} of {total}', {
                    'n': _step + 1,
                    'total': _stepCount,
                  }),
                  child: Row(
                    children: [
                      for (var i = 0; i < _stepCount; i++)
                        Expanded(
                          child: Container(
                            height: 6,
                            margin: EdgeInsets.only(
                              right: i == _stepCount - 1 ? 0 : 6,
                            ),
                            decoration: BoxDecoration(
                              color: i <= _step
                                  ? palette.primary
                                  : palette.neutralSoft,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Semantics(
                  header: true,
                  child: Text(
                    context.tr(_titles[_step]),
                    style: theme.headlineSmall,
                  ),
                ),
              ),
              Expanded(
                // The key gives each step its own state.
                child: KeyedSubtree(
                  key: ValueKey(_step),
                  child: switch (_step) {
                    0 => VehicleForm(
                      submitLabel: nextLabel,
                      onSaved: _next,
                      onBack: onBack,
                    ),
                    1 => PriceForm(
                      submitLabel: nextLabel,
                      onSaved: _next,
                      onBack: onBack,
                    ),
                    2 => SchoolsForm(
                      submitLabel: nextLabel,
                      onSaved: _next,
                      onBack: onBack,
                    ),
                    _ => HomePointForm(
                      submitLabel: nextLabel,
                      onSaved: _next,
                      onBack: onBack,
                    ),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
