import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../controllers/driver_search_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/driver.dart';
import '../../../models/student.dart';
import '../../../models/transport_request.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'driver_tile.dart';
import '../../common/review_tile.dart';

/// A driver's public profile: vehicle, schools, price and what other
/// parents said. From here the parent requests a seat.
class DriverProfileScreen extends StatefulWidget {
  const DriverProfileScreen({super.key, required this.args});

  final DriverArgs args;

  @override
  State<DriverProfileScreen> createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen>
    with LoadOnStart<DriverProfileScreen> {
  @override
  void onStart() => _load();

  Future<void> _load() => context.read<DriverSearchController>().loadProfile(
    widget.args.driverId,
    forStudentId: widget.args.studentId,
  );

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriverSearchController>();
    final child = context.watch<ChildrenController>().byId(
      widget.args.studentId,
    );
    final pending = context.watch<RequestsController>().pendingFor(
      widget.args.studentId,
    );
    final profile = controller.profile;
    final ready = profile != null && profile.driver.id == widget.args.driverId;
    return Scaffold(
      appBar: AppTopBar(title: context.tr('Driver profile')),
      body: SafeArea(top: false, child: _body(context, controller, ready)),
      bottomNavigationBar: ready && child != null
          ? BottomBar(
              child: _SeatAction(
                driver: profile.driver,
                child: child,
                pending: pending,
                args: widget.args,
              ),
            )
          : null,
    );
  }

  Widget _body(
    BuildContext context,
    DriverSearchController controller,
    bool ready,
  ) {
    if (!ready) {
      final error = controller.profileError;
      if (error != null && !controller.profileLoading) {
        return ScrollableFill(
          child: ErrorState(error: error, onRetry: _load),
        );
      }
      return const SkeletonList(header: true, count: 3, avatar: false);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _ProfileContent(profile: controller.profile!),
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({required this.profile});

  final DriverPublic profile;

  @override
  Widget build(BuildContext context) {
    final driver = profile.driver;
    final vehicle = driver.vehicle;
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final extras = [
      if (vehicle?.airConditioned ?? false) context.tr('A/C'),
      if (vehicle?.femaleAttendant ?? false) context.tr('Female attendant'),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Row(
          children: [
            InitialsAvatar(name: driver.fullName, size: 60),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(driver.fullName, style: theme.titleLarge),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.verified_rounded,
                        size: 20,
                        color: palette.link,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      StatusChip(
                        label: context.tr('Verified driver'),
                        tone: StatusTone.success,
                      ),
                      RatingChip(driver: driver),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                value: '${driver.seatsLeft ?? 0}',
                label: context.tr('seats left'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                value: driver.distanceKm == null
                    ? '—'
                    : driver.distanceKm!.toStringAsFixed(1),
                label: context.tr('km from you'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                value: driver.pricePerKm == null
                    ? '—'
                    : Fmt.moneyShort(driver.pricePerKm)
                          .replaceFirst('LKR ', ''),
                label: context.tr('LKR per km'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            children: [
              DetailRow(
                label: context.tr('Vehicle'),
                value: [
                  vehicle?.model,
                  if (vehicle?.modelYear != null) '${vehicle!.modelYear}',
                  vehicle?.registrationNo,
                ].whereType<String>().join(' · '),
              ),
              if (vehicle?.capacity != null)
                DetailRow(
                  label: context.tr('Seats'),
                  value: '${vehicle!.capacity}',
                ),
              DetailRow(
                label: context.tr('Schools'),
                value: driver.schools.isEmpty
                    ? context.tr('Not given')
                    : driver.schools.map((school) => school.name).join(', '),
              ),
              DetailRow(
                label: context.tr('Extras'),
                value: extras.isEmpty ? context.tr('None') : extras.join(' · '),
              ),
              if ((driver.pickupAreas ?? '').isNotEmpty)
                DetailRow(
                  label: context.tr('Pickup areas'),
                  value: driver.pickupAreas!,
                ),
              if (driver.estimatedMonthlyFee != null)
                DetailRow(
                  label: context.tr('Estimated monthly fee'),
                  value: Fmt.moneyShort(driver.estimatedMonthlyFee),
                  bold: true,
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionHeader(
          title: context.tr('Reviews ({count})', {
            'count': profile.reviews.length,
          }),
        ),
        if (profile.reviews.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              context.tr(
                'No reviews yet. Parents can rate a driver once a '
                'month.',
              ),
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
        for (final review in profile.reviews) ...[
          const SizedBox(height: 10),
          ReviewTile(review: review),
        ],
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: Column(
        children: [
          Text(value, style: theme.titleLarge),
          const SizedBox(height: 2),
          Text(label, style: theme.bodySmall, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// The button under the profile. What it offers depends on the child:
/// request a seat, follow the request already sent, or nothing when the
/// child already travels with a driver.
class _SeatAction extends StatelessWidget {
  const _SeatAction({
    required this.driver,
    required this.child,
    required this.pending,
    required this.args,
  });

  final DriverCard driver;
  final Student child;
  final TransportRequest? pending;
  final DriverArgs args;

  @override
  Widget build(BuildContext context) {
    final assignedDriverId = child.assignment?.driverId;
    if (assignedDriverId != null) {
      return InfoBanner(
        tone: StatusTone.info,
        message: assignedDriverId == driver.id
            ? context.tr('{name} travels with this driver.', {
                'name': child.firstName,
              })
            : context.tr(
                '{name} already has a driver. Ask support to change '
                'drivers.',
                {'name': child.firstName},
              ),
      );
    }
    if (pending != null) {
      return PrimaryButton(
        label: pending!.driverId == driver.id
            ? context.tr('View your request')
            : context.tr('View your pending request'),
        onPressed: () =>
            Navigator.of(context)
                .pushNamed(Routes.requestStatus, arguments: pending!.id),
      );
    }
    if (driver.isFull) {
      return PrimaryButton(label: context.tr('No seats left'), onPressed: null);
    }
    return PrimaryButton(
      label: context.tr('Request a seat'),
      tone: ButtonTone.accent,
      onPressed: () =>
          Navigator.of(context).pushNamed(Routes.requestSeat, arguments: args),
    );
  }
}
