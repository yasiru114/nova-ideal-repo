import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../controllers/children_controller.dart';
import '../../../controllers/support_controller.dart';
import '../../../core/formatters/colombo_time.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../core/utils/validators.dart';
import '../../../models/enums.dart';
import '../../../models/student.dart';
import '../../../models/support.dart';
import '../app_text_field.dart';
import '../app_top_bar.dart';
import '../buttons.dart';
import '../choices.dart';
import '../dialogs.dart';
import '../error_text.dart';
import '../status_chip.dart';

/// A new complaint or a new service request. Used by parents and drivers;
/// the request types offered depend on the role.
class TicketFormScreen extends StatefulWidget {
  const TicketFormScreen({super.key, required this.args});

  final TicketFormArgs args;

  @override
  State<TicketFormScreen> createState() => _TicketFormScreenState();
}

class _TicketFormScreenState extends State<TicketFormScreen>
    with ServerErrors<TicketFormScreen> {
  static const _categories = [
    'Payment',
    'Driver & route',
    'Pickup / drop',
    'Account',
    'App',
    'Other',
  ];
  static const _driverCategory = 'Driver & route';

  static const _parentTypes = [
    ServiceRequestType.pickupChange,
    ServiceRequestType.driverChange,
    ServiceRequestType.scheduleChange,
    ServiceRequestType.other,
  ];
  static const _driverTypes = [
    ServiceRequestType.driverLeave,
    ServiceRequestType.scheduleChange,
    ServiceRequestType.other,
  ];

  final _formKey = GlobalKey<FormState>();
  late final _subject = TextEditingController(text: widget.args.subject);
  late final _message = TextEditingController(text: widget.args.message);
  late String _category = widget.args.category ?? _categories.last;
  late ServiceRequestType _type =
      widget.args.requestType ?? ServiceRequestType.other;
  int? _studentId;
  Day? _from;
  Day? _to;

  bool get _isComplaint => widget.args.kind == TicketKind.complaint;

  /// A hand-over from the assistant: the type is fixed.
  bool get _forAdmin =>
      !_isComplaint && _type == ServiceRequestType.adminAssistance;

  bool get _hasDates =>
      !_isComplaint &&
      (_type == ServiceRequestType.driverLeave ||
          _type == ServiceRequestType.scheduleChange);

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool from}) async {
    final today = ColomboTime.today();
    final current = (from ? _from : _to) ?? _from ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked == null) return;
    final day = Day(picked.year, picked.month, picked.day);
    setState(() {
      if (from) {
        _from = day;
        // Keeps the range valid when the start moves past the end.
        if (_to != null && _to!.isBefore(day)) _to = day;
      } else {
        _to = day;
      }
    });
  }

  Future<void> _submit(Student? child) async {
    clearServerErrors();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final navigator = Navigator.of(context);
    final linkDriver = _isComplaint && _category == _driverCategory;
    final result = await context.read<SupportController>().createTicket(
      TicketInput(
        kind: widget.args.kind,
        message: _message.text,
        category: _isComplaint ? _category : null,
        subject: _isComplaint ? _subject.text : null,
        requestType: _isComplaint ? null : _type,
        studentId: _isComplaint ? null : child?.id,
        againstDriverId: linkDriver ? child?.assignment?.driverId : null,
        dateFrom: _hasDates ? _from : null,
        dateTo: _hasDates ? _to : null,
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
    showSuccessSnack(
      context,
      context.tr('Sent. Your reference is {ref}.', {'ref': ticket.ref}),
    );
    navigator.pushReplacementNamed(Routes.ticketDetail, arguments: ticket.ref);
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthController>().user?.role;
    final busy = context.watch<SupportController>().busy;
    // Only a parent session has children; for a driver this is null.
    final children =
        context.watch<ChildrenController?>()?.children ?? const <Student>[];
    final child = children.where((c) => c.id == _studentId).firstOrNull;
    final types = role == UserRole.driver ? _driverTypes : _parentTypes;
    final theme = Theme.of(context).textTheme;
    final linkedDriver = _isComplaint && _category == _driverCategory
        ? child?.assignment?.driverName
        : null;
    return AppPage(
      title: _isComplaint
          ? context.tr('New complaint')
          : _forAdmin
          ? context.tr('Talk to an admin')
          : context.tr('New service request'),
      bottomBar: PrimaryButton(
        label: context.tr('Send'),
        busy: busy,
        onPressed: () => _submit(child),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (_forAdmin)
              InfoBanner(
                tone: StatusTone.info,
                message: context.tr(
                  'Describe the problem. A NovaSys '
                  'administrator replies in My tickets and you get an '
                  'alert.',
                ),
              )
            else ...[
              Text(
                _isComplaint
                    ? context.tr('What is it about?')
                    : context.tr('What do you need?'),
                style: theme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _isComplaint
                    ? [
                        for (final category in _categories)
                          ChoicePill(
                            label: context.tr(category),
                            selected: _category == category,
                            onTap: () => setState(() => _category = category),
                          ),
                      ]
                    : [
                        for (final type in types)
                          ChoicePill(
                            label: context.tr(Labels.requestType(type)),
                            selected: _type == type,
                            onTap: () => setState(() => _type = type),
                          ),
                      ],
              ),
            ],
            if (children.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                '${context.tr('Which child?')} ${context.tr('(optional)')}',
                style: theme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in children)
                    ChoicePill(
                      label: option.firstName,
                      selected: _studentId == option.id,
                      onTap: () => setState(
                        () => _studentId = _studentId == option.id
                            ? null
                            : option.id,
                      ),
                    ),
                ],
              ),
              if (linkedDriver != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    context.tr('This complaint will be linked to {driver}.', {
                      'driver': linkedDriver,
                    }),
                    style: theme.bodySmall,
                  ),
                ),
            ],
            if (_hasDates) ...[
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: PickerField(
                      label: context.tr('From'),
                      optional: true,
                      value: Fmt.date(_from),
                      hint: context.tr('Choose'),
                      errorText: fieldError('dateFrom'),
                      onTap: () => _pickDate(from: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PickerField(
                      label: context.tr('To'),
                      optional: true,
                      value: Fmt.date(_to),
                      hint: context.tr('Choose'),
                      errorText: fieldError('dateTo'),
                      onTap: () => _pickDate(from: false),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            if (_isComplaint) ...[
              AppTextField(
                label: context.tr('Subject'),
                controller: _subject,
                hint: context.tr('A short title'),
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) =>
                    Validators.required(value, 'Enter a short subject'),
                errorText: fieldError('subject'),
                onChanged: (_) => clearFieldError('subject'),
              ),
              const SizedBox(height: 8),
            ],
            AppTextField(
              label: _isComplaint
                  ? context.tr('What happened?')
                  : context.tr('Details'),
              controller: _message,
              hint: context.tr('Give as much detail as you can'),
              maxLines: 5,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              validator: (value) =>
                  Validators.required(value, 'Describe what you need'),
              errorText: fieldError('message'),
              onChanged: (_) => clearFieldError('message'),
            ),
            if (formError != null) ...[
              const SizedBox(height: 8),
              InfoBanner(
                tone: StatusTone.danger,
                title: context.errorTitle(formError!),
                message: context.errorMessage(formError!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
