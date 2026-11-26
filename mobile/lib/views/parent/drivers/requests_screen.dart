import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/requests_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/transport_request.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/load_on_start.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'request_status_screen.dart';

/// "My seat requests": every request the parent has sent, newest first.
class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen>
    with LoadOnStart<RequestsScreen> {
  @override
  void onStart() => context.read<RequestsController>().load();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RequestsController>();
    return AppPage(
      title: context.tr('My seat requests'),
      body: AsyncBody(
        loading: controller.loading,
        loaded: controller.loaded,
        error: controller.error,
        onRetry: context.read<RequestsController>().load,
        isEmpty: controller.requests.isEmpty,
        empty: EmptyState(
          icon: Icons.event_seat_outlined,
          title: context.tr('No seat requests yet'),
          message: context.tr(
            'When you ask a driver for a seat, the request '
            'and its answer appear here.',
          ),
        ),
        builder: (context) => ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: controller.requests.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) =>
              _RequestCard(request: controller.requests[index]),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request});

  final TransportRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final plan = request.plan;
    return AppCard(
      onTap: () =>
          Navigator.of(context)
              .pushNamed(Routes.requestStatus, arguments: request.id),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.driverName ?? context.tr('Driver'),
                  style: theme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    context.tr('For {name}', {
                      'name': Fmt.firstName(request.studentName),
                    }),
                    if (plan != null) context.tr(Labels.plan(plan)),
                  ].join(' · '),
                  style: theme.bodySmall,
                ),
                if (request.createdAt != null)
                  Text(
                    context.tr('Sent {date}', {
                      'date': Fmt.dateTime(request.createdAt!),
                    }),
                    style: theme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(
            label: context.tr(Labels.requestStatus(request.status)),
            tone: requestTone(request.status),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: context.palette.textSecondary,
          ),
        ],
      ),
    );
  }
}
