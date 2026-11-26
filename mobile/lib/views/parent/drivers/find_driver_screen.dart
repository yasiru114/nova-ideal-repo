import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../controllers/driver_search_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/choices.dart';
import '../../common/fallback_screens.dart';
import '../../common/load_on_start.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'driver_tile.dart';

/// "Find a driver" for one child: verified drivers who serve the child's
/// school, sorted by distance, rating or price.
class FindDriverScreen extends StatefulWidget {
  const FindDriverScreen({super.key, required this.studentId});

  final int studentId;

  @override
  State<FindDriverScreen> createState() => _FindDriverScreenState();
}

class _FindDriverScreenState extends State<FindDriverScreen>
    with LoadOnStart<FindDriverScreen> {
  @override
  void onStart() {
    context.read<DriverSearchController>().search(widget.studentId);
    context.read<RequestsController>().load();
  }

  Future<void> _reload() =>
      context.read<DriverSearchController>().search(widget.studentId);

  @override
  Widget build(BuildContext context) {
    final child = context.watch<ChildrenController>().byId(widget.studentId);
    if (child == null) {
      return NotFoundScreen(
        message: context.tr('This child is no longer on your account.'),
      );
    }
    final search = context.watch<DriverSearchController>();
    final pending = context.watch<RequestsController>().pendingFor(child.id);
    // Results of an earlier search for another child must not be shown.
    final ready = search.loaded && search.studentId == child.id;
    return AppPage(
      title: context.tr('Drivers'),
      subtitle: context.tr('For {name} · {school}', {
        'name': child.firstName,
        'school': child.school?.name ?? '',
      }),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: SegmentedTabs<DriverSort>(
              values: DriverSort.values,
              selected: search.sort,
              labelOf: (sort) => context.tr(Labels.driverSort(sort)),
              onChanged: context.read<DriverSearchController>().changeSort,
            ),
          ),
          if (pending != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: InfoBanner(
                tone: StatusTone.warning,
                message: context.tr(
                  'You already have a request waiting with '
                  '{driver}. Cancel it before asking another driver.',
                  {'driver': pending.driverName ?? context.tr('the driver')},
                ),
                action: TextButton(
                  onPressed: () => Navigator.of(context)
                      .pushNamed(Routes.requestStatus, arguments: pending.id),
                  child: Text(context.tr('View request')),
                ),
              ),
            ),
          Expanded(
            child: AsyncBody(
              loading: search.loading,
              loaded: ready,
              error: search.error,
              onRetry: _reload,
              isEmpty: search.drivers.isEmpty,
              empty: EmptyState(
                icon: Icons.airport_shuttle_outlined,
                title: context.tr('No drivers found yet'),
                message: context.tr(
                  'No verified driver serves {school} at '
                  'the moment. Ask NovaSys support and we will help you '
                  'find one.',
                  {'school': child.school?.name ?? context.tr('the school')},
                ),
                actionLabel: context.tr('Ask support'),
                onAction: () => Navigator.of(context).pushNamed(
                  Routes.ticketNew,
                  arguments: const TicketFormArgs(
                    kind: TicketKind.serviceRequest,
                    requestType: ServiceRequestType.adminAssistance,
                  ),
                ),
              ),
              builder: (context) => ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: search.drivers.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final driver = search.drivers[index];
                  return DriverTile(
                    driver: driver,
                    onTap: () => Navigator.of(context).pushNamed(
                      Routes.driverProfile,
                      arguments: DriverArgs(
                        driverId: driver.id,
                        studentId: child.id,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
