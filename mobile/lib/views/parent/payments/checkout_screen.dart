import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/checkout_controller.dart';
import '../../../controllers/payments_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/text/labels.dart';
import '../../../models/billing.dart';
import '../../common/app_top_bar.dart';
import '../../common/async_body.dart';
import '../../common/buttons.dart';
import '../../common/fallback_screens.dart';
import '../../common/load_on_start.dart';
import '../../common/state_views.dart';
import '../../common/status_chip.dart';
import 'checkout_fields.dart';
import 'checkout_form.dart';
import 'payment_processing_view.dart';

/// The demo checkout: choose a way of paying, fill in its form and pay.
///
/// Nothing here is real money, and the screen says so. A card number
/// typed here stays in this screen's text field: only its last four
/// digits are sent, and the form is emptied when the attempt is over.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.invoiceId});

  final int invoiceId;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> with LoadOnStart {
  final CheckoutFields _fields = CheckoutFields();

  // Set once a payment attempt was made, so this screen keeps showing
  // "Processing payment" while the result screen slides in over it.
  bool _attempted = false;

  @override
  void onStart() => context.read<CheckoutController>().open();

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  Future<void> _pay({bool simulateFailure = false}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final navigator = Navigator.of(context);
    final result = await context.read<CheckoutController>().pay(
      widget.invoiceId,
      card: _fields.card,
      walletNumber: _fields.walletNumber.text,
      simulateFailure: simulateFailure,
    );
    final payment = result.value;
    // Without a payment the form stays: its problem is shown on it.
    if (!mounted || payment == null) return;
    // Approved or declined, the attempt is over: the card details go.
    _fields.clear();
    _attempted = true;
    navigator.pushReplacementNamed(
      Routes.paymentResult,
      arguments: PaymentResultArgs(
        payment: payment,
        invoiceId: widget.invoiceId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final invoice = context.watch<PaymentsController>().invoiceById(
      widget.invoiceId,
    );
    if (invoice == null) {
      return NotFoundScreen(
        message: context.tr('This invoice could not be found.'),
      );
    }
    final checkout = context.watch<CheckoutController>();
    final processing = checkout.busy || _attempted;
    final settled = !invoice.isPayable && !processing;
    final canPay =
        !settled &&
        !processing &&
        checkout.loaded &&
        checkout.methods.isNotEmpty;
    return PopScope(
      // A payment that is on its way cannot be walked away from.
      canPop: !checkout.busy,
      child: AppPage(
        title: context.tr('Checkout'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: DemoBadge(label: context.tr('Demo mode')),
          ),
        ],
        bottomBar: canPay ? _payButtons(invoice) : null,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: processing
              ? PaymentProcessingView(
                  key: const ValueKey('processing'),
                  amount: Fmt.money(invoice.amount),
                  paidWith: _paidWith(checkout),
                )
              : settled
              ? _settled(invoice)
              : _form(invoice, checkout),
        ),
      ),
    );
  }

  /// "Sampath Bank", "eZ Cash" or, for a card, the method's own name.
  String _paidWith(CheckoutController checkout) =>
      checkout.provider ??
      checkout.selected?.label ??
      context.tr(Labels.paymentMethod(checkout.method));

  Widget _payButtons(Invoice invoice) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(
          label: context.tr('Pay {amount}', {
            'amount': Fmt.moneyShort(invoice.amount),
          }),
          icon: Icons.lock_outline_rounded,
          onPressed: _pay,
        ),
        TextButton(
          onPressed: () => _pay(simulateFailure: true),
          child: Text(context.tr('Demo: simulate a failed payment')),
        ),
      ],
    );
  }

  Widget _settled(Invoice invoice) {
    return ScrollableFill(
      key: const ValueKey('settled'),
      child: EmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: context.tr('Nothing to pay'),
        message: context.tr('Invoice {number} is already settled.', {
          'number': invoice.invoiceNo ?? '',
        }),
        actionLabel: context.tr('Back to payments'),
        onAction: () => Navigator.of(context).pop(),
      ),
    );
  }

  Widget _form(Invoice invoice, CheckoutController checkout) {
    return AsyncBody(
      key: const ValueKey('form'),
      loading: checkout.loading,
      loaded: checkout.loaded,
      error: checkout.error,
      onRetry: checkout.loadOptions,
      isEmpty: checkout.methods.isEmpty,
      empty: EmptyState(
        icon: Icons.credit_card_off_rounded,
        title: context.tr('Paying is not available right now'),
        message: context.tr('Please try again in a little while.'),
      ),
      builder: (_) =>
          CheckoutForm(invoice: invoice, checkout: checkout, fields: _fields),
    );
  }
}
