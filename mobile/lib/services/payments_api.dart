import '../models/billing.dart';
import '../models/json.dart';
import '../models/payment_options.dart';
import 'api_client.dart';

/// Invoices, simulated payments and receipts.
class PaymentsApi {
  PaymentsApi(this._client);

  final ApiClient _client;

  /// `GET /api/parent/invoices`
  Future<List<Invoice>> invoices() async =>
      asList(await _client.get('/api/parent/invoices'), Invoice.fromJson);

  /// `GET /api/parent/payment-options`: the ways of paying, their banks
  /// and wallets, and the demo test cards.
  Future<PaymentOptions> paymentOptions() async => PaymentOptions.fromJson(
    asMap(await _client.get('/api/parent/payment-options')),
  );

  /// `POST /api/parent/invoices/{id}/pay`. A declined payment still
  /// answers 200, with `status: FAILED`; check [Payment.succeeded].
  Future<Payment> pay(int invoiceId, PayInput input) async => Payment.fromJson(
    asMap(
      await _client.post(
        '/api/parent/invoices/$invoiceId/pay',
        body: input.toJson(),
      ),
    ),
  );

  /// `GET /api/parent/payments`
  Future<List<Payment>> payments() async =>
      asList(await _client.get('/api/parent/payments'), Payment.fromJson);

  /// `GET /api/parent/payments/{id}/receipt`
  Future<Receipt> receipt(int paymentId) async => Receipt.fromJson(
    asMap(await _client.get('/api/parent/payments/$paymentId/receipt')),
  );
}
