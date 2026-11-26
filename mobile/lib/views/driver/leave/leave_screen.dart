import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/driver_leave_controller.dart';
import '../../../controllers/support_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/enums.dart';
import '../../../models/leave_request.dart';
import '../../../models/support.dart';
import '../../common/app_card.dart';
import '../../common/app_text_field.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/choices.dart';
import '../../common/error_text.dart';
import '../../common/load_on_start.dart';
import '../../common/status_chip.dart';
import '../../common/support/ticket_tile.dart';

/// "Can't drive": the driver tells an administrator which days they
/// cannot drive and why, so cover can be arranged.
class LeaveScreen extends StatefulWidget {
  const LeaveScreen({super.key});

  @override
  State<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends State<LeaveScreen>
    with LoadOnStart<LeaveScreen>, ServerErrors<LeaveScreen> {
  /// The second line of each reason tile.
  static const _hints = {
    LeaveReason.sick: 'Today or tomorrow',
    LeaveReason.breakdown: 'Needs a standby van',
    LeaveReason.familyEmergency: 'An admin will call you',
    LeaveReason.plannedLeave: 'Book 2 or more days ahead',
  };

  final _note = TextEditingController();
  LeaveReason _reason = LeaveReason.sick;
  Day? _from;
  Day? _to;
  bool _bothTrips = true;
  TripType _oneTrip = TripType.morning;

  /// What is wrong with the dates, or null.
  String? _dateError;

  @override
  void onStart() {
    final leave = context.read<DriverLeaveController>();
    _from = leave.today;
    _to = leave.today;
    // The earlier requests at the bottom come from the list of tickets.
    final support = context.read<SupportController>();
    if (!support.loaded && !support.loading) support.load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool from}) async {
    final leave = context.read<DriverLeaveController>();
    final first = leave.today;
    final last = leave.lastDay;
    final current = (from ? _from : _to) ?? _from ?? first;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(last.year, last.month, last.day),
    );
    if (picked == null) return;
    final day = Day(picked.year, picked.month, picked.day);
    setState(() {
      _dateError = null;
      if (from) {
        _from = day;
        // Keeps the range valid when the start moves past the end.
        if (_to == null || _to!.isBefore(day)) _to = day;
      } else {
        _to = day;
      }
    });
  }

  Future<void> _send() async {
    clearServerErrors();
    final leave = context.read<DriverLeaveController>();
    final problem = leave.validate(from: _from, to: _to);
    setState(() => _dateError = problem);
    if (problem != null) return;
    final navigator = Navigator.of(context);
    final result = await leave.send(
      LeaveRequestInput(
        reason: _reason,
        from: _from!,
        to: _to!,
        trips: _bothTrips
            ? TripPlan.both
            : _oneTrip == TripType.morning
            ? TripPlan.morning
            : TripPlan.afternoon,
        note: _note.text,
      ),
    );
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      showServerErrors(error);
      return;
    }
    final ticket = result.value;
    if (ticket == null) return;
    navigator.pushReplacementNamed(
      Routes.driverLeaveStatus,
      arguments: ticket.ref,
    );
  }

  @override
  Widget build(BuildContext context) {
    final leave = context.watch<DriverLeaveController>();
    // Watched so the earlier requests appear when the tickets arrive.
    context.watch<SupportController>();
    final theme = Theme.of(context).textTheme;
    final earlier = leave.requests;
    final serverDateError = fieldError('dateFrom') ?? fieldError('dateTo');
    return AppPage(
      title: context.tr("Can't drive"),
      bottomBar: PrimaryButton(
        label: context.tr('Send to admin'),
        busy: leave.busy,
        onPressed: _send,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(context.tr('Reason'), style: theme.labelLarge),
          const SizedBox(height: 8),
          for (var row = 0; row < LeaveReason.values.length; row += 2) ...[
            if (row > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final reason in LeaveReason.values.skip(row).take(2))
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: reason.index.isEven ? 5 : 0,
                          left: reason.index.isEven ? 0 : 5,
                        ),
                        child: _ReasonTile(
                          title: context.tr(reason.label),
                          hint: context.tr(_hints[reason]!),
                          selected: _reason == reason,
                          onTap: () => setState(() => _reason = reason),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text(context.tr('When'), style: theme.labelLarge),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: PickerField(
                  label: context.tr('From'),
                  value: _from == null ? null : Fmt.shortWeekdayDate(_from!),
                  hint: context.tr('Choose'),
                  icon: Icons.calendar_today_outlined,
                  onTap: () => _pickDate(from: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PickerField(
                  label: context.tr('To'),
                  value: _to == null ? null : Fmt.shortWeekdayDate(_to!),
                  hint: context.tr('Choose'),
                  icon: Icons.calendar_today_outlined,
                  onTap: () => _pickDate(from: false),
                ),
              ),
            ],
          ),
          if (_dateError != null || serverDateError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _dateError != null
                      ? context.tr(_dateError!)
                      : serverDateError!,
                  style: TextStyle(
                    color: context.palette.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          AppCard(
            padding: EdgeInsets.zero,
            child: CheckboxListTile(
              value: _bothTrips,
              onChanged: (value) => setState(() => _bothTrips = value ?? true),
              title: Text(
                context.tr('Both morning and afternoon'),
                style: theme.titleSmall,
              ),
              controlAffinity: ListTileControlAffinity.trailing,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
          if (!_bothTrips) ...[
            const SizedBox(height: 10),
            Text(context.tr('Which trip?'), style: theme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in TripType.values)
                  ChoicePill(
                    label: context.tr(Labels.tripType(type)),
                    selected: _oneTrip == type,
                    onTap: () => setState(() => _oneTrip = type),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          AppTextField(
            label: context.tr('Note for the admin'),
            optional: true,
            controller: _note,
            hint: context.tr('Anything the standby driver should know'),
            maxLines: 3,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            errorText: fieldError('message'),
            onChanged: (_) => clearFieldError('message'),
          ),
          const SizedBox(height: 6),
          InfoBanner(
            tone: StatusTone.info,
            icon: Icons.info_outline_rounded,
            message: context.tr(
              'A NovaSys admin arranges a verified standby driver and '
              'tells the parents who is coming. Until an admin answers, '
              'the trips stay yours.',
            ),
          ),
          if (formError != null) ...[
            const SizedBox(height: 10),
            InfoBanner(
              tone: StatusTone.danger,
              title: context.errorTitle(formError!),
              message: context.errorMessage(formError!),
            ),
          ],
          if (earlier.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(title: context.tr('Earlier requests')),
            const SizedBox(height: 8),
            for (final ticket in earlier) ...[
              _EarlierRequest(ticket: ticket),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

/// One of the four reasons: a large tile with a title and a hint.
class _ReasonTile extends StatelessWidget {
  const _ReasonTile({
    required this.title,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(AppSizes.cardRadius);
    return Semantics(
      button: true,
      selected: selected,
      label: '$title, $hint',
      // Named here as well, so a screen reader can choose the reason.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? palette.soft : palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? palette.primary : palette.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: selected ? palette.onSoft : palette.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: selected
                                ? palette.onSoft
                                : palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: palette.primary,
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

/// A request sent earlier; opens its status screen.
class _EarlierRequest extends StatelessWidget {
  const _EarlierRequest({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final details = LeaveDetails.fromTicket(ticket);
    final dates = leaveDates(ticket);
    return AppCard(
      onTap: () => Navigator.of(
        context,
      ).pushNamed(Routes.driverLeaveStatus, arguments: ticket.ref),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details.reason == null
                      ? context.tr('Leave request')
                      : context.tr(details.reason!.label),
                  style: theme.titleSmall,
                ),
                Text(
                  [
                    '#${ticket.ref}',
                    if (dates.isNotEmpty) dates,
                  ].join(' · '),
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(
            label: context.tr(Labels.ticketStatus(ticket.status)),
            tone: ticketTone(ticket.status),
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

/// "Fri 23 Oct" or "Fri 23 Oct – Mon 26 Oct" for a leave request.
String leaveDates(Ticket ticket) {
  final from = ticket.dateFrom;
  final to = ticket.dateTo;
  if (from == null && to == null) return '';
  if (from == null || to == null || from == to) {
    return Fmt.shortWeekdayDate((from ?? to)!);
  }
  return '${Fmt.shortWeekdayDate(from)} – ${Fmt.shortWeekdayDate(to)}';
}
