import 'package:novasys_mobile/models/tracking.dart';

import 'fake_api.dart';
import 'fake_trips.dart';
import 'fixtures.dart';

/// The captured "trip not started" answer (Sanuli's morning trip, trip 1)
/// turned into a running trip, as it looks at 06:40 in Colombo.
///
/// HAND-WRITTEN SAMPLE: the demo data had no trip in progress when the
/// fixtures were captured, so the changed fields below follow docs/API.md
/// rather than a recorded answer. Everything else is the real capture.
Map<String, dynamic> runningTrip({
  int? secondsSinceUpdate = 8,
  bool withPosition = true,
  int? etaMinutes = 12,
  String attendance = 'EXPECTED',
}) {
  final onBoard = attendance == 'BOARDED';
  return fixtureWith('tracking_scheduled', {
    'trip': {'status': 'IN_PROGRESS', 'startedAt': '2026-11-25T00:46:00Z'},
    'attendanceStatus': attendance,
    // The stop the child is heading for: the van comes to her home, and
    // once she is on board the school is next.
    if (onBoard)
      'childStop': (fixtureMap('tracking_scheduled')['stops'] as List).last,
    if (withPosition)
      'lastLocation': {
        'latitude': 6.9001,
        'longitude': 79.8702,
        'recordedAt': '2026-11-25T01:09:52Z',
      },
    'live': withPosition,
    'stale': !withPosition,
    'secondsSinceUpdate': withPosition ? secondsSinceUpdate : null,
    'etaMinutes': etaMinutes,
    'statusText': onBoard
        ? 'Sanuli is on the way to school.'
        : 'The bus is on the way to pick up Sanuli.',
  });
}

/// A `LOCATION` event as the socket delivers it (hand-written, see above).
TripEvent locationEvent({int tripId = 1, double latitude = 6.9050}) =>
    TripEvent.fromJson({
      'type': 'LOCATION',
      'tripId': tripId,
      'payload': {
        'latitude': latitude,
        'longitude': 79.8650,
        'recordedAt': '2026-11-25T01:11:00Z',
      },
    });

/// A reported absence.
///
/// HAND-WRITTEN SAMPLE from docs/API.md: reporting an absence needs a
/// child with a driver, which only the shared demo accounts have, and
/// those must not be written to.
Map<String, dynamic> absenceSample({
  int id = 7,
  String date = '2026-11-26',
  String status = 'ACTIVE',
  bool canCancel = true,
}) => {
  'id': id,
  'studentId': 1,
  'studentName': 'Sanuli Perera',
  'date': date,
  'scope': 'MORNING',
  'reason': 'Sick',
  'status': status,
  'canCancel': canCancel,
  'createdAt': '2026-11-25T02:00:00Z',
};

/// A fake server that answers every read request of the parent side the
/// way the demo parent account does. Each answer is a real capture.
FakeApi demoParentServer() => FakeApi()
  ..fixture('POST', '/api/auth/login', 'login')
  ..fixture('GET', '/api/auth/me', 'me')
  ..handle('PUT', '/api/auth/me', (call) {
    // Like the server: the saved profile is sent back.
    return FakeReply.ok({...fixtureMap('me'), ...call.json});
  })
  ..fixture('GET', '/api/settings', 'settings')
  ..fixture('GET', '/api/schools', 'schools')
  ..fixture('GET', '/api/parent/students', 'students')
  ..fixture('GET', '/api/parent/students/*', 'student_detail')
  ..handle('GET', '/api/parent/students/*/tracking', (call) {
    // The capture is Sanuli's (child 1); Kavin (child 2) rides the same van.
    final studentId = int.parse(call.path.split('/')[4]);
    return FakeReply.ok(
      fixtureWith('tracking_scheduled', {
        'studentId': studentId,
        'studentName': studentId == 2 ? 'Kavin Perera' : 'Sanuli Perera',
      }),
    );
  })
  ..fixture('GET', '/api/parent/students/*/attendance', 'attendance_month')
  ..reply('GET', '/api/parent/requests', const <Object>[])
  ..reply('GET', '/api/parent/absences', const <Object>[])
  ..fixture('GET', '/api/parent/invoices', 'invoices')
  ..fixture('GET', '/api/parent/payment-options', 'payment_options')
  ..fixture('GET', '/api/parent/payments', 'payments')
  ..fixture('GET', '/api/parent/payments/*/receipt', 'receipt')
  ..fixture('GET', '/api/parent/drivers', 'drivers_nearest')
  ..fixture('GET', '/api/parent/drivers/*', 'driver_public')
  ..fixture('GET', '/api/notifications', 'notifications')
  ..fixture('GET', '/api/notifications/unread-count', 'unread_count')
  ..fixture('GET', '/api/support/tickets', 'tickets');

/// A fake server that answers the driver side the way the demo driver
/// account (Ruwan Jayasinghe, verified, four students) does. Each answer
/// is a real capture; the trips are kept by [trips] so that a test can
/// run one from Start to End.
///
/// [profile] and [documents] name other captured accounts, for the
/// states before the tabs:
///
/// | State | profile | documents |
/// |---|---|---|
/// | documents missing | `driver_profile_no_documents` | `driver_documents_incomplete` |
/// | under review | `driver_profile_under_review` | `driver_documents_under_review` |
/// | approved, not set up | `live_driver_profile_approved` | `live_documents_uploaded` |
/// | suspended | `driver_profile_suspended` | `driver_documents` |
FakeApi demoDriverServer({
  String profile = 'driver_profile',
  String documents = 'driver_documents',
  FakeTrips? trips,
}) {
  final account = fixtureMap(profile);
  // The signed-in user of the same account as the profile.
  final user = {
    ...(fixtureMap('driver_login')['user'] as Map).cast<String, dynamic>(),
    'id': account['userId'],
    'fullName': account['fullName'],
    'phone': account['phone'],
    'driverId': account['id'],
    'verificationStatus': account['verificationStatus'],
    'suspended': account['suspended'],
  };
  final api = FakeApi()
    ..reply('POST', '/api/auth/login', {
      ...fixtureMap('driver_login'),
      'user': user,
    })
    ..reply('GET', '/api/auth/me', user)
    ..handle('PUT', '/api/auth/me', (call) {
      return FakeReply.ok({...user, ...call.json});
    })
    ..fixture('GET', '/api/settings', 'settings')
    ..fixture('GET', '/api/schools', 'schools')
    ..reply('GET', '/api/driver/profile', account)
    ..handle('PUT', '/api/driver/profile', (call) {
      // Like the server: the saved fields come back in the profile.
      return FakeReply.ok({...account, ...call.json}..remove('schoolIds'));
    })
    ..handle('PUT', '/api/driver/vehicle', (call) {
      return FakeReply.ok({...fixtureMap('live_vehicle_saved'), ...call.json});
    })
    ..fixture('GET', '/api/driver/documents', documents)
    ..fixture('POST', '/api/driver/documents', 'live_documents_uploaded')
    ..fixture(
      'POST',
      '/api/driver/documents/submit',
      'live_driver_profile_submitted',
    )
    ..fixture('GET', '/api/driver/requests', 'driver_requests')
    ..fixture('POST', '/api/driver/requests/*/approve', 'live_request_approved')
    ..fixture('POST', '/api/driver/requests/*/reject', 'live_request_rejected')
    ..fixture('GET', '/api/driver/students', 'driver_students')
    ..fixture('GET', '/api/driver/routes', 'driver_routes')
    ..fixture('GET', '/api/driver/earnings', 'driver_earnings')
    ..fixture('GET', '/api/driver/ratings', 'driver_ratings')
    ..fixture('GET', '/api/notifications', 'driver_notifications')
    ..fixture('GET', '/api/notifications/unread-count', 'unread_count')
    ..reply('PUT', '/api/notifications/*/read', const <String, Object>{})
    ..reply('PUT', '/api/notifications/read-all', {'count': 1})
    // The demo driver has no tickets; this one is the "I can't drive"
    // request the live test sent.
    ..reply('GET', '/api/support/tickets', [fixtureMap('live_leave_ticket')])
    ..fixture('POST', '/api/support/tickets', 'live_leave_ticket')
    ..fixture('POST', '/api/support/chat', 'chat_reply');
  (trips ?? FakeTrips()).install(api);
  return api;
}

/// An `ARRIVAL_PROMPT`, `ROSTER_CHANGED`, `SOS_UPDATED` ... event as the
/// socket delivers it on a trip's driver topic.
TripEvent tripEvent(String type, {required int tripId, Object? payload}) =>
    TripEvent.fromJson({'type': type, 'tripId': tripId, 'payload': payload});
