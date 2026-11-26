import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novasys_mobile/app.dart';
import 'package:novasys_mobile/services/token_storage.dart';
import 'package:novasys_mobile/views/common/app_text_field.dart';
import 'package:novasys_mobile/views/common/buttons.dart';
import 'package:novasys_mobile/views/common/choices.dart';
import 'package:novasys_mobile/views/common/state_views.dart';
import 'package:novasys_mobile/views/parent/payments/checkout_form.dart';
import 'package:novasys_mobile/views/parent/payments/checkout_screen.dart';
import 'package:novasys_mobile/views/parent/payments/payment_processing_view.dart';
import 'package:novasys_mobile/views/parent/payments/payment_result_screen.dart';
import 'package:novasys_mobile/views/parent/payments/payments_tab.dart';
import 'package:novasys_mobile/views/parent/payments/receipt_screen.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fixtures.dart';
import '../support/samples.dart';

/// The demo checkout as the demo parent (Nadeesha Perera) sees it: from
/// the Payments tab to the form of each way of paying, "Processing
/// payment", the result and the receipt.
///
/// The fake server offers what the demo backend offers
/// (`payment_options.json`) and answers a payment with what the live
/// contract test recorded. The card numbers are the server's two test
/// cards, never a real card.
void main() {
  const payPath = '/api/parent/invoices/1/pay';
  const optionsPath = '/api/parent/payment-options';
  const notOnPhone =
      'Your card number stays on this phone. NovaSys receives only '
      'its last 4 digits, and this form is cleared after the payment.';

  late FakeApi api;

  setUpAll(loadAppFont);

  setUp(() => api = demoParentServer());

  /// A recorded answer to a payment, as it would be for the demo
  /// parent's November invoice (the recording is of a test account's).
  Map<String, dynamic> answer(
    String name, [
    Map<String, dynamic> changes = const {},
  ]) => fixtureWith(name, {
    'invoiceId': 1,
    'invoiceNo': 'INV-202611-00001',
    'amount': 10560.00,
    'parentName': 'Nadeesha Perera',
    ...changes,
  });

  /// A recorded refusal, answered with its own status.
  void refuse(String name) {
    final refusal = fixtureMap(name);
    api.reply('POST', payPath, refusal, status: refusal['status'] as int);
  }

  /// The payment requests that reached the server.
  List<RecordedCall> sent() => api.callsTo('POST', payPath);

  /// Starts the app signed in and opens the Payments tab.
  Future<void> openPayments(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
  }) async {
    usePhone(tester, size: size, textScale: textScale);
    await tester.pumpWidget(
      NovaSysApp(
        overrides: fakeOverrides(
          api,
          tokens: MemoryTokenStorage('saved.token'),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Payments'),
      ),
    );
    await settle(tester);
    expect(find.byType(PaymentsTab), findsOneWidget);
  }

  /// From the Payments tab to the checkout of the November invoice.
  Future<void> openCheckout(
    WidgetTester tester, {
    Size size = phoneScreen,
    double textScale = 1,
  }) async {
    await openPayments(tester, size: size, textScale: textScale);
    await tapVisible(
      tester,
      find.widgetWithText(PrimaryButton, 'Pay LKR 10,560'),
    );
    await settle(tester);
    expect(find.byType(CheckoutScreen), findsOneWidget);
  }

  /// The box of the field named [label].
  Finder field(String label) => find.descendant(
    of: find.widgetWithText(AppTextField, label),
    matching: find.byType(TextFormField),
  );

  /// What stands in the field named [label].
  String textIn(WidgetTester tester, String label) =>
      tester.widget<TextFormField>(field(label)).controller!.text;

  /// The list the checkout form scrolls in.
  Finder formList() => find
      .descendant(
        of: find.byType(CheckoutForm),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Scrolls the form until [finder] is on screen.
  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 120, scrollable: formList());
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Chooses a way of paying and waits for its form. The choices are
  /// near the top of the form, so the form is scrolled back first.
  Future<void> choose(WidgetTester tester, String method) async {
    tester.state<ScrollableState>(formList()).position.jumpTo(0);
    await tester.pump();
    await show(tester, find.widgetWithText(OptionTile, method));
    await tester.tap(find.widgetWithText(OptionTile, method));
    await settle(tester);
  }

  /// Taps one of the test cards under the card form.
  Future<void> useTestCard(WidgetTester tester, String outcome) async {
    await show(tester, find.text(outcome));
    await tester.tap(find.text(outcome));
    await tester.pump();
  }

  Finder payButton() => find.widgetWithText(PrimaryButton, 'Pay LKR 10,560');

  Future<void> tapPay(WidgetTester tester) async {
    await tester.tap(payButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Lets "Processing payment" take its time and the result slide in.
  Future<void> finishPayment(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('the Payments tab', () {
    testWidgets('the history says what each payment was made with', (
      tester,
    ) async {
      await openPayments(tester);

      await tester.scrollUntilVisible(
        find.text('Payment history'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(PaymentsTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await settle(tester);
      expect(find.text('Paid 8 Oct · Card ending 4242'), findsOneWidget);
      expect(find.text('Paid 8 Sep · Card ending 4242'), findsOneWidget);
    });

    testWidgets('a declined attempt, a bank and a payment from before '
        'the app knew what was paid with', (tester) async {
      // HAND-WRITTEN from the recorded history: the bank's name is what
      // the live test checks for a bank payment, and the last entry has
      // no methodDetail, as payments made before this version.
      final history = fixtureList('live_payments');
      api.reply('GET', '/api/parent/payments', [
        history.last,
        {...history.first as Map, 'id': 11, 'billingMonth': '2026-10'}
          ..['method'] = 'ONLINE_BANKING'
          ..['methodDetail'] = 'Sampath Bank',
        {...history.first as Map, 'id': 12, 'billingMonth': '2026-09'}
          ..remove('methodDetail'),
      ]);
      await openPayments(tester);

      await tester.scrollUntilVisible(
        find.text('September 2026'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(PaymentsTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await settle(tester);

      expect(find.text('Failed 25 Nov · Card ending 0002'), findsOneWidget);
      expect(find.text('Not charged'), findsOneWidget);
      expect(find.text('Paid 25 Nov · Sampath Bank'), findsOneWidget);
      expect(find.text('Paid 25 Nov · card'), findsOneWidget);
    });

    testWidgets('a payment opens its receipt, which says what was paid '
        'with', (tester) async {
      api.fixture('GET', '/api/parent/payments/2/receipt', 'live_receipt');
      await openPayments(tester);

      await tapVisible(tester, find.text('Paid 8 Oct · Card ending 4242'));
      await settle(tester);

      expect(find.byType(ReceiptScreen), findsOneWidget);
      expect(find.text('RCP-000010'), findsOneWidget);
      expect(find.text('Method'), findsOneWidget);
      expect(find.text('Debit / credit card'), findsOneWidget);
      expect(find.text('Paid with'), findsOneWidget);
      expect(find.text('Card ending 4242'), findsOneWidget);
      expect(find.text('Live Test Payer · +94761547827'), findsOneWidget);
      expect(
        find.text(
          'This receipt comes from a simulated payment. No money was moved.',
        ),
        findsOneWidget,
      );
    });
  });

  group('the checkout', () {
    testWidgets('says it is a demo, what is paid, and offers the ways of '
        'paying the server lists', (tester) async {
      await openCheckout(tester);

      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('DEMO MODE'), findsOneWidget);
      expect(find.text('Paying to NovaSys'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('LKR 10,560.00'), findsOneWidget);
      // The server's own sentence.
      expect(
        find.text(
          'Demo mode: no real payment is taken. Use the test cards below, '
          'never a real card.',
        ),
        findsOneWidget,
      );
      expect(find.text('How would you like to pay?'), findsOneWidget);
      expect(
        tester.widgetList<OptionTile>(find.byType(OptionTile)).map(
          (tile) => (tile.title, tile.subtitle, tile.selected),
        ),
        [
          ('Debit / credit card', 'Visa or Mastercard', true),
          ('Online banking', 'Pay from your bank account', false),
          ('Mobile wallet', 'Pay from your phone wallet', false),
        ],
      );
      expect(payButton(), findsOneWidget);
      expect(find.text('Demo: simulate a failed payment'), findsOneWidget);
      // Opening the checkout asked for the options, and paid nothing.
      expect(api.callsTo('GET', optionsPath), hasLength(1));
      expect(sent(), isEmpty);
      expect(api.unhandled, isEmpty);
    });

    testWidgets('a way of paying the server adds or takes away shows at '
        'once: the app has no list of its own', (tester) async {
      // HAND-WRITTEN change to the recorded options.
      final options = fixtureMap('payment_options');
      final methods = options['methods'] as List;
      methods.removeAt(0);
      ((methods.first as Map)['providers'] as List).add('Cargills Bank');
      api.reply('GET', optionsPath, {...options, 'testCards': const []});

      await openCheckout(tester);

      expect(find.byType(OptionTile), findsNWidgets(2));
      expect(find.text('Debit / credit card'), findsNothing);
      // The first one offered is chosen: online banking.
      expect(find.text('Choose your bank'), findsOneWidget);
      await show(tester, find.widgetWithText(ChoicePill, 'Cargills Bank'));
      expect(find.byType(ChoicePill), findsNWidgets(9));
    });

    testWidgets('the options cannot be loaded: the reason and Retry, and '
        'nothing can be paid', (tester) async {
      api.fail('GET', optionsPath, 500, 'Internal Server Error');

      await openCheckout(tester);

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('The server had a problem'), findsOneWidget);
      expect(payButton(), findsNothing);
      expect(find.text('Demo: simulate a failed payment'), findsNothing);

      api.fixture('GET', optionsPath, 'payment_options');
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.byType(ErrorState), findsNothing);
      expect(find.text('How would you like to pay?'), findsOneWidget);
      expect(payButton(), findsOneWidget);
    });

    testWidgets('the server offers no way of paying: it says so', (
      tester,
    ) async {
      api.reply('GET', optionsPath, {
        ...fixtureMap('payment_options'),
        'methods': const <Object>[],
      });

      await openCheckout(tester);

      expect(find.text('Paying is not available right now'), findsOneWidget);
      expect(find.text('Please try again in a little while.'), findsOneWidget);
      expect(payButton(), findsNothing);
    });
  });

  group('paying by card', () {
    testWidgets('the form: four fields, the test cards, and where the '
        'card number goes', (tester) async {
      await openCheckout(tester);

      for (final label in [
        'Card number',
        'Expiry date',
        'Security code',
        'Name on card',
      ]) {
        expect(field(label), findsOneWidget, reason: label);
        expect(textIn(tester, label), isEmpty, reason: label);
      }
      await show(tester, find.text('Test cards'));
      expect(find.text('Tap one to fill in the form.'), findsOneWidget);
      // What the server lists, in its words.
      await show(tester, find.text('Payment declined'));
      expect(find.text('Payment approved'), findsOneWidget);
      expect(find.text('4242 4242 4242 4242'), findsOneWidget);
      expect(find.text('4000 0000 0000 0002'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Use the test card 4242 4242 4242 4242: Payment approved',
        ),
        findsOneWidget,
      );
      await show(tester, find.text(notOnPhone));
      expect(find.text(notOnPhone), findsOneWidget);
    });

    testWidgets('the number is grouped in fours while it is typed and '
        'the brand appears', (tester) async {
      await openCheckout(tester);
      // The picture of the card and the field know no brand yet.
      expect(find.text('Card'), findsOneWidget);
      expect(find.text('Visa'), findsNothing);
      expect(find.text('••••  ••••  ••••  ••••'), findsOneWidget);

      await tester.enterText(field('Card number'), '42424');
      await tester.pump();

      expect(textIn(tester, 'Card number'), '4242 4');
      // In the field and on the picture.
      expect(find.text('Visa'), findsNWidgets(2));
      expect(find.text('Card'), findsNothing);

      // Anything that is not a digit is dropped, and so is a seventeenth
      // digit.
      await tester.enterText(field('Card number'), '4242-4242 4242x42429');
      await tester.pump();

      expect(textIn(tester, 'Card number'), '4242 4242 4242 4242');
      // The picture shows the last four digits only.
      expect(find.text('••••  ••••  ••••  4242'), findsOneWidget);

      await tester.enterText(field('Card number'), '5555555555554444');
      await tester.pump();

      expect(textIn(tester, 'Card number'), '5555 5555 5555 4444');
      expect(find.text('Mastercard'), findsNWidgets(2));
      expect(find.text('Visa'), findsNothing);
    });

    testWidgets('the expiry date gets its slash, and the security code '
        'stops at three digits', (tester) async {
      await openCheckout(tester);

      await tester.enterText(field('Expiry date'), '1');
      expect(textIn(tester, 'Expiry date'), '1');
      await tester.enterText(field('Expiry date'), '12');
      expect(textIn(tester, 'Expiry date'), '12/');
      await tester.enterText(field('Expiry date'), '1228');
      expect(textIn(tester, 'Expiry date'), '12/28');
      await tester.enterText(field('Expiry date'), '12/2899');
      expect(textIn(tester, 'Expiry date'), '12/28');

      await tester.enterText(field('Security code'), '12a345');
      expect(textIn(tester, 'Security code'), '123');
    });

    testWidgets('Pay with an empty form: every field says what is '
        'missing, nothing is sent, and typing takes a message away', (
      tester,
    ) async {
      await openCheckout(tester);

      await tapPay(tester);

      expect(find.text('Enter the card number'), findsOneWidget);
      expect(find.text('Enter the expiry date'), findsOneWidget);
      expect(find.text('Enter the security code'), findsOneWidget);
      expect(find.text('Enter the name on the card'), findsOneWidget);
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.byType(PaymentProcessingView), findsNothing);
      expect(sent(), isEmpty);

      await tester.enterText(field('Card number'), '4242');
      await tester.pump();

      expect(find.text('Enter the card number'), findsNothing);
      expect(find.text('Enter the expiry date'), findsOneWidget);
    });

    testWidgets('what is typed wrong is said under its field', (tester) async {
      await openCheckout(tester);
      await tester.enterText(field('Card number'), '4242 4242 4242 4241');
      await tester.enterText(field('Expiry date'), '0120');
      await tester.enterText(field('Security code'), '12');
      await tester.enterText(field('Name on card'), 'Nadeesha Perera');

      await tapPay(tester);

      expect(find.text('Check the card number'), findsOneWidget);
      expect(find.text('This card has expired'), findsOneWidget);
      expect(find.text('The security code has 3 digits'), findsOneWidget);
      expect(sent(), isEmpty);
    });

    testWidgets('the approved test card: one tap fills in the form, only '
        'the last four digits are sent, and the payment is confirmed', (
      tester,
    ) async {
      api.reply('POST', payPath, answer('live_payment_approved'));
      await openCheckout(tester);
      // Messages from an earlier try go when a test card is used.
      await tapPay(tester);
      expect(find.text('Enter the card number'), findsOneWidget);

      await useTestCard(tester, 'Payment approved');

      expect(textIn(tester, 'Card number'), '4242 4242 4242 4242');
      expect(
        textIn(tester, 'Expiry date'),
        matches(RegExp(r'^(0[1-9]|1[0-2])/\d{2}$')),
      );
      expect(textIn(tester, 'Security code'), '123');
      // The name of the parent who is billed.
      expect(textIn(tester, 'Name on card'), 'Nadeesha Perera');
      expect(find.text('Enter the card number'), findsNothing);
      expect(find.text('Enter the name on the card'), findsNothing);

      final gate = api.hold('POST', payPath);
      await tapPay(tester);

      // While the payment is on its way: no form and no Pay button.
      expect(find.byType(PaymentProcessingView), findsOneWidget);
      expect(find.text('Processing payment'), findsOneWidget);
      expect(
        find.text('LKR 10,560.00 · Debit / credit card'),
        findsOneWidget,
      );
      expect(find.text('Please keep this screen open.'), findsOneWidget);
      expect(payButton(), findsNothing);
      expect(find.text('Demo: simulate a failed payment'), findsNothing);

      gate.complete();
      await finishPayment(tester);

      expect(find.byType(PaymentResultScreen), findsOneWidget);
      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(find.text('RCP-000010'), findsOneWidget);
      expect(find.text('LKR 10,560.00'), findsOneWidget);
      expect(find.text('Debit / credit card'), findsOneWidget);
      expect(find.text('Paid with'), findsOneWidget);
      expect(find.text('Card ending 4242'), findsOneWidget);

      // All of the card that left the phone: its last four digits.
      expect(sent().single.json, {
        'method': 'CARD',
        'cardLast4': '4242',
        'simulateFailure': false,
      });
      for (final call in api.calls) {
        final everything = '${call.path} ${call.query} ${call.text}';
        expect(everything, isNot(contains('4242 4242')), reason: '$call');
        expect(everything, isNot(contains('42424242')), reason: '$call');
      }
    });

    testWidgets('"View receipt" opens the receipt of the new payment', (
      tester,
    ) async {
      api
        ..reply('POST', payPath, answer('live_payment_approved'))
        ..fixture('GET', '/api/parent/payments/10/receipt', 'live_receipt');
      await openCheckout(tester);
      await useTestCard(tester, 'Payment approved');
      await tapPay(tester);
      await finishPayment(tester);

      await tester.tap(find.text('View receipt'));
      await settle(tester);

      expect(find.byType(ReceiptScreen), findsOneWidget);
      expect(find.text('RCP-000010'), findsOneWidget);
      expect(find.text('Card ending 4242'), findsOneWidget);
      // Back leads to the Payments tab, not to the form again.
      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester);
      expect(find.byType(PaymentsTab), findsOneWidget);
      expect(find.byType(CheckoutScreen), findsNothing);
    });

    testWidgets('the declined test card: "Payment failed" with the '
        'bank\'s reason, and "Try again" opens an empty form', (tester) async {
      api.reply('POST', payPath, answer('live_payment_declined'));
      await openCheckout(tester);

      await useTestCard(tester, 'Payment declined');
      expect(textIn(tester, 'Card number'), '4000 0000 0000 0002');
      await tapPay(tester);
      await finishPayment(tester);

      expect(find.byType(PaymentResultScreen), findsOneWidget);
      expect(find.text('Payment failed'), findsOneWidget);
      expect(
        find.text('Your bank declined the payment. No money was taken.'),
        findsOneWidget,
      );
      expect(find.text('Tried with'), findsOneWidget);
      expect(find.text('Card ending 0002'), findsOneWidget);
      expect(find.text('INV-202611-00001'), findsOneWidget);
      expect(sent().single.json['cardLast4'], '0002');

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.byType(PaymentResultScreen), findsNothing);
      // Nothing of the card is left in the form.
      for (final label in [
        'Card number',
        'Expiry date',
        'Security code',
        'Name on card',
      ]) {
        expect(textIn(tester, label), isEmpty, reason: label);
      }
      expect(payButton(), findsOneWidget);
    });

    testWidgets('"Demo: simulate a failed payment" asks the server to '
        'decline the payment', (tester) async {
      api.reply('POST', payPath, answer('live_payment_declined'));
      await openCheckout(tester);
      await useTestCard(tester, 'Payment approved');

      await tester.tap(find.text('Demo: simulate a failed payment'));
      await finishPayment(tester);

      expect(sent().single.json, {
        'method': 'CARD',
        'cardLast4': '4242',
        'simulateFailure': true,
      });
      expect(find.text('Payment failed'), findsOneWidget);
    });
  });

  group('paying by online banking', () {
    testWidgets('the banks are the server\'s list; one has to be chosen', (
      tester,
    ) async {
      await openCheckout(tester);

      await choose(tester, 'Online banking');

      expect(
        tester.widget<OptionTile>(
          find.widgetWithText(OptionTile, 'Online banking'),
        ).selected,
        isTrue,
      );
      // The card form has gone.
      expect(field('Card number'), findsNothing);
      await show(tester, find.widgetWithText(ChoicePill, 'Nations Trust Bank'));
      expect(
        tester.widgetList<ChoicePill>(find.byType(ChoicePill)).map(
          (pill) => pill.label,
        ),
        [
          'Bank of Ceylon',
          "People's Bank",
          'Commercial Bank',
          'Sampath Bank',
          'Hatton National Bank',
          'Seylan Bank',
          'NDB Bank',
          'Nations Trust Bank',
        ],
      );

      await tapPay(tester);

      // The heading and, under the banks, the message.
      expect(find.text('Choose your bank'), findsNWidgets(2));
      expect(sent(), isEmpty);

      await tapVisible(tester, find.widgetWithText(ChoicePill, 'Sampath Bank'));
      await tester.pump();

      expect(find.text('Choose your bank'), findsOneWidget);
      expect(
        tester.widget<ChoicePill>(
          find.widgetWithText(ChoicePill, 'Sampath Bank'),
        ).selected,
        isTrue,
      );
    });

    testWidgets('the chosen bank is sent, and the payment is confirmed '
        'with its name', (tester) async {
      // The recorded card payment with what the live test checks for a
      // bank: the method and the bank's name.
      api.reply(
        'POST',
        payPath,
        answer('live_payment_approved', {
          'method': 'ONLINE_BANKING',
          'methodDetail': 'Sampath Bank',
        }),
      );
      await openCheckout(tester);
      await choose(tester, 'Online banking');
      await tapVisible(tester, find.widgetWithText(ChoicePill, 'Sampath Bank'));
      await tester.pump();
      await show(
        tester,
        find.text(
          "In the live service you would sign in on your bank's own page. "
          'This demo approves the payment at once.',
        ),
      );

      final gate = api.hold('POST', payPath);
      await tapPay(tester);

      expect(find.text('Processing payment'), findsOneWidget);
      expect(find.text('LKR 10,560.00 · Sampath Bank'), findsOneWidget);

      gate.complete();
      await finishPayment(tester);

      expect(sent().single.json, {
        'method': 'ONLINE_BANKING',
        'provider': 'Sampath Bank',
        'simulateFailure': false,
      });
      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(find.text('Online banking'), findsOneWidget);
      expect(find.text('Sampath Bank'), findsOneWidget);
    });
  });

  group('paying with a mobile wallet', () {
    testWidgets('a wallet from the server\'s list and the wallet\'s '
        'mobile number are asked for', (tester) async {
      await openCheckout(tester);

      await choose(tester, 'Mobile wallet');

      await show(tester, field('Wallet mobile number'));
      expect(
        tester.widgetList<ChoicePill>(find.byType(ChoicePill)).map(
          (pill) => pill.label,
        ),
        ['eZ Cash', 'mCash', 'FriMi', 'Genie'],
      );
      expect(
        find.text(
          'Demo: the number is checked but not sent, and no message goes '
          'to it.',
        ),
        findsOneWidget,
      );

      await tapPay(tester);

      expect(find.text('Choose your wallet'), findsNWidgets(2));
      expect(find.text("Enter the wallet's mobile number"), findsOneWidget);
      expect(sent(), isEmpty);

      await tapVisible(tester, find.widgetWithText(ChoicePill, 'eZ Cash'));
      await tester.pump();
      await tester.enterText(field('Wallet mobile number'), '12345');
      // The message fades out and the field's hint about the demo comes
      // back in its place.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Each message goes when its field is corrected.
      expect(find.text('Choose your wallet'), findsOneWidget);
      expect(find.text("Enter the wallet's mobile number"), findsNothing);

      await tapPay(tester);

      expect(find.text('Enter a valid mobile number'), findsOneWidget);
      expect(sent(), isEmpty);
    });

    testWidgets('the wallet is sent, its number is not', (tester) async {
      api.reply(
        'POST',
        payPath,
        // The recorded card payment with what the live test checks for
        // a wallet: the method and the wallet's name.
        answer('live_payment_approved', {
          'method': 'MOBILE_WALLET',
          'methodDetail': 'eZ Cash',
        }),
      );
      await openCheckout(tester);
      await choose(tester, 'Mobile wallet');
      await tapVisible(tester, find.widgetWithText(ChoicePill, 'eZ Cash'));
      await tester.pump();
      await tester.enterText(field('Wallet mobile number'), '077 123 4567');

      await tapPay(tester);
      await finishPayment(tester);

      expect(sent().single.json, {
        'method': 'MOBILE_WALLET',
        'provider': 'eZ Cash',
        'simulateFailure': false,
      });
      expect(sent().single.text, isNot(contains('4567')));
      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(find.text('Mobile wallet'), findsOneWidget);
      expect(find.text('eZ Cash'), findsOneWidget);
    });

    testWidgets('a bank chosen before is not taken for a wallet', (
      tester,
    ) async {
      await openCheckout(tester);
      await choose(tester, 'Online banking');
      await tapVisible(tester, find.widgetWithText(ChoicePill, 'Sampath Bank'));
      await tester.pump();

      await choose(tester, 'Mobile wallet');
      await show(tester, field('Wallet mobile number'));

      expect(
        tester.widgetList<ChoicePill>(find.byType(ChoicePill)).where(
          (pill) => pill.selected,
        ),
        isEmpty,
      );
    });
  });

  group('when the server says no', () {
    testWidgets('it refuses the card (400): its words appear under the '
        'card number and the form stays to be corrected', (tester) async {
      refuse('live_error_payment_card_digits');
      await openCheckout(tester);
      await useTestCard(tester, 'Payment approved');

      await tapPay(tester);
      await finishPayment(tester);

      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.byType(PaymentResultScreen), findsNothing);
      expect(find.text('Enter a valid card number'), findsOneWidget);
      // What was typed is still there, and Pay can be pressed again.
      expect(textIn(tester, 'Card number'), '4242 4242 4242 4242');
      expect(payButton(), findsOneWidget);

      api.reply('POST', payPath, answer('live_payment_approved'));
      await tapPay(tester);
      await finishPayment(tester);

      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(sent(), hasLength(2));
    });

    testWidgets('it refuses the bank (400): its words appear under the '
        'banks', (tester) async {
      refuse('live_error_payment_bank_missing');
      await openCheckout(tester);
      await choose(tester, 'Online banking');
      await tapVisible(tester, find.widgetWithText(ChoicePill, 'Sampath Bank'));
      await tester.pump();

      await tapPay(tester);
      await finishPayment(tester);

      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(find.text('Choose your bank from the list.'), findsOneWidget);
    });

    testWidgets('the invoice was paid meanwhile (409): the reason stands '
        'above Pay', (tester) async {
      refuse('live_error_invoice_already_paid');
      await openCheckout(tester);
      await useTestCard(tester, 'Payment approved');

      await tapPay(tester);
      await finishPayment(tester);

      expect(find.byType(CheckoutScreen), findsOneWidget);
      await show(tester, find.text('This invoice has already been paid.'));
      expect(find.text('Something went wrong'), findsOneWidget);
    });

    testWidgets('no connection: the reason, and paying again works', (
      tester,
    ) async {
      api.offline('POST', payPath);
      await openCheckout(tester);
      await useTestCard(tester, 'Payment approved');

      await tapPay(tester);
      await finishPayment(tester);

      await show(tester, find.text('No connection'));
      expect(
        find.text(
          'We could not reach NovaSys. Check your mobile data or Wi-Fi '
          'and try again.',
        ),
        findsOneWidget,
      );
      expect(textIn(tester, 'Card number'), '4242 4242 4242 4242');

      api.reply('POST', payPath, answer('live_payment_approved'));
      await tapPay(tester);
      await finishPayment(tester);

      expect(find.text('Payment confirmed'), findsOneWidget);
    });
  });

  group('on a small phone with large text', () {
    /// Scrolls through the whole form, from its top to its end; a part
    /// that does not fit fails the test.
    Future<void> readForm(WidgetTester tester) async {
      final position = tester.state<ScrollableState>(formList()).position;
      position.jumpTo(0);
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        if (position.pixels >= position.maxScrollExtent) break;
        await tester.drag(formList(), const Offset(0, -220));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(position.pixels, closeTo(position.maxScrollExtent, 1));
    }

    for (final textScale in [1.3, 1.6]) {
      testWidgets('every form fits, also with its messages '
          '(text x$textScale)', (tester) async {
        await openCheckout(
          tester,
          size: smallPhoneScreen,
          textScale: textScale,
        );

        // The amount stands under "Paying to NovaSys" here and does not
        // squeeze it into a narrow column of several lines.
        expect(
          tester.getSize(find.text('Paying to NovaSys')).height,
          tester.getSize(find.text('November 2026')).height,
        );
        expect(
          tester.getTopLeft(find.text('LKR 10,560.00')).dy,
          greaterThan(tester.getBottomLeft(find.text('November 2026')).dy),
        );

        // The card form: empty with every message, then filled in.
        await tapPay(tester);
        await readForm(tester);
        await useTestCard(tester, 'Payment declined');
        await readForm(tester);

        await choose(tester, 'Online banking');
        await tapPay(tester);
        await readForm(tester);

        await choose(tester, 'Mobile wallet');
        await tapPay(tester);
        await readForm(tester);
        expect(sent(), isEmpty);
      });

      testWidgets('"Processing payment" and "Payment failed" fit '
          '(text x$textScale)', (tester) async {
        api.reply('POST', payPath, answer('live_payment_declined'));
        await openCheckout(
          tester,
          size: smallPhoneScreen,
          textScale: textScale,
        );
        await useTestCard(tester, 'Payment declined');
        final gate = api.hold('POST', payPath);

        await tapPay(tester);
        expect(find.text('Processing payment'), findsOneWidget);
        gate.complete();
        await finishPayment(tester);

        expect(find.text('Payment failed'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Try again'), findsOneWidget);
      });
    }
  });
}
