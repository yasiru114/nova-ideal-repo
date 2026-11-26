import '../core/formatters/colombo_time.dart';
import '../models/attendance.dart';
import '../models/json.dart';
import '../models/tracking.dart';
import 'api_client.dart';

/// Live tracking and attendance history for one child.
class TrackingApi {
  TrackingApi(this._client);

  final ApiClient _client;

  /// `GET /api/parent/students/{id}/tracking`
  Future<Tracking> tracking(int studentId) async => Tracking.fromJson(
    asMap(await _client.get('/api/parent/students/$studentId/tracking')),
  );

  /// `GET /api/parent/students/{id}/attendance?month=YYYY-MM`
  Future<AttendanceMonth> attendance(int studentId, Month month) async =>
      AttendanceMonth.fromJson(
        asMap(
          await _client.get(
            '/api/parent/students/$studentId/attendance',
            query: {'month': month.toIso()},
          ),
        ),
      );
}
