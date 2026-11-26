import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../controllers/children_controller.dart';
import '../../../controllers/payments_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../controllers/tracking_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/async_body.dart';
import '../../common/skeleton.dart';
import 'child_switcher.dart';
import 'first_run_cards.dart';
import 'home_cards.dart';
import 'status_card.dart';

/// The Home tab: how the selected child's trip is going, the three most
/// used actions and whether a payment is due.
class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  Future<void> _reload(BuildContext context) async {
    final children = context.read<ChildrenController>();
    final tracking = context.read<TrackingController>();
    final requests = context.read<RequestsController>();
    final payments = context.read<PaymentsController>();
    await Future.wait([
      children.load(),
      tracking.refresh(),
      requests.load(),
      payments.load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final children = context.watch<ChildrenController>();
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.pagePadding,
              16,
              AppSizes.pagePadding,
              4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Fmt.weekdayDate(ColomboTime.today()),
                  style: theme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    context.tr('Hi {name}', {
                      'name': Fmt.firstName(user?.fullName),
                    }),
                    style: theme.headlineSmall,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              loading: children.loading,
              loaded: children.loaded,
              error: children.error,
              onRetry: () => _reload(context),
              skeleton: const SkeletonList(header: true, count: 2),
              builder: (context) => children.children.isEmpty
                  ? const FirstRunCards()
                  : const _HomeContent(),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent();

  @override
  Widget build(BuildContext context) {
    final children = context.watch<ChildrenController>();
    final child = children.selected!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.pagePadding,
        8,
        AppSizes.pagePadding,
        24,
      ),
      children: [
        ChildSwitcher(
          children: children.children,
          selectedId: child.id,
          onSelected: context.read<ChildrenController>().select,
          onAdd: () => Navigator.of(context).pushNamed(Routes.childAdd),
        ),
        const SizedBox(height: 14),
        if (child.hasDriver)
          TripStatusCard(child: child)
        else
          FindVanCard(child: child),
        const SizedBox(height: 14),
        QuickActions(child: child),
        const SizedBox(height: 14),
        const PaymentDueCard(),
        const AssistantCard(),
      ],
    );
  }
}
