import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../controllers/driver_earnings_controller.dart';
import '../../../controllers/driver_nav_controller.dart';
import '../../../controllers/driver_profile_controller.dart';
import '../../../controllers/driver_requests_controller.dart';
import '../../../controllers/driver_today_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/tracking.dart';
import '../../common/app_card.dart';
import '../../common/async_body.dart';
import '../../common/choices.dart';
import '../../common/skeleton.dart';
import '../../common/status_chip.dart';
import '../widgets/driver_header.dart';
import 'absent_today_card.dart';
import 'trip_card.dart';

/// The driver's first tab: today's trips, who is absent, and the things
/// that need an answer.
class TodayTab extends StatefulWidget {
  const TodayTab({super.key});

  @override
  State<TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<TodayTab> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    // Keeps "Starts in 12 min" moving.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final profile = context.read<DriverProfileController>();
    final requests = context.read<DriverRequestsController>();
    final earnings = context.read<DriverEarningsController>();
    await context.read<DriverTodayController>().load();
    profile.refresh();
    requests.load();
    earnings.loadThisMonth();
  }

  @override
  Widget build(BuildContext context) {
    final today = context.watch<DriverTodayController>();
    final profile = context.watch<DriverProfileController>();
    final user = context.watch<AuthController>().user;
    final theme = Theme.of(context).textTheme;
    final plate = profile.profile?.vehicle?.registrationNo;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 10, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          Fmt.weekdayDate(today.today),
                          if ((plate ?? '').isNotEmpty) plate!,
                        ].join(' · '),
                        style: theme.bodySmall,
                      ),
                      Semantics(
                        header: true,
                        child: Text(
                          context.tr('Hi {name}', {
                            'name': Fmt.firstName(user?.fullName),
                          }),
                          style: theme.headlineSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const BellButton(),
                InitialsAvatar(name: user?.fullName, size: 40),
                const SizedBox(width: 10),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              loading: today.loading,
              loaded: today.loaded,
              error: today.error,
              onRetry: _refresh,
              skeleton: const SkeletonList(count: 3, header: true),
              builder: (context) => ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                children: [
                  if (profile.needsSetup) ...[
                    _SetupBanner(done: profile.setupStepsDone),
                    const SizedBox(height: 12),
                  ],
                  ..._trips(context, today),
                  if (today.rosterError != null) ...[
                    const SizedBox(height: 12),
                    InfoBanner(
                      tone: StatusTone.warning,
                      message: context.tr(
                        'The list of students could not be loaded, so '
                        'absences may be missing. Pull down to try again.',
                      ),
                    ),
                  ],
                  if (today.trips.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    AbsentTodayCard(absentees: today.absentees),
                  ],
                  const SizedBox(height: 12),
                  const _Counters(),
                  const SizedBox(height: 12),
                  const _Shortcuts(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _trips(BuildContext context, DriverTodayController today) {
    if (today.trips.isEmpty) return const [_NoTrips()];
    // The trip to deal with next: the one in progress, else the first
    // that has not run yet.
    TripSummary? next = today.running;
    if (next == null) {
      for (final trip in today.trips) {
        if (trip.isScheduled) {
          next = trip;
          break;
        }
      }
    }
    return [
      for (final trip in today.trips) ...[
        if (trip != today.trips.first) const SizedBox(height: 12),
        TripCard(trip: trip, highlight: trip.id == next?.id),
      ],
    ];
  }
}

/// "Complete your account": shown after "Finish later" until the account
/// has a vehicle, a price, schools and a home point.
class _SetupBanner extends StatelessWidget {
  const _SetupBanner({required this.done});

  final int done;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AppCard(
      color: palette.warningSoft,
      borderColor: palette.warningSoft,
      onTap: () => Navigator.of(context).pushNamed(Routes.driverSetup),
      semanticLabel: context.tr(
        'Complete your account, {done} of 4 steps done',
        {'done': done},
      ),
      child: Row(
        children: [
          Text(
            '$done/4',
            style: TextStyle(
              color: palette.warning,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Complete your account'),
                  style: TextStyle(
                    color: palette.warning,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  context.tr(
                    'Parents cannot send you requests until it is '
                    'finished.',
                  ),
                  style: TextStyle(color: palette.warning, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: palette.warning),
        ],
      ),
    );
  }
}

/// No trips today: a weekend, a holiday, or no students yet.
class _NoTrips extends StatelessWidget {
  const _NoTrips();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final profile = context.watch<DriverProfileController>().profile;
    final seatsUsed =
        (profile?.morningSeatsUsed ?? 0) + (profile?.afternoonSeatsUsed ?? 0);
    final hasStudents = seatsUsed > 0;
    return AppCard(
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: palette.soft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.event_available_rounded,
              size: 30,
              color: palette.onSoft,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('No trips today'),
            style: theme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            hasStudents
                ? context.tr(
                    'There is no school run for you today. Your trips '
                    'appear here on school days.',
                  )
                : context.tr(
                    'You have no students yet. Trips appear here once you '
                    'approve a seat request.',
                  ),
            textAlign: TextAlign.center,
            style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// "New requests" and "Unpaid fees", each opening its tab.
class _Counters extends StatelessWidget {
  const _Counters();

  @override
  Widget build(BuildContext context) {
    final requests = context.watch<DriverRequestsController>();
    final earnings = context.watch<DriverEarningsController>().thisMonth;
    final nav = context.read<DriverNavController>();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Counter(
              // Until the list has loaded there is nothing to count.
              value: requests.loaded ? '${requests.pendingCount}' : '–',
              label: context.tr('New requests'),
              tone: StatusTone.warning,
              onTap: () => nav.goTo(DriverTab.requests),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Counter(
              value: earnings == null ? '–' : '${earnings.unpaidCount}',
              label: context.tr('Unpaid fees'),
              tone: StatusTone.danger,
              onTap: () => nav.goTo(DriverTab.payments),
            ),
          ),
        ],
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.value,
    required this.label,
    required this.tone,
    required this.onTap,
  });

  final String value;
  final String label;
  final StatusTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = toneColors(palette, tone);
    final highlighted = value != '0' && value != '–';
    return AppCard(
      onTap: onTap,
      semanticLabel: '$label: $value',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              height: 1.1,
              color: highlighted ? colors.foreground : palette.text,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: palette.textSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// My students, My route and "I can't drive".
class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final divider = Divider(height: 1, indent: 52, color: palette.border);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          NavRow(
            icon: Icons.groups_outlined,
            title: context.tr('My students'),
            onTap: () => Navigator.of(context).pushNamed(Routes.driverStudents),
          ),
          divider,
          NavRow(
            icon: Icons.route_outlined,
            title: context.tr('My route'),
            onTap: () => Navigator.of(context).pushNamed(Routes.driverRoute),
          ),
          divider,
          NavRow(
            icon: Icons.event_busy_outlined,
            title: context.tr("I can't drive"),
            onTap: () => Navigator.of(context).pushNamed(Routes.driverLeave),
          ),
        ],
      ),
    );
  }
}
