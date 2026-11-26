import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/active_trip_controller.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/dialogs.dart';
import '../../common/error_text.dart';
import '../../common/load_on_start.dart';
import '../../common/skeleton.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import '../widgets/health_note.dart';
import 'handover_outcome.dart';
import 'handover_receivers.dart';
import 'trip_actions.dart';
import 'trip_header.dart';

/// The afternoon handover of one child at home: who receives the child,
/// then "Confirm safe handover".
///
/// When nobody is home the child stays on board and the screen turns into
/// guidance on what to do next; after a safe handover it confirms it.
class HandoverScreen extends StatefulWidget {
  const HandoverScreen({super.key, required this.args});

  final HandoverArgs args;

  @override
  State<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends State<HandoverScreen>
    with LoadOnStart<HandoverScreen> {
  final _otherName = TextEditingController();

  /// What the driver tapped: a name or [HandoverReceivers.someoneElse].
  /// Null until then, when [HandoverReceivers.startingChoice] applies.
  String? _chosen;
  String? _receiverError;

  /// True right after "No one at home", until the driver leaves or a
  /// guardian turns up.
  bool _nobodyHome = false;

  @override
  void onStart() =>
      context.read<ActiveTripController>().open(widget.args.tripId);

  @override
  void dispose() {
    _otherName.dispose();
    super.dispose();
  }

  String? _receiver(RosterEntry entry) =>
      _chosen ?? HandoverReceivers.startingChoice(entry);

  Future<void> _confirm(RosterEntry entry) async {
    final receiver = _receiver(entry);
    final typed = receiver == HandoverReceivers.someoneElse;
    final name = typed ? _otherName.text.trim() : (receiver ?? '').trim();
    if (name.isEmpty) {
      setState(() {
        _receiverError = typed
            ? context.tr('Enter the name of the adult')
            : context.tr('Choose who is receiving the child');
      });
      return;
    }
    setState(() => _receiverError = null);
    final result = await context.read<ActiveTripController>().dropOff(
      widget.args.studentId,
      DropOffInput(receivedBy: name),
    );
    if (!mounted) return;
    final error = result.error;
    if (error == null) return;
    if (error.kind == ApiErrorKind.badRequest) {
      // The server did not accept the name: its sentence goes under the
      // list, and the child stays on board for another try.
      setState(() {
        _receiverError =
            error.fieldErrors['receivedBy'] ?? context.errorMessage(error);
      });
    } else {
      await messageDialog(
        context,
        title: context.tr('The handover was not recorded'),
        message: error.isConnectivity
            ? context.tr(
                'There is no connection, so nothing was recorded. Try '
                'again when the connection is back.',
              )
            : context.errorMessage(error),
      );
    }
  }

  Future<void> _reportNobodyHome(RosterEntry entry) async {
    final controller = context.read<ActiveTripController>();
    final confirmed = await confirmDialog(
      context,
      title: context.tr('No one at home for {name}?', {
        'name': entry.firstName,
      }),
      message: context.tr(
        'The parent is told at once. {name} stays on board with you.',
        {'name': entry.firstName},
      ),
      confirmLabel: context.tr('No one at home'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final ok = await attemptOnTrip(
      context,
      controller.handoverIssue(widget.args.studentId),
      failureTitle: context.tr('It was not recorded'),
    );
    if (ok && mounted) setState(() => _nobodyHome = true);
  }

  /// On to the next stop; the child stays on the list until handed over.
  void _leave() {
    context.read<ActiveTripController>().continueToNext();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActiveTripController>();
    final trip = controller.tripId == widget.args.tripId
        ? controller.trip
        : null;
    final entry = trip?.entry(widget.args.studentId);
    if (trip == null || entry == null) {
      final error = controller.error;
      return AppPage(
        title: context.tr('Handover'),
        body: trip != null
            ? ScrollableFill(
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: context.tr('This student is not on the trip'),
                  actionLabel: context.tr('Back to the trip'),
                  onAction: () => Navigator.of(context).maybePop(),
                ),
              )
            : error != null && !controller.loading
            ? ScrollableFill(
                child: ErrorState(
                  error: error,
                  onRetry: () => context.read<ActiveTripController>().open(
                    widget.args.tripId,
                  ),
                ),
              )
            : const SkeletonList(count: 3),
      );
    }
    final next = controller.stopAfterCurrent;
    final Widget body;
    if (entry.isDroppedOff) {
      body = HandedOverView(entry: entry, next: next, onContinue: _leave);
    } else if (_nobodyHome) {
      body = NobodyHomeView(
        entry: entry,
        onGuardianArrived: () => setState(() => _nobodyHome = false),
        onContinue: _leave,
      );
    } else if (!entry.isBoarded) {
      body = ScrollableFill(
        child: EmptyState(
          icon: Icons.info_outline_rounded,
          title: context.tr('{name} is not on board', {
            'name': entry.firstName,
          }),
          message: context.tr(
            'Only a child who is on board can be handed over.',
          ),
          actionLabel: context.tr('Back to the trip'),
          onAction: () => Navigator.of(context).maybePop(),
        ),
      );
    } else {
      body = _form(context, controller, entry);
    }
    return Scaffold(
      body: Column(
        children: [
          TripHeader(
            tripId: trip.id,
            overline: context.tr('Afternoon handover'),
            title: entry.studentName ?? '',
            subtitle: entry.pickupAddress,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _form(
    BuildContext context,
    ActiveTripController controller,
    RosterEntry entry,
  ) {
    final theme = Theme.of(context).textTheme;
    final offline = tripIsOffline(context);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (offline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InfoBanner(
                    tone: StatusTone.warning,
                    icon: Icons.wifi_off_rounded,
                    title: context.tr('No connection'),
                    message: context.tr(
                      'The handover cannot be recorded until the '
                      'connection is back. Keep the child with you.',
                    ),
                    action: TextButton(
                      onPressed: context.read<ActiveTripController>().refresh,
                      child: Text(context.tr('Retry')),
                    ),
                  ),
                ),
              if (entry.handoverIssue)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InfoBanner(
                    tone: StatusTone.warning,
                    message: context.tr(
                      'Nobody was home earlier. {name} is still on board.',
                      {'name': entry.firstName},
                    ),
                  ),
                ),
              if (entry.hasHealthNote)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: HealthNote(note: entry.healthNote),
                ),
              Semantics(
                header: true,
                child: Text(
                  context.tr('Who is receiving {name}?', {
                    'name': entry.firstName,
                  }),
                  style: theme.titleLarge,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  'Hand {name} to an adult only. The parent sees the name '
                  'you choose.',
                  {'name': entry.firstName},
                ),
                style: theme.bodyMedium,
              ),
              const SizedBox(height: 12),
              HandoverReceivers(
                entry: entry,
                selected: _receiver(entry),
                onChoose: (receiver) => setState(() {
                  _chosen = receiver;
                  _receiverError = null;
                }),
                otherName: _otherName,
                onOtherNameChanged: () {
                  if (_receiverError != null) {
                    setState(() => _receiverError = null);
                  }
                },
                error: _receiverError,
              ),
            ],
          ),
        ),
        BottomBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PrimaryButton(
                label: context.tr('Confirm safe handover'),
                icon: Icons.verified_user_outlined,
                busy: controller.busy,
                onPressed: offline ? null : () => _confirm(entry),
              ),
              const SizedBox(height: 8),
              SecondaryButton(
                label: context.tr('No one at home'),
                danger: true,
                onPressed: offline || controller.busy
                    ? null
                    : () => _reportNobodyHome(entry),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
