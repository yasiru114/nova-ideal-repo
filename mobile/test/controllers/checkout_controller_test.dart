import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/checkout_controller.dart';
import 'package:novasys_mobile/controllers/payments_controller.dart';
import 'package:novasys_mobile/core/config/app_config.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/core/utils/card_rules.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/services/payments_api.dart';

import '../support/fake_api.dart';
import '../support/fake_services.dart';
import '../support/fixtures.dart';

/// The checkout against a fake server that offers what the demo backend
/// offers (`payment_options.json`) and answers a payment with what the
/// live contract test recorded: `live_payment_approved.json`,
/// `live_payment_declined.json` and the refusals `live_error_payment_*`.
///
/// The card numbers are the two test cards the server lists, never a
/// real card.
void main() {
  const optionsPath = '/api/parent/payment-options';
  const payPath = '/api/parent/invoices/1/pay';

  // What a parent types for the approved test card.
  const card = CardEntry(
    number: '4242 4242 4242 4242',
    expiry: '12/28',
    securityCode: '123',
    holder: 'Nadeesha Perera',
  );

  late FakeApi api;
  late FakeClock clock;
  late PaymentsController payments;
  late CheckoutController checkout;

  /// A checkout that does not make the tests wait for "Processing
  /// payment".
  CheckoutController create({Duration processingTime = Duration.zero}) =>
      CheckoutController(
        api: PaymentsApi(api.client),
        payments: payments,
        clock: clock.call,
        processingTime: processingTime,
      );

  setUp(() {
    api = FakeApi()
      ..fixture('GET', optionsPath, 'payment_options')
      ..fixture('GET', '/api/parent/invoices', 'invoices')
      ..fixture('GET', '/api/parent/payments', 'payments')
      ..fixture('POST', payPath, 'live_payment_approved');
    // 25 November 2026, in the morning in Colombo.
    clock = FakeClock(DateTime.utc(2026, 11, 25, 3));
    payments = PaymentsController(PaymentsApi(api.client));
    checkout = create();
  });

  tearDown(() {
    checkout.dispose();
    payments.dispose();
  });

  /// The payment requests that reached the server.
  List<RecordedCall> sent() => api.callsTo('POST', payPath);

  /// A recorded refusal, answered with its own status.
  void refuse(String name) {
    final refusal = fixtureMap(name);
    api.reply('POST', payPath, refusal, status: refusal['status'] as int);
  }

  group('opening the checkout', () {
    test('the ways of paying come from the server, and the first one is '
        'chosen', () async {
      final gate = api.hold('GET', optionsPath);
      final opening = checkout.open();
      expect(checkout.loading, isTrue);
      expect(checkout.methods, isEmpty);
      expect(checkout.method, isNull);

      gate.complete();
      await opening;

      expect(checkout.loaded, isTrue);
      expect(checkout.error, isNull);
      expect(checkout.methods.map((option) => option.method), [
        PaymentMethod.card,
        PaymentMethod.onlineBanking,
        PaymentMethod.mobileWallet,
      ]);
      expect(checkout.method, PaymentMethod.card);
      expect(checkout.selected?.label, 'Debit / credit card');
      expect(checkout.provider, isNull);
      // It is a demo, and the server says so in its own words.
      expect(checkout.options?.demo, isTrue);
      expect(
        checkout.options?.notice,
        'Demo mode: no real payment is taken. Use the test cards below, '
        'never a real card.',
      );
      expect(checkout.options?.testCards, hasLength(2));
    });

    test('the banks and the wallets are the server\'s lists', () async {
      await checkout.open();

      checkout.chooseMethod(PaymentMethod.onlineBanking);
      expect(checkout.selected?.providers, [
        'Bank of Ceylon',
        "People's Bank",
        'Commercial Bank',
        'Sampath Bank',
        'Hatton National Bank',
        'Seylan Bank',
        'NDB Bank',
        'Nations Trust Bank',
      ]);

      checkout.chooseMethod(PaymentMethod.mobileWallet);
      expect(checkout.selected?.providers, [
        'eZ Cash',
        'mCash',
        'FriMi',
        'Genie',
      ]);
    });

    test('a way of paying this version has no form for is left out', () async {
      // HAND-WRITTEN: what a later server might add.
      final options = fixtureMap('payment_options');
      (options['methods'] as List).insert(0, {
        'method': 'CRYPTO',
        'label': 'Crypto',
        'providers': const <String>[],
      });
      api.reply('GET', optionsPath, options);

      await checkout.open();

      expect(checkout.methods, hasLength(3));
      expect(checkout.method, PaymentMethod.card);
    });

    test('the options cannot be loaded: the reason, nothing can be paid, '
        'and loading again brings them', () async {
      api.fail('GET', optionsPath, 500, 'Internal Server Error');

      await checkout.open();

      expect(checkout.error?.kind, ApiErrorKind.server);
      expect(checkout.loaded, isFalse);
      expect(checkout.methods, isEmpty);
      expect(checkout.method, isNull);
      expect((await checkout.pay(1, card: card)).ignored, isTrue);
      expect(sent(), isEmpty);

      api.fixture('GET', optionsPath, 'payment_options');
      await checkout.loadOptions();

      expect(checkout.error, isNull);
      expect(checkout.method, PaymentMethod.card);
    });

    test('opening it again starts afresh: the first way of paying, no '
        'bank and no messages', () async {
      await checkout.open();
      checkout
        ..chooseMethod(PaymentMethod.onlineBanking)
        ..chooseProvider('Sampath Bank');
      refuse('live_error_invoice_already_paid');
      await checkout.pay(1);
      expect(checkout.failure, isNotNull);

      await checkout.open();

      expect(checkout.method, PaymentMethod.card);
      expect(checkout.provider, isNull);
      expect(checkout.fieldErrors, isEmpty);
      expect(checkout.failure, isNull);
      // The list was asked for again: a bank added since is there.
      expect(api.callsTo('GET', optionsPath), hasLength(2));
    });

    test('a way of paying the server no longer offers is not kept', () async {
      await checkout.open();
      checkout
        ..chooseMethod(PaymentMethod.mobileWallet)
        ..chooseProvider('Genie');
      final options = fixtureMap('payment_options');
      (options['methods'] as List).removeLast();
      api.reply('GET', optionsPath, options);

      await checkout.loadOptions();

      expect(checkout.methods, hasLength(2));
      expect(checkout.method, PaymentMethod.card);
      expect(checkout.provider, isNull);
    });
  });

  group('paying by card', () {
    setUp(() => checkout.open());

    test('an empty form: every field says what is missing, and nothing '
        'is sent', () async {
      final result = await checkout.pay(1);

      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors, {
        CheckoutField.cardNumber: 'Enter the card number',
        CheckoutField.expiry: 'Enter the expiry date',
        CheckoutField.securityCode: 'Enter the security code',
        CheckoutField.holder: 'Enter the name on the card',
      });
      expect(checkout.failure, isNull);
      expect(checkout.busy, isFalse);
      expect(sent(), isEmpty);
    });

    test('a mistyped number, a card that has expired and a short code '
        'are caught on the phone', () async {
      final result = await checkout.pay(
        1,
        card: const CardEntry(
          number: '4242 4242 4242 4241',
          // The clock says November 2026.
          expiry: '10/26',
          securityCode: '12',
          holder: 'Nadeesha Perera',
        ),
      );

      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors, {
        CheckoutField.cardNumber: 'Check the card number',
        CheckoutField.expiry: 'This card has expired',
        CheckoutField.securityCode: 'The security code has 3 digits',
      });
      expect(sent(), isEmpty);
    });

    test('a message goes away when the parent corrects its field', () async {
      await checkout.pay(1);
      var notified = 0;
      checkout.addListener(() => notified++);

      checkout.clearError(CheckoutField.cardNumber);

      expect(checkout.fieldErrors.keys, [
        CheckoutField.expiry,
        CheckoutField.securityCode,
        CheckoutField.holder,
      ]);
      expect(notified, 1);
      // A field without a message: nothing to do, nobody is told.
      checkout.clearError(CheckoutField.cardNumber);
      expect(notified, 1);

      checkout.clearErrors();
      expect(checkout.fieldErrors, isEmpty);
      expect(notified, 2);
      checkout.clearErrors();
      expect(notified, 2);
    });

    test('only the last four digits of the card leave the phone', () async {
      final result = await checkout.pay(1, card: card);

      expect(result.ok, isTrue);
      expect(sent().single.json, {
        'method': 'CARD',
        'cardLast4': '4242',
        'simulateFailure': false,
      });
      // Not the number, the expiry date, the security code or the name,
      // in no request the app made.
      for (final call in api.calls) {
        final everything = '${call.path} ${call.query} ${call.text}';
        expect(everything, isNot(contains('4242 4242')), reason: '$call');
        expect(everything, isNot(contains('42424242')), reason: '$call');
        expect(everything, isNot(contains('12/28')), reason: '$call');
        expect(everything, isNot(contains('Nadeesha')), reason: '$call');
      }
      expect(sent().single.text, isNot(contains('123')));
    });

    test('the approved test card: one tap fills in the form, and the '
        'payment goes through', () async {
      final testCard = checkout.options!.testCards.first;
      expect(testCard.label, 'Payment approved');
      expect(testCard.approves, isTrue);

      final entry = checkout.entryFor(testCard, holder: ' Nadeesha Perera ');

      expect(entry.number, '4242 4242 4242 4242');
      // Two years after today (November 2026).
      expect(entry.expiry, '11/28');
      expect(entry.securityCode, '123');
      expect(entry.holder, 'Nadeesha Perera');

      final result = await checkout.pay(1, card: entry);

      expect(result.ok, isTrue);
      expect(sent().single.json['cardLast4'], '4242');
      expect(result.value?.succeeded, isTrue);
      expect(result.value?.receiptNo, 'RCP-000010');
      expect(result.value?.methodDetail, 'Card ending 4242');
      expect(checkout.fieldErrors, isEmpty);
      expect(checkout.failure, isNull);
      expect(checkout.busy, isFalse);
    });

    test('the declined test card: the answer is a failed payment with '
        'the bank\'s reason, not an error', () async {
      api.fixture('POST', payPath, 'live_payment_declined');
      final testCard = checkout.options!.testCards.last;
      expect(testCard.label, 'Payment declined');
      expect(testCard.approves, isFalse);

      final entry = checkout.entryFor(testCard);
      // Nobody is signed in here: the form still gets a name.
      expect(entry.number, '4000 0000 0000 0002');
      expect(entry.holder, 'Test Parent');
      expect(checkout.entryFor(testCard, holder: '  ').holder, 'Test Parent');

      final result = await checkout.pay(1, card: entry);

      expect(result.ok, isTrue);
      expect(sent().single.json['cardLast4'], '0002');
      expect(result.value?.succeeded, isFalse);
      expect(result.value?.status, PaymentStatus.failed);
      expect(
        result.value?.failureReason,
        'Your bank declined the payment. No money was taken.',
      );
      expect(result.value?.methodDetail, 'Card ending 0002');
      expect(result.value?.receiptNo, isNull);
      expect(checkout.failure, isNull);
      expect(checkout.fieldErrors, isEmpty);
    });

    test('"Demo: simulate a failed payment" is sent with the payment', () async {
      await checkout.pay(1, card: card, simulateFailure: true);

      expect(sent().single.json, {
        'method': 'CARD',
        'cardLast4': '4242',
        'simulateFailure': true,
      });
    });

    test('the server refuses the digits (400): its words appear under '
        'the card number', () async {
      refuse('live_error_payment_card_digits');

      final result = await checkout.pay(1, card: card);

      expect(result.error?.kind, ApiErrorKind.badRequest);
      expect(checkout.fieldErrors, {
        CheckoutField.cardNumber: 'Enter a valid card number',
      });
      expect(checkout.failure, isNull);
      expect(checkout.busy, isFalse);
    });

    test('a refusal that names no field ("Enter the card number.") is '
        'shown under the card number too', () async {
      refuse('live_error_payment_card_missing');

      await checkout.pay(1, card: card);

      expect(checkout.fieldErrors, {
        CheckoutField.cardNumber: 'Enter the card number.',
      });
      expect(checkout.failure, isNull);
    });

    test('paying again after a refusal sends the form again', () async {
      refuse('live_error_payment_card_digits');
      await checkout.pay(1, card: card);
      api.fixture('POST', payPath, 'live_payment_approved');

      final result = await checkout.pay(1, card: card);

      expect(result.value?.succeeded, isTrue);
      expect(checkout.fieldErrors, isEmpty);
      expect(sent(), hasLength(2));
    });
  });

  group('paying by online banking', () {
    setUp(() async {
      await checkout.open();
      checkout.chooseMethod(PaymentMethod.onlineBanking);
    });

    test('no bank chosen: it says so, and nothing is sent', () async {
      final result = await checkout.pay(1);

      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors, {
        CheckoutField.provider: 'Choose your bank',
      });
      expect(sent(), isEmpty);
    });

    test('choosing a bank takes the message away', () async {
      await checkout.pay(1);

      checkout.chooseProvider('Sampath Bank');

      expect(checkout.provider, 'Sampath Bank');
      expect(checkout.fieldErrors, isEmpty);
    });

    test('the bank is sent, and nothing of a card', () async {
      checkout.chooseProvider('Sampath Bank');

      // What may still stand in the card form is not looked at.
      final result = await checkout.pay(1, card: card);

      expect(result.ok, isTrue);
      expect(sent().single.json, {
        'method': 'ONLINE_BANKING',
        'provider': 'Sampath Bank',
        'simulateFailure': false,
      });
    });

    test('only a bank from the server\'s list is accepted', () async {
      checkout.chooseProvider('Bank of Nowhere');

      final result = await checkout.pay(1);

      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors[CheckoutField.provider], 'Choose your bank');
      expect(sent(), isEmpty);
    });

    test('the server refuses the bank (400): its words appear under the '
        'list of banks', () async {
      checkout.chooseProvider('Sampath Bank');
      refuse('live_error_payment_bank_missing');

      final result = await checkout.pay(1);

      expect(result.error?.kind, ApiErrorKind.badRequest);
      expect(checkout.fieldErrors, {
        CheckoutField.provider: 'Choose your bank from the list.',
      });
      expect(checkout.failure, isNull);
    });
  });

  group('paying with a mobile wallet', () {
    setUp(() async {
      await checkout.open();
      checkout.chooseMethod(PaymentMethod.mobileWallet);
    });

    test('no wallet and no number: both are asked for', () async {
      final result = await checkout.pay(1);

      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors, {
        CheckoutField.provider: 'Choose your wallet',
        CheckoutField.walletNumber: "Enter the wallet's mobile number",
      });
      expect(sent(), isEmpty);
    });

    test('the wallet\'s number is checked like a mobile number', () async {
      checkout.chooseProvider('eZ Cash');

      final result = await checkout.pay(1, walletNumber: '12345');

      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors, {
        CheckoutField.walletNumber: 'Enter a valid mobile number',
      });
      expect(sent(), isEmpty);
    });

    test('the wallet is sent; its number stays on the phone', () async {
      checkout.chooseProvider('eZ Cash');

      final result = await checkout.pay(1, walletNumber: '077 123 4567');

      expect(result.ok, isTrue);
      expect(sent().single.json, {
        'method': 'MOBILE_WALLET',
        'provider': 'eZ Cash',
        'simulateFailure': false,
      });
      expect(sent().single.text, isNot(contains('077')));
    });

    test('a bank is not a wallet: the choice does not carry over', () async {
      checkout
        ..chooseMethod(PaymentMethod.onlineBanking)
        ..chooseProvider('Sampath Bank')
        ..chooseMethod(PaymentMethod.mobileWallet);

      expect(checkout.provider, isNull);
      final result = await checkout.pay(1, walletNumber: '0771234567');
      expect(result.ignored, isTrue);
      expect(checkout.fieldErrors[CheckoutField.provider], 'Choose your wallet');
    });
  });

  group('changing the way of paying', () {
    setUp(() => checkout.open());

    test('the messages of the form before are dropped', () async {
      await checkout.pay(1);
      expect(checkout.fieldErrors, isNotEmpty);

      checkout.chooseMethod(PaymentMethod.onlineBanking);

      expect(checkout.method, PaymentMethod.onlineBanking);
      expect(checkout.selected?.label, 'Online banking');
      expect(checkout.fieldErrors, isEmpty);
      expect(checkout.failure, isNull);
    });

    test('choosing the way that is already chosen changes nothing', () async {
      await checkout.pay(1);
      var notified = 0;
      checkout.addListener(() => notified++);

      checkout.chooseMethod(PaymentMethod.card);

      expect(notified, 0);
      expect(checkout.fieldErrors, isNotEmpty);
    });
  });

  group('what the form cannot fix', () {
    setUp(() => checkout.open());

    test('the invoice was paid meanwhile (409): the server\'s reason, for '
        'the banner above Pay', () async {
      refuse('live_error_invoice_already_paid');

      final result = await checkout.pay(1, card: card);

      expect(result.error?.kind, ApiErrorKind.conflict);
      expect(checkout.failure?.message, 'This invoice has already been paid.');
      expect(checkout.fieldErrors, isEmpty);
      expect(checkout.busy, isFalse);
    });

    test('no connection: the reason; paying again clears it', () async {
      api.offline('POST', payPath);

      final result = await checkout.pay(1, card: card);

      expect(result.error?.isConnectivity, isTrue);
      expect(checkout.failure?.isConnectivity, isTrue);
      expect(checkout.fieldErrors, isEmpty);

      api.fixture('POST', payPath, 'live_payment_approved');
      final again = await checkout.pay(1, card: card);

      expect(again.value?.succeeded, isTrue);
      expect(checkout.failure, isNull);
    });

    test('a refusal about something the form does not show stays a '
        'reason above Pay', () async {
      // HAND-WRITTEN in the backend's error format: the app always sends
      // a method, so the live test cannot record this.
      api.fail(
        'POST',
        payPath,
        400,
        'Please correct the highlighted fields',
        fieldErrors: {'method': 'must not be null'},
      );

      await checkout.pay(1, card: card);

      expect(checkout.fieldErrors, isEmpty);
      expect(
        checkout.failure?.message,
        'Please correct the highlighted fields',
      );
    });
  });

  group('while the payment is processed', () {
    test('"Processing payment" stays for its time even when the server '
        'answers at once', () async {
      // Unless a test says otherwise the app's own time is used.
      final real = CheckoutController(
        api: PaymentsApi(api.client),
        payments: payments,
      );
      expect(real.processingTime, AppConfig.paymentProcessingTime);
      expect(real.processingTime, const Duration(milliseconds: 1200));
      real.dispose();

      checkout.dispose();
      checkout = create(processingTime: const Duration(milliseconds: 120));
      await checkout.open();
      final watch = Stopwatch()..start();

      final paying = checkout.pay(1, card: card);
      expect(checkout.busy, isTrue);
      final result = await paying;

      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(110));
      expect(result.ok, isTrue);
      expect(checkout.busy, isFalse);
    });

    test('nothing can be changed and a second tap does not pay twice', () async {
      await checkout.open();
      final gate = api.hold('POST', payPath);

      final paying = checkout.pay(1, card: card);
      expect(checkout.busy, isTrue);

      expect((await checkout.pay(1, card: card)).ignored, isTrue);
      checkout
        ..chooseMethod(PaymentMethod.onlineBanking)
        ..chooseProvider('Sampath Bank');
      expect(checkout.method, PaymentMethod.card);
      expect(checkout.provider, isNull);

      gate.complete();
      expect((await paying).ok, isTrue);
      expect(sent(), hasLength(1));
      expect(checkout.busy, isFalse);
    });

    test('afterwards the Payments tab has the new state', () async {
      await checkout.open();
      await payments.load();
      final loads = api.callsTo('GET', '/api/parent/invoices').length;

      await checkout.pay(1, card: card);

      expect(api.callsTo('GET', '/api/parent/invoices'), hasLength(loads + 1));
    });
  });
}
