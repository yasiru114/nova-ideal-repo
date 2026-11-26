import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/sos_controller.dart';
import '../../../controllers/trip_location_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../../../models/sos.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import '../../common/call_button.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../../common/load_on_start.dart';
import '../../common/progress_steps.dart';
import '../trip/trip_actions.dart';
import '../widgets/counts.dart';
import 'sos_colors.dart';

/// What happens after SOS was sent: the alert's timeline, the emergency
/// numbers and "Cancel, it was a mistake".
///
/// [SosController] keeps the alert current (live events and a check every
/// few seconds), so this screen only shows it. Reopening the app during
/// an open alert returns here.
class SosStatusScreen extends StatefulWidget {
  const SosStatusScreen({super.key});

  @override
  State<SosStatusScreen> createState() => _SosStatusScreenState();
}

class _SosStatusScreenState extends State<SosStatusScreen>
    with LoadOnStart<SosStatusScreen> {
  @override
  void onStart() => context.read<SosController>().check();

  Future<void> _cancel() async {
    final sos = context.read<SosController>();
    final confirmed = await confirmDialog(
      context,
      title: context.tr('Cancel the alert?'),
      message: context.tr(
        'Only cancel when it was sent by mistake and everyone is safe. '
        'The admins are told that you cancelled it.',
      ),
      confirmLabel: context.tr('Yes, cancel the alert'),
      cancelLabel: context.tr('Keep the alert'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final result = await sos.cancel();
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      await messageDialog(
        context,
        title: context.tr('The alert could not be cancelled'),
        message: context.errorMessage(error),
      );
    }
  }

  /// The alert last drawn. It stays on screen while the screen slides
  /// away, after the controller has already forgotten a closed alert.
  Sos? _shown;

  void _leave() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final sos = context.watch<SosController>();
    final alert = sos.alert ?? _shown;
    _shown = alert;
    return PopScope(
      // However the driver leaves, a closed alert is forgotten, so the
      // SOS button on the trip screen is ready for a new one.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) context.read<SosController>().dismiss();
      },
      child: _page(context, sos, alert),
    );
  }

  Widget _page(BuildContext context, SosController sos, Sos? alert) {
    return Scaffold(
      backgroundColor: SosColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  SquareIconButton(
                    icon: Icons.arrow_back_rounded,
                    label: context.tr('Back'),
                    background: Colors.white.withValues(alpha: 0.14),
                    foreground: SosColors.text,
                    onPressed: _leave,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      alert == null
                          ? context.tr('Emergency')
                          : _subtitle(context, alert),
                      style: const TextStyle(
                        color: SosColors.faded,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: alert == null
                  ? _NoAlert(checking: !sos.loaded, error: sos.checkError)
                  : _AlertBody(
                      alert: alert,
                      elapsed: sos.elapsed,
                      closedElsewhere: sos.closedElsewhere,
                      updatesFailing: sos.checkError != null,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: sos.hasOpenAlert
                  ? _DarkButton(
                      label: context.tr('Cancel · it was a mistake'),
                      busy: sos.busy,
                      onPressed: _cancel,
                    )
                  : PrimaryButton(
                      label: context.tr('Back to the trip'),
                      onPressed: _leave,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static String _subtitle(BuildContext context, Sos alert) => [
    tripTitle(context, alert.tripType),
    if (alert.studentsOnBoard != null)
      onBoardCount(context, alert.studentsOnBoard!),
  ].join(' · ');
}

/// The alert itself: the red banner, the timeline and the numbers to call.
class _AlertBody extends StatelessWidget {
  const _AlertBody({
    required this.alert,
    required this.elapsed,
    required this.closedElsewhere,
    required this.updatesFailing,
  });

  final Sos alert;
  final Duration elapsed;
  final bool closedElsewhere;
  final bool updatesFailing;

  @override
  Widget build(BuildContext context) {
    final sharing = context.watch<TripLocationController>();
    final open = alert.isOpen && !closedElsewhere;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      children: [
        _Banner(alert: alert, elapsed: elapsed, open: open),
        if (updatesFailing && open) ...[
          const SizedBox(height: 10),
          _Note(
            icon: Icons.wifi_off_rounded,
            text: context.tr(
              'No connection: this screen cannot update. Your alert was '
              'already sent. If anyone is hurt, call 1990.',
            ),
          ),
        ],
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(title: context.tr('Status'), caps: true),
              const SizedBox(height: 4),
              ..._steps(context),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Fact(
                  label: context.tr('Location shared'),
                  value: _locationText(context, sharing, open),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Fact(
                  label: context.tr('Parents'),
                  value: alert.parentsNotified
                      ? context.tr('Informed by an admin')
                      : context.tr('Not yet informed'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          context.tr('If anyone is hurt, call').toUpperCase(),
          style: const TextStyle(
            color: SosColors.faded,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _EmergencyNumber(
                  number: '1990',
                  label: context.tr('Ambulance'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _EmergencyNumber(
                  number: '119',
                  label: context.tr('Police'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _EmergencyNumber(
                  number: '110',
                  label: context.tr('Fire'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Sent, an admin answers, resolved: one step each.
  List<Widget> _steps(BuildContext context) {
    final cancelled = alert.status == SosStatus.cancelled;
    final resolved = alert.status == SosStatus.resolved || closedElsewhere;
    final admin = alert.acknowledgedByName;
    final sentAt = Fmt.time(alert.createdAt);
    return [
      ProgressStep(
        title: context.tr('SOS sent'),
        detail: alert.point == null
            ? context.tr('{time} · student list shared', {'time': sentAt})
            : context.tr('{time} · location and student list shared', {
                'time': sentAt,
              }),
        state: StepProgress.done,
      ),
      if (cancelled)
        ProgressStep(
          title: context.tr('You cancelled the alert'),
          detail: alert.resolution,
          state: StepProgress.failed,
          last: true,
        )
      else ...[
        if (alert.isAcknowledged)
          ProgressStep(
            title: admin == null
                ? context.tr('An admin acknowledged')
                : context.tr('{name} acknowledged', {'name': admin}),
            detail: alert.acknowledgedAt == null
                ? null
                : Fmt.time(alert.acknowledgedAt),
            state: StepProgress.done,
          )
        else
          ProgressStep(
            title: context.tr('Waiting for an admin'),
            detail: resolved ? null : context.tr('All admins were alerted'),
            state: resolved ? StepProgress.waiting : StepProgress.current,
          ),
        if (resolved)
          ProgressStep(
            title: context.tr('Resolved'),
            detail: closedElsewhere
                ? context.tr('An admin closed this alert.')
                : alert.resolution ??
                      (alert.resolvedAt == null
                          ? null
                          : Fmt.time(alert.resolvedAt)),
            state: StepProgress.done,
            last: true,
          )
        else
          ProgressStep(
            title: context.tr('Resolved'),
            detail: context.tr('An admin closes the alert when all are safe'),
            state: alert.isAcknowledged
                ? StepProgress.current
                : StepProgress.waiting,
            last: true,
          ),
      ],
    ];
  }

  static String _locationText(
    BuildContext context,
    TripLocationController sharing,
    bool open,
  ) {
    final live = switch (sharing.status) {
      SharingStatus.sharing ||
      SharingStatus.weakSignal ||
      SharingStatus.simulated => true,
      _ => false,
    };
    if (open && live) return context.tr('Live');
    return context.tr('Sent with the alert');
  }
}

/// The red banner: what kind of alert, where it stands and for how long.
class _Banner extends StatelessWidget {
  const _Banner({
    required this.alert,
    required this.elapsed,
    required this.open,
  });

  final Sos alert;
  final Duration elapsed;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final headline = !open
        ? switch (alert.status) {
            SosStatus.cancelled => context.tr('Alert cancelled'),
            _ => context.tr('Alert closed'),
          }
        : alert.status == SosStatus.acknowledged
        ? context.tr('Help is coming')
        : context.tr('Alerting admins…');
    final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: open ? AppColors.danger : SosColors.tile,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      context.tr(Labels.sosStatus(alert.status)),
                      context.tr(Labels.sosType(alert.sosType)),
                    ].join(' · ').toUpperCase(),
                    style: const TextStyle(
                      color: SosColors.faded,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    headline,
                    style: const TextStyle(
                      color: SosColors.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (open) ...[
              const SizedBox(width: 12),
              ExcludeSemantics(
                child: Text(
                  '$minutes:$seconds',
                  style: const TextStyle(
                    color: SosColors.text,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A small dark tile with a label and a value.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SosColors.tile,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: SosColors.faded,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: SosColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// One emergency service: tapping it opens the dialler with the number.
class _EmergencyNumber extends StatelessWidget {
  const _EmergencyNumber({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    void call() => placeCall(context, number);
    return Semantics(
      button: true,
      label: context.tr('Call {name}', {'name': '$label, $number'}),
      // Named here as well, so a screen reader can press the button.
      onTap: call,
      excludeSemantics: true,
      child: Material(
        color: SosColors.tile,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: call,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.call_rounded,
                        size: 16,
                        color: SosColors.text,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          number,
                          style: const TextStyle(
                            color: SosColors.text,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: SosColors.faded,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line of explanation on the dark background.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SosColors.tile,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: SosColors.text),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: SosColors.text, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// No alert to show: still checking, the check failed, or there is none.
class _NoAlert extends StatelessWidget {
  const _NoAlert({required this.checking, required this.error});

  final bool checking;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final failed = error != null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (checking && !failed)
              const CircularProgressIndicator(color: SosColors.text)
            else
              Icon(
                failed ? Icons.wifi_off_rounded : Icons.verified_user_outlined,
                size: 48,
                color: SosColors.text,
              ),
            const SizedBox(height: 16),
            Text(
              failed
                  ? context.tr('The alert could not be checked')
                  : checking
                  ? context.tr('Checking your alert…')
                  : context.tr('No open alert'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: SosColors.text,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              failed
                  ? context.tr(
                      'There is no connection. If anyone is hurt, call 1990.',
                    )
                  : checking
                  ? ''
                  : context.tr(
                      'You have no emergency alert open. Use the SOS button '
                      'on the trip screen if you need help.',
                    ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: SosColors.faded, height: 1.4),
            ),
            if (failed) ...[
              const SizedBox(height: 16),
              _DarkButton(
                label: context.tr('Try again'),
                busy: false,
                onPressed: context.read<SosController>().check,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// An outlined white button for the dark emergency screens.
class _DarkButton extends StatelessWidget {
  const _DarkButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: SosColors.text,
          disabledForegroundColor: SosColors.faded,
          minimumSize: const Size.fromHeight(56),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: SosColors.text,
                ),
              )
            : Text(label),
      ),
    );
  }
}
