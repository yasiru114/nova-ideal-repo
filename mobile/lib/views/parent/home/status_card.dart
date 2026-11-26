import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/parent_nav_controller.dart';
import '../../../controllers/tracking_controller.dart';
import '../../../core/text/app_text.dart';
import '../../../models/student.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/error_text.dart';
import '../../common/skeleton.dart';
import '../track/tracking_text.dart';

/// The deep-teal card on Home: the server's status sentence for the
/// selected child, a state pill and the button to the live map.
class TripStatusCard extends StatelessWidget {
  const TripStatusCard({super.key, required this.child});

  final Student child;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TrackingController>();
    final tracking = controller.tracking;
    final ready = tracking != null && tracking.studentId == child.id;
    if (!ready) {
      if (controller.error != null && !controller.loading) {
        return _StatusLoadFailed(controller: controller);
      }
      return Semantics(
        label: context.tr('Loading'),
        child: const SkeletonBox(height: 170, radius: 16),
      );
    }
    final (label, _) = TrackingText.state(context, controller);
    final eta = controller.eta == null ? null : TrackingText.eta(controller);
    final assignment = child.assignment;
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label.isNotEmpty) _HeroPill(label: label),
          const SizedBox(height: 12),
          Text(
            tracking.statusText ?? '',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: eta == null || eta == '—'
                ? context.tr('Track van')
                : context.tr('Track van · arrives {time}', {'time': eta}),
            icon: Icons.near_me_rounded,
            tone: ButtonTone.accent,
            onPressed: () =>
                context.read<ParentNavController>().goTo(ParentTab.track),
          ),
          if (assignment != null) ...[
            const SizedBox(height: 12),
            Text(
              [
                assignment.driverName,
                assignment.vehicleRegistrationNo,
              ].whereType<String>().join(' · '),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _StatusLoadFailed extends StatelessWidget {
  const _StatusLoadFailed({required this.controller});

  final TrackingController controller;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('We could not load the trip status'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(context.errorMessage(controller.error!)),
          const SizedBox(height: 10),
          SecondaryButton(
            label: context.tr('Retry'),
            icon: Icons.refresh_rounded,
            onPressed: () {
              final id = controller.studentId;
              if (id != null) context.read<TrackingController>().watch(id);
            },
          ),
        ],
      ),
    );
  }
}
