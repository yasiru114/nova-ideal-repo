import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/driver_requests_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../common/app_card.dart';
import '../../common/async_body.dart';
import '../../common/skeleton.dart';
import '../../common/status_chip.dart';
import 'request_card.dart';
import 'seat_bars.dart';

/// The Requests tab: how full the vehicle is, the seat requests waiting
/// for an answer, and the ones already answered.
class DriverRequestsTab extends StatelessWidget {
  const DriverRequestsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverRequestsController>();
    final profile = context.watch<DriverProfileController>();
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final pending = controller.pending;
    final decided = controller.decided;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Semantics(
              header: true,
              child: Text(
                context.tr('Transport requests'),
                style: theme.headlineSmall,
              ),
            ),
          ),
          Expanded(
            child: AsyncBody(
              loading: controller.loading,
              loaded: controller.loaded,
              error: controller.error,
              onRetry: context.read<DriverRequestsController>().load,
              skeleton: const SkeletonList(count: 3),
              builder: (context) => ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  SeatBars(
                    seats: controller.seats,
                    vehicleModel: profile.profile?.vehicle?.model,
                  ),
                  if (profile.needsSetup) ...[
                    const SizedBox(height: 12),
                    InfoBanner(
                      tone: StatusTone.warning,
                      title: context.tr('Complete your account'),
                      message: context.tr(
                        'Parents cannot send you requests until it is '
                        'finished.',
                      ),
                      action: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => Navigator.of(
                            context,
                          ).pushNamed(Routes.driverSetup),
                          child: Text(context.tr('Complete account')),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: context.tr('Waiting for your answer ({n})', {
                      'n': pending.length,
                    }),
                  ),
                  if (pending.isEmpty)
                    _NothingWaiting(hasHistory: decided.isNotEmpty),
                  for (final request in pending)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PendingRequestCard(request: request),
                    ),
                  if (pending.isNotEmpty)
                    Text(
                      context.tr(
                        'Seats are rechecked when you approve. If the van '
                        'is full, approval is blocked.',
                      ),
                      style: theme.bodySmall,
                    ),
                  if (decided.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SectionHeader(title: context.tr('Already answered')),
                    for (final request in decided)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DecidedRequestTile(request: request),
                      ),
                  ],
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(
                        context,
                      ).pushNamed(Routes.driverStudents),
                      icon: Icon(Icons.groups_outlined, color: palette.link),
                      label: Text(context.tr('My students')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NothingWaiting extends StatelessWidget {
  const _NothingWaiting({required this.hasHistory});

  final bool hasHistory;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.soft,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.inbox_outlined, color: palette.onSoft),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('No requests waiting'),
                  style: theme.titleSmall,
                ),
                Text(
                  hasHistory
                      ? context.tr('You have answered every request.')
                      : context.tr(
                          'When a parent asks for a seat in your van, '
                          'the request appears here.',
                        ),
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
