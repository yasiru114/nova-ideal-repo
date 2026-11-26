import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../controllers/driver_search_controller.dart';
import '../../../controllers/requests_controller.dart';
import '../../../controllers/rules_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/enums.dart';
import '../../../models/transport_request.dart';
import '../../common/app_card.dart';
import '../../common/app_text_field.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/error_text.dart';
import '../../common/fallback_screens.dart';
import '../../common/status_chip.dart';

/// Ask a driver for a seat: choose the plan, see the fee, add a message.
class RequestSeatScreen extends StatefulWidget {
  const RequestSeatScreen({super.key, required this.args});

  final DriverArgs args;

  @override
  State<RequestSeatScreen> createState() => _RequestSeatScreenState();
}

class _RequestSeatScreenState extends State<RequestSeatScreen>
    with ServerErrors<RequestSeatScreen> {
  final _message = TextEditingController();
  TripPlan _plan = TripPlan.both;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    clearServerErrors();
    final navigator = Navigator.of(context);
    final result = await context.read<RequestsController>().send(
      SeatRequestInput(
        studentId: widget.args.studentId,
        driverId: widget.args.driverId,
        plan: _plan,
        message: _message.text,
      ),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
      return;
    }
    final request = result.value;
    if (request == null) return;
    // The status screen replaces this form and the profile under it, so
    // Back from there returns to the driver list.
    navigator.pushNamedAndRemoveUntil(
      Routes.requestStatus,
      (route) =>
          route.settings.name != Routes.requestSeat &&
          route.settings.name != Routes.driverProfile,
      arguments: request.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = context.watch<ChildrenController>().byId(
      widget.args.studentId,
    );
    final profile = context.watch<DriverSearchController>().profile;
    if (child == null ||
        profile == null ||
        profile.driver.id != widget.args.driverId) {
      return const NotFoundScreen();
    }
    final driver = profile.driver;
    final rules = context.watch<RulesController>().rules;
    final busy = context.watch<RequestsController>().busy;
    final fee = driver.feeFor(_plan, rules.oneWayFactor);
    final theme = Theme.of(context).textTheme;
    return AppPage(
      title: context.tr('Request a seat'),
      subtitle: driver.fullName,
      bottomBar: PrimaryButton(
        label: context.tr('Send request'),
        tone: ButtonTone.accent,
        busy: busy,
        onPressed: _send,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppCard(
            child: Row(
              children: [
                InitialsAvatar(name: child.fullName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(child.fullName, style: theme.titleSmall),
                      Text(
                        [
                          child.grade,
                          child.school?.name,
                        ].where((part) => (part ?? '').isNotEmpty).join(' · '),
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(context.tr('Which trips?'), style: theme.titleMedium),
          const SizedBox(height: 8),
          SegmentedTabs<TripPlan>(
            values: TripPlan.values,
            selected: _plan,
            labelOf: (plan) => context.tr(Labels.plan(plan)),
            onChanged: (plan) => setState(() => _plan = plan),
          ),
          const SizedBox(height: 14),
          HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    context.tr('Home → school'),
                    if (driver.schoolDistanceKm != null)
                      Fmt.km(driver.schoolDistanceKm),
                  ].join(' · '),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('Estimated monthly fee'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  fee == null ? '—' : Fmt.moneyShort(fee),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (_plan != TripPlan.both)
                  Text(
                    context.tr(
                      'One-way plans cost {percent}% of the full '
                      'fee.',
                      {'percent': (rules.oneWayFactor * 100).round()},
                    ),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.5,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'The fee is confirmed when the driver accepts. You pay '
              'nothing until then.',
            ),
            style: theme.bodySmall,
          ),
          const SizedBox(height: 18),
          AppTextField(
            label: context.tr('Message to the driver'),
            optional: true,
            controller: _message,
            hint: context.tr('For example: the gate is next to the bakery'),
            maxLines: 3,
            maxLength: 500,
            errorText: fieldError('message'),
            onChanged: (_) => clearFieldError('message'),
          ),
          if (formError != null) ...[
            const SizedBox(height: 4),
            InfoBanner(
              tone: StatusTone.danger,
              message: context.errorMessage(formError!),
            ),
          ],
        ],
      ),
    );
  }
}
