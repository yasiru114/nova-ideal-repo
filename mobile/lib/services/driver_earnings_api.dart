import '../core/formatters/colombo_time.dart';
import '../models/earnings.dart';
import '../models/json.dart';
import 'api_client.dart';

/// What the driver's students owe and what NovaSys pays out.
class DriverEarningsApi {
  DriverEarningsApi(this._client);

  final ApiClient _client;

  /// The fees of [month] and every payout so far.
  Future<Earnings> earnings(Month month) async => Earnings.fromJson(
    asMap(
      await _client.get(
        '/api/driver/earnings',
        query: {'month': month.toIso()},
      ),
    ),
  );
}
