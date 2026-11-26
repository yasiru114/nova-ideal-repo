import '../core/errors/api_exception.dart';
import '../models/billing.dart';
import '../services/payments_api.dart';
import 'base_controller.dart';

/// Invoices, the payment history and receipts. The checkout form itself
/// is `CheckoutController`.
class PaymentsController extends BaseController {
  PaymentsController(this._api);

  final PaymentsApi _api;

  List<Invoice> invoices = [];

  /// Every payment attempt, newest first.
  List<Payment> payments = [];

  Receipt? receipt;
  bool receiptLoading = false;
  ApiException? receiptError;

  /// Invoices still to pay, the one due soonest first.
  List<Invoice> get payable {
    final list = [
      for (final invoice in invoices)
        if (invoice.isPayable) invoice,
    ];
    list.sort((a, b) {
      final aDue = a.dueDate;
      final bDue = b.dueDate;
      if (aDue == null || bDue == null) return 0;
      return aDue.compareTo(bDue);
    });
    return list;
  }

  /// The invoice shown at the top of the Payments tab.
  Invoice? get currentInvoice => payable.isEmpty ? null : payable.first;

  Invoice? invoiceById(int id) {
    for (final invoice in invoices) {
      if (invoice.id == id) return invoice;
    }
    return null;
  }

  /// Payments that went through; each has a receipt.
  List<Payment> get successfulPayments => [
    for (final payment in payments)
      if (payment.succeeded) payment,
  ];

  Future<void> load() => runLoad(() async {
    final results = await Future.wait([_api.invoices(), _api.payments()]);
    invoices = results[0] as List<Invoice>;
    payments = results[1] as List<Payment>;
  });

  /// Pays an invoice (simulated) with what the checkout collected. The
  /// result is a [Payment] whose status is SUCCESS or FAILED; a decline
  /// is not an error. The lists are reloaded either way so the invoice
  /// shows its new state.
  Future<ActionResult<Payment>> pay(int invoiceId, PayInput input) async {
    final result = await runAction(() => _api.pay(invoiceId, input));
    if (!result.ignored) await _reloadQuietly();
    return result;
  }

  Future<void> loadReceipt(int paymentId) async {
    receipt = null;
    receiptError = null;
    receiptLoading = true;
    notify();
    try {
      receipt = await _api.receipt(paymentId);
    } on ApiException catch (e) {
      receiptError = e;
    } finally {
      receiptLoading = false;
      notify();
    }
  }

  Future<void> _reloadQuietly() async {
    try {
      final results = await Future.wait([_api.invoices(), _api.payments()]);
      invoices = results[0] as List<Invoice>;
      payments = results[1] as List<Payment>;
      loaded = true;
      error = null;
    } on ApiException {
      // The lists refresh the next time the tab is opened or pulled down.
    }
    notify();
  }
}
