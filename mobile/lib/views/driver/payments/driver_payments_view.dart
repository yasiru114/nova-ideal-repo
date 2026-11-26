import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_earnings_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/async_body.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import 'payouts_list.dart';
import 'student_fees_list.dart';

/// The two halves of the driver's Payments tab.
enum _Section { students, payouts }

/// The driver's payments for one month: each student's fee, and what
/// NovaSys pays out. It is the Payments tab, and with [showBack] the
/// screen a suspended driver opens from "View my payments".
class DriverPaymentsView extends StatefulWidget {
  const DriverPaymentsView({super.key, this.showBack = false});

  final bool showBack;

  @override
  State<DriverPaymentsView> createState() => _DriverPaymentsViewState();
}

class _DriverPaymentsViewState extends State<DriverPaymentsView>
    with LoadOnStart<DriverPaymentsView> {
  _Section _section = _Section.students;

  @override
  void onStart() {
    // The driver shell has usually loaded this month already.
    final controller = context.read<DriverEarningsController>();
    if (controller.earnings == null && !controller.loading) controller.load();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverEarningsController>();
    final earnings = controller.earnings;
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(widget.showBack ? 10 : 20, 14, 20, 0),
          child: Row(
            children: [
              if (widget.showBack) ...[
                SquareIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  label: context.tr('Back'),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    context.tr('Payments'),
                    style: theme.headlineSmall,
                  ),
                ),
              ),
            ],
          ),
        ),
        const _MonthSwitcher(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: SegmentedTabs<_Section>(
            values: _Section.values,
            selected: _section,
            labelOf: (section) => switch (section) {
              _Section.students =>
                earnings == null
                    ? context.tr('Students')
                    : context.tr('Students ({n})', {
                        'n': earnings.lines.length,
                      }),
              _Section.payouts => context.tr('My payouts'),
            },
            onChanged: (section) => setState(() => _section = section),
          ),
        ),
        Expanded(
          child: AsyncBody(
            loading: controller.loading,
            loaded: controller.loaded && earnings != null,
            error: controller.error,
            onRetry: context.read<DriverEarningsController>().load,
            skeleton: const SkeletonList(count: 4, header: true),
            builder: (context) => switch (_section) {
              _Section.students => StudentFeesList(
                earnings: earnings!,
                today: controller.today,
              ),
              _Section.payouts => PayoutsList(earnings: earnings!),
            },
          ),
        ),
      ],
    );
  }
}

/// "‹ November 2026 ›". It stops at the current month: later months have
/// no fees yet.
class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverEarningsController>();
    final palette = context.palette;
    final name = Fmt.month(controller.month);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: context.tr('Previous month'),
            constraints: const BoxConstraints(
              minWidth: AppSizes.tapTarget,
              minHeight: AppSizes.tapTarget,
            ),
            onPressed: controller.loading
                ? null
                : context.read<DriverEarningsController>().previousMonth,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: palette.text),
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('Next month'),
            constraints: const BoxConstraints(
              minWidth: AppSizes.tapTarget,
              minHeight: AppSizes.tapTarget,
            ),
            onPressed: controller.canGoNext && !controller.loading
                ? context.read<DriverEarningsController>().nextMonth
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// Payments as a screen of its own, for a driver who has no tabs
/// (a suspended account).
class DriverPaymentsScreen extends StatelessWidget {
  const DriverPaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(bottom: false, child: DriverPaymentsView(showBack: true)),
    );
  }
}
