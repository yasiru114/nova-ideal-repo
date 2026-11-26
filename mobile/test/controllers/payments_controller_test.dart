import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/payments_controller.dart';
import 'package:novasys_mobile/core/errors/api_exception.dart';
import 'package:novasys_mobile/models/billing.dart';
import 'package:novasys_mobile/models/enums.dart';
import 'package:novasys_mobile/services/payments_api.dart';

import '../support/fake_api.dart';
import '../support/fixtures.dart';

/// The invoice list after invoice 1 has been paid.
List<dynamic> invoicesWithFirstPaid() {
  final invoices = fixtureList('invoices');
  return [
    {
      ...(invoices.first as Map).cast<String, dynamic>(),
      'status': 'PAID',
      'paidAt': '2026-11-25T03:00:00Z',
    },
    ...invoices.skip(1),
  ];
}

const successfulPayment = {
  'id': 7,
  'invoiceId': 1,
  'invoiceNo': 'INV-202611-00001',
  'billingMonth': '2026-11',
  'amount': 10560.00,
  'method': 'CARD',
  'methodDetail': 'Card ending 4242',
  'status': 'SUCCESS',
  'receiptNo': 'RCP-000007',
  'createdAt': '2026-11-25T03:00:00Z',
};

const failedPayment = {
  'id': 8,
  'invoiceId': 1,
  'invoiceNo': 'INV-202611-00001',
  'billingMonth': '2026-11',
  'amount': 10560.00,
  'method': 'CARD',
  'methodDetail': 'Card ending 0002',
  'status': 'FAILED',
  'failureReason': 'Your bank declined the payment. No money was taken.',
  'createdAt': '2026-11-25T03:00:00Z',
};

/// What the checkout sends for the approved test card.
const byCard = PayInput(method: PaymentMethod.card, cardLast4: '4242');

void main() {
  late FakeApi api;
  late PaymentsController controller;

  setUp(() {
    api = FakeApi()
      ..fixture('GET', '/api/parent/invoices', 'invoices')
      ..fixture('GET', '/api/parent/payments', 'payments');
    controller = PaymentsController(PaymentsApi(api.client));
  });

  group('loading', () {
    test('shows loading, then invoices and payment history', () async {
      final gate = api.hold('GET', '/api/parent/invoices');
      final loading = controller.load();
      expect(controller.loading, isTrue);
      expect(controller.loaded, isFalse);

      gate.complete();
      await loading;
      expect(controller.loading, isFalse);
      expect(controller.loaded, isTrue);
      expect(controller.invoices, hasLength(3));
      expect(controller.payments, hasLength(2));
      expect(controller.successfulPayments, hasLength(2));
    });

    test('the invoice to pay is the unpaid one', () async {
      await controller.load();
      expect(controller.payable.map((i) => i.id), [1]);
      expect(controller.currentInvoice?.invoiceNo, 'INV-202611-00001');
      expect(controller.invoiceById(6)?.status, InvoiceStatus.paid);
      expect(controller.invoiceById(404), isNull);
    });

    test('an overdue invoice comes before the newer one', () async {
      api.fixture('GET', '/api/parent/invoices', 'invoices_overdue');
      await controller.load();
      expect(controller.payable.map((i) => i.id), [9, 2]);
      expect(controller.currentInvoice?.isOverdue, isTrue);
    });

    test('nothing to pay and no history (a new parent)', () async {
      api
        ..reply('GET', '/api/parent/invoices', [])
        ..reply('GET', '/api/parent/payments', []);
      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.error, isNull);
      expect(controller.currentInvoice, isNull);
      expect(controller.payments, isEmpty);
    });

    test('a failure is kept as the error', () async {
      api.fail('GET', '/api/parent/payments', 500, 'Something broke');
      await controller.load();
      expect(controller.loaded, isFalse);
      expect(controller.error?.kind, ApiErrorKind.server);
      expect(controller.error?.message, 'Something broke');
    });

    test('no connection', () async {
      api.offline('GET', '/api/parent/invoices');
      await controller.load();
      expect(controller.error?.kind, ApiErrorKind.noConnection);
    });
  });

  group('paying', () {
    setUp(() => controller.load());

    test('success returns the payment and marks the invoice paid', () async {
      api.reply('POST', '/api/parent/invoices/1/pay', successfulPayment);
      // What the server sends after the payment.
      api
        ..reply('GET', '/api/parent/invoices', invoicesWithFirstPaid())
        ..reply('GET', '/api/parent/payments', [
          successfulPayment,
          ...fixtureList('payments'),
        ]);

      final result = await controller.pay(1, byCard);

      expect(result.ok, isTrue);
      expect(result.value?.succeeded, isTrue);
      expect(result.value?.receiptNo, 'RCP-000007');
      expect(result.value?.methodDetail, 'Card ending 4242');
      expect(api.callsTo('POST', '/api/parent/invoices/1/pay').single.json, {
        'method': 'CARD',
        'cardLast4': '4242',
        'simulateFailure': false,
      });
      // The lists were reloaded, so the screens show the new state.
      expect(controller.currentInvoice, isNull);
      expect(controller.invoiceById(1)?.status, InvoiceStatus.paid);
      expect(controller.payments.first.id, 7);
      expect(controller.busy, isFalse);
    });

    test('a declined payment is a result, not an error', () async {
      api.reply('POST', '/api/parent/invoices/1/pay', failedPayment);
      api.reply('GET', '/api/parent/payments', [
        failedPayment,
        ...fixtureList('payments'),
      ]);

      final result = await controller.pay(
        1,
        const PayInput(
          method: PaymentMethod.card,
          cardLast4: '4242',
          simulateFailure: true,
        ),
      );

      expect(result.ok, isTrue, reason: 'the request itself worked');
      expect(result.value?.succeeded, isFalse);
      expect(result.value?.status, PaymentStatus.failed);
      expect(
        result.value?.failureReason,
        'Your bank declined the payment. No money was taken.',
      );
      expect(
        api.callsTo('POST', '/api/parent/invoices/1/pay').single.json,
        containsPair('simulateFailure', true),
      );
      // The invoice is still to be paid.
      expect(controller.currentInvoice?.id, 1);
      // Only successful payments have receipts.
      expect(controller.payments, hasLength(3));
      expect(controller.successfulPayments, hasLength(2));
    });

    test('the chosen method and its bank or wallet are sent', () async {
      api.reply('POST', '/api/parent/invoices/1/pay', successfulPayment);
      await controller.pay(
        1,
        const PayInput(method: PaymentMethod.mobileWallet, provider: 'eZ Cash'),
      );
      expect(api.callsTo('POST', '/api/parent/invoices/1/pay').single.json, {
        'method': 'MOBILE_WALLET',
        'provider': 'eZ Cash',
        'simulateFailure': false,
      });
    });

    test(
      'an already paid invoice is refused with the server message',
      () async {
        api.fail(
          'POST',
          '/api/parent/invoices/6/pay',
          409,
          'This invoice has already been paid.',
        );
        final result = await controller.pay(6, byCard);
        expect(result.ok, isFalse);
        expect(result.error?.kind, ApiErrorKind.conflict);
        expect(result.error?.message, 'This invoice has already been paid.');
        expect(controller.busy, isFalse);
      },
    );

    test('no connection while paying', () async {
      api.offline('POST', '/api/parent/invoices/1/pay');
      final result = await controller.pay(1, byCard);
      expect(result.error?.kind, ApiErrorKind.noConnection);
      // The invoice list is untouched and can still be paid.
      expect(controller.currentInvoice?.id, 1);
    });

    test('a double tap cannot pay twice', () async {
      api.reply('POST', '/api/parent/invoices/1/pay', successfulPayment);
      final gate = api.hold('POST', '/api/parent/invoices/1/pay');

      final first = controller.pay(1, byCard);
      expect(controller.busy, isTrue);
      final second = await controller.pay(1, byCard);
      expect(second.ignored, isTrue);

      gate.complete();
      expect((await first).ok, isTrue);
      expect(api.callsTo('POST', '/api/parent/invoices/1/pay'), hasLength(1));
    });

    test('a failed reload after paying keeps the result', () async {
      api.reply('POST', '/api/parent/invoices/1/pay', successfulPayment);
      api.offline('GET', '/api/parent/invoices');
      final result = await controller.pay(1, byCard);
      expect(result.value?.succeeded, isTrue);
      // The old list stays; it refreshes the next time the tab is opened.
      expect(controller.invoices, hasLength(3));
      expect(controller.error, isNull);
    });
  });

  group('receipt', () {
    test('loads the receipt of a payment', () async {
      api.fixture('GET', '/api/parent/payments/2/receipt', 'receipt');
      final gate = api.hold('GET', '/api/parent/payments/2/receipt');
      final loading = controller.loadReceipt(2);
      expect(controller.receiptLoading, isTrue);
      expect(controller.receipt, isNull);

      gate.complete();
      await loading;
      expect(controller.receiptLoading, isFalse);
      expect(controller.receipt?.receiptNo, 'RCP-000002');
      expect(controller.receiptError, isNull);
    });

    test('a failed payment has no receipt', () async {
      api.fail(
        'GET',
        '/api/parent/payments/8/receipt',
        404,
        'No receipt for this payment.',
      );
      await controller.loadReceipt(8);
      expect(controller.receipt, isNull);
      expect(controller.receiptError?.kind, ApiErrorKind.notFound);
      expect(controller.receiptLoading, isFalse);
    });
  });
}
