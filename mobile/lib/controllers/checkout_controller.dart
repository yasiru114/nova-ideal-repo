import '../core/config/app_config.dart';
import '../core/errors/api_exception.dart';
import '../core/formatters/colombo_time.dart';
import '../core/utils/card_rules.dart';
import '../core/utils/validators.dart';
import '../models/billing.dart';
import '../models/enums.dart';
import '../models/payment_options.dart';
import '../services/payments_api.dart';
import 'base_controller.dart';
import 'payments_controller.dart';

/// The names of the checkout's form fields, used for
/// [CheckoutController.fieldErrors].
class CheckoutField {
  const CheckoutField._();

  static const String cardNumber = 'cardNumber';
  static const String expiry = 'expiry';
  static const String securityCode = 'securityCode';
  static const String holder = 'holder';
  static const String provider = 'provider';
  static const String walletNumber = 'walletNumber';
}

/// The checkout: the ways of paying the server offers, the one the
/// parent chose, and what is wrong with the form.
///
/// THE CARD NUMBER is handed to [pay] as an argument, checked, and cut
/// down to its last four digits, which is all that is sent. This
/// controller has no field that could keep it and never prints it.
class CheckoutController extends BaseController {
  // `required this._api` is passed by callers as `api:`.
  CheckoutController({
    required this._api,
    required this._payments,
    DateTime Function()? clock,
    this.processingTime = AppConfig.paymentProcessingTime,
  }) : _clock = clock ?? DateTime.now;

  final PaymentsApi _api;
  final PaymentsController _payments;
  final DateTime Function() _clock;

  /// The shortest time a payment shows "Processing payment".
  final Duration processingTime;

  /// What the server offers; null until it has answered.
  PaymentOptions? options;

  /// The chosen way of paying.
  PaymentMethod? method;

  /// The chosen bank or wallet.
  String? provider;

  /// What is wrong with the form, by [CheckoutField]: found on the phone
  /// before sending, or sent back by the server (400).
  Map<String, String> fieldErrors = const {};

  /// Why the last payment request failed, when it is not about one field
  /// (no connection, already paid ...). A declined payment is not a
  /// failure: it comes back as a [Payment].
  ApiException? failure;

  /// The ways of paying this version has a form for.
  List<PaymentOption> get methods => options?.usable ?? const [];

  /// The server's entry for the chosen method.
  PaymentOption? get selected => options?.option(method);

  /// Starts a fresh checkout: nothing wrong, no bank chosen, and the
  /// server's list of options, asked for again so that a bank the
  /// operator added is there.
  Future<void> open() {
    method = methods.isEmpty ? null : methods.first.method;
    provider = null;
    fieldErrors = const {};
    failure = null;
    return loadOptions();
  }

  /// Asks the server for the ways of paying. The chosen one is kept if
  /// it is still offered; otherwise the first one is chosen.
  Future<void> loadOptions() => runLoad(() async {
    options = await _api.paymentOptions();
    if (selected == null) {
      method = methods.isEmpty ? null : methods.first.method;
      provider = null;
    }
  });

  void chooseMethod(PaymentMethod chosen) {
    if (method == chosen || busy) return;
    method = chosen;
    provider = null;
    fieldErrors = const {};
    failure = null;
    notify();
  }

  void chooseProvider(String name) {
    if (busy) return;
    provider = name;
    fieldErrors = Map.of(fieldErrors)..remove(CheckoutField.provider);
    notify();
  }

  /// Removes the message of [field] once the parent starts correcting it.
  void clearError(String field) {
    if (!fieldErrors.containsKey(field)) return;
    fieldErrors = Map.of(fieldErrors)..remove(field);
    notify();
  }

  /// Removes every message: a test card has just filled in the form.
  void clearErrors() {
    if (fieldErrors.isEmpty) return;
    fieldErrors = const {};
    notify();
  }

  /// What "Use" on a test card fills in: its number, an expiry date two
  /// years ahead, a security code and [holder] as the name on the card.
  CardEntry entryFor(TestCard card, {String? holder}) {
    final today = ColomboTime.dayOf(_clock());
    final month = today.month.toString().padLeft(2, '0');
    final year = ((today.year + 2) % 100).toString().padLeft(2, '0');
    final name = (holder ?? '').trim();
    return CardEntry(
      number: CardRules.grouped(card.number),
      expiry: '$month/$year',
      securityCode: '123',
      holder: name.isEmpty ? 'Test Parent' : name,
    );
  }

  /// Checks the form of the chosen method and, when it is fine, pays
  /// [invoiceId]. With a problem in the form nothing is sent: the result
  /// is "ignored" and the problems are in [fieldErrors].
  ///
  /// [card] is what was typed into the card form and [walletNumber] the
  /// wallet's mobile number; each is only looked at for its own method.
  Future<ActionResult<Payment>> pay(
    int invoiceId, {
    CardEntry card = const CardEntry(),
    String walletNumber = '',
    bool simulateFailure = false,
  }) async {
    final chosen = method;
    if (chosen == null || busy) return const ActionResult.ignored();
    failure = null;
    fieldErrors = _problems(chosen, card, walletNumber);
    if (fieldErrors.isNotEmpty) {
      notify();
      return const ActionResult.ignored();
    }
    final byCard = chosen == PaymentMethod.card;
    final input = PayInput(
      method: chosen,
      // All of the card that leaves the phone.
      cardLast4: byCard ? CardRules.last4(card.number) : null,
      provider: byCard ? null : provider,
      simulateFailure: simulateFailure,
    );
    busy = true;
    notify();
    // The demo server answers at once; the wait keeps "Processing
    // payment" on screen long enough to be read.
    final wait = Future<void>.delayed(processingTime);
    final result = await _payments.pay(invoiceId, input);
    await wait;
    busy = false;
    final error = result.error;
    if (error != null) _showRefusal(chosen, error);
    notify();
    return result;
  }

  Map<String, String> _problems(
    PaymentMethod chosen,
    CardEntry card,
    String walletNumber,
  ) {
    switch (chosen) {
      case PaymentMethod.card:
        final today = ColomboTime.dayOf(_clock());
        return {
          CheckoutField.cardNumber: ?CardRules.number(card.number),
          CheckoutField.expiry: ?CardRules.expiry(card.expiry, today),
          CheckoutField.securityCode: ?CardRules.securityCode(
            card.securityCode,
          ),
          CheckoutField.holder: ?CardRules.holder(card.holder),
        };
      case PaymentMethod.onlineBanking:
        return {CheckoutField.provider: ?_providerProblem('Choose your bank')};
      case PaymentMethod.mobileWallet:
        return {
          CheckoutField.provider: ?_providerProblem('Choose your wallet'),
          CheckoutField.walletNumber: ?_walletNumberProblem(walletNumber),
        };
    }
  }

  /// The server's list decides which names are valid, not the app.
  String? _providerProblem(String message) {
    final offered = selected?.providers ?? const <String>[];
    return offered.contains(provider) ? null : message;
  }

  /// A wallet is tied to a mobile number, so it is checked like one.
  String? _walletNumberProblem(String number) => number.trim().isEmpty
      ? 'Enter the wallet\'s mobile number'
      : Validators.phone(number);

  /// A refusal about the form (400) goes under the field it is about;
  /// anything else is kept as [failure] for the banner above Pay.
  void _showRefusal(PaymentMethod chosen, ApiException error) {
    if (error.kind != ApiErrorKind.badRequest) {
      failure = error;
      return;
    }
    // The one field each method sends, and where it is on the form.
    final byCard = chosen == PaymentMethod.card;
    final sent = byCard ? 'cardLast4' : 'provider';
    final shown = byCard ? CheckoutField.cardNumber : CheckoutField.provider;
    // "Choose your bank from the list." comes without a field name.
    final message =
        error.fieldErrors[sent] ??
        (error.fieldErrors.isEmpty ? error.message : null);
    if (message == null) {
      failure = error;
    } else {
      fieldErrors = {shown: message};
    }
  }
}
