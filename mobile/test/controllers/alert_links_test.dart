import 'package:flutter_test/flutter_test.dart';
import 'package:novasys_mobile/controllers/alert_links.dart';
import 'package:novasys_mobile/models/app_notification.dart';
import 'package:novasys_mobile/models/enums.dart';

import '../support/fixtures.dart';

/// A notification about record [refType] number [refId].
AppNotification about(
  String? refType, {
  int? refId = 12,
  NotificationType type = NotificationType.system,
}) => AppNotification(id: 1, type: type, refType: refType, refId: refId);

void main() {
  group('a support notification opens its ticket', () {
    for (final role in [UserRole.parent, UserRole.driver]) {
      test('a complaint is C-<id> (${role.wire})', () {
        final target = alertTarget(
          about('COMPLAINT', refId: 12, type: NotificationType.support),
          role,
        );
        expect(target.destination, AlertDestination.ticket);
        expect(target.ticketRef, 'C-12');
      });

      test('a service request is S-<id> (${role.wire})', () {
        final target = alertTarget(
          about('SERVICE_REQUEST', refId: 7, type: NotificationType.support),
          role,
        );
        expect(target.destination, AlertDestination.ticket);
        expect(target.ticketRef, 'S-7');
      });

      test('with no ticket id it opens Help & support (${role.wire})', () {
        final target = alertTarget(
          about('COMPLAINT', refId: null, type: NotificationType.support),
          role,
        );
        expect(target.destination, AlertDestination.help);
        expect(target.ticketRef, isNull);
      });
    }

    test('the confirmation the server sends for a new ticket', () {
      // Captured after the live test opened a "cannot drive" request.
      final sent = [
        for (final json in fixtureList('live_driver_notifications'))
          AppNotification.fromJson((json as Map).cast<String, dynamic>()),
      ];
      final support = sent.where(
        (item) => item.refType == 'SERVICE_REQUEST',
      );
      expect(support, isNotEmpty);
      for (final item in support) {
        final target = alertTarget(item, UserRole.driver);
        expect(target.destination, AlertDestination.ticket);
        expect(target.ticketRef, 'S-${item.refId}');
      }
    });
  });

  group('for a parent', () {
    AlertTarget open(AppNotification item) =>
        alertTarget(item, UserRole.parent);

    test('each kind of record opens its screen', () {
      const expected = {
        'Trip': AlertDestination.parentTrack,
        'Sos': AlertDestination.parentTrack,
        'Invoice': AlertDestination.parentPayments,
        'Payment': AlertDestination.parentPayments,
        'Payout': AlertDestination.parentPayments,
        'Assignment': AlertDestination.parentHome,
        'Absence': AlertDestination.parentAbsences,
      };
      for (final entry in expected.entries) {
        expect(
          open(about(entry.key)).destination,
          entry.value,
          reason: entry.key,
        );
      }
    });

    test('a seat request opens that request', () {
      final target = open(about('TransportRequest', refId: 8));
      expect(target.destination, AlertDestination.parentRequest);
      expect(target.id, 8);
    });

    test('a child opens that child\'s profile', () {
      final target = open(about('Student', refId: 17));
      expect(target.destination, AlertDestination.parentChild);
      expect(target.id, 17);
    });

    test('without an id those two open Home', () {
      for (final refType in ['TransportRequest', 'Student']) {
        expect(
          open(about(refType, refId: null)).destination,
          AlertDestination.parentHome,
          reason: refType,
        );
      }
    });

    test('with no record, the general type decides', () {
      const expected = {
        NotificationType.payment: AlertDestination.parentPayments,
        NotificationType.trip: AlertDestination.parentTrack,
        NotificationType.attendance: AlertDestination.parentTrack,
        NotificationType.emergency: AlertDestination.parentTrack,
        NotificationType.absence: AlertDestination.parentAbsences,
        NotificationType.request: AlertDestination.parentHome,
        NotificationType.support: AlertDestination.help,
        NotificationType.system: AlertDestination.none,
        NotificationType.verification: AlertDestination.none,
      };
      // Every type has an answer.
      expect(expected.keys.toSet(), NotificationType.values.toSet());
      for (final entry in expected.entries) {
        expect(
          open(about(null, refId: null, type: entry.key)).destination,
          entry.value,
          reason: entry.key.wire,
        );
      }
    });

    test('a record type this app does not know falls back to the type', () {
      final target = open(
        about('Promotion', refId: 3, type: NotificationType.payment),
      );
      expect(target.destination, AlertDestination.parentPayments);
    });

    test('a notification with no type at all only gets marked as read', () {
      const item = AppNotification(id: 1);
      expect(open(item).destination, AlertDestination.none);
    });

    test('a driver-only record does not open a driver screen', () {
      for (final refType in ['Driver', 'Rating']) {
        expect(
          open(about(refType)).destination,
          AlertDestination.none,
          reason: refType,
        );
      }
    });
  });

  group('for a driver', () {
    AlertTarget open(AppNotification item) =>
        alertTarget(item, UserRole.driver);

    test('each kind of record opens its screen', () {
      const expected = {
        'Invoice': AlertDestination.driverPayments,
        'Payment': AlertDestination.driverPayments,
        'Payout': AlertDestination.driverPayments,
        'TransportRequest': AlertDestination.driverRequests,
        'Assignment': AlertDestination.driverRequests,
        'Absence': AlertDestination.driverToday,
        'Sos': AlertDestination.driverSos,
        'Rating': AlertDestination.driverRatings,
        'Student': AlertDestination.driverStudents,
      };
      for (final entry in expected.entries) {
        expect(
          open(about(entry.key)).destination,
          entry.value,
          reason: entry.key,
        );
      }
    });

    test('a trip opens that trip', () {
      final target = open(about('Trip', refId: 33));
      expect(target.destination, AlertDestination.driverTrip);
      expect(target.id, 33);
    });

    test('a trip without an id opens Today', () {
      expect(
        open(about('Trip', refId: null)).destination,
        AlertDestination.driverToday,
      );
    });

    test('verification news opens the documents', () {
      final target = open(
        about('Driver', type: NotificationType.verification),
      );
      expect(target.destination, AlertDestination.driverDocuments);
    });

    test('other news about the account opens the Account tab', () {
      final target = open(about('Driver', type: NotificationType.system));
      expect(target.destination, AlertDestination.driverAccount);
    });

    test('with no record, the general type decides', () {
      const expected = {
        NotificationType.trip: AlertDestination.driverToday,
        NotificationType.attendance: AlertDestination.driverToday,
        NotificationType.absence: AlertDestination.driverToday,
        NotificationType.payment: AlertDestination.driverPayments,
        NotificationType.request: AlertDestination.driverRequests,
        NotificationType.support: AlertDestination.help,
        NotificationType.emergency: AlertDestination.driverSos,
        NotificationType.verification: AlertDestination.driverDocuments,
        NotificationType.system: AlertDestination.none,
      };
      expect(expected.keys.toSet(), NotificationType.values.toSet());
      for (final entry in expected.entries) {
        expect(
          open(about(null, refId: null, type: entry.key)).destination,
          entry.value,
          reason: entry.key.wire,
        );
      }
    });

    test('the demo driver\'s "New seat request" opens the Requests tab', () {
      final item = AppNotification.fromJson(
        (fixtureList('driver_notifications').first as Map)
            .cast<String, dynamic>(),
      );
      expect(item.title, 'New seat request');
      expect(open(item).destination, AlertDestination.driverRequests);
    });
  });

  test('with no signed-in role the parent rules apply', () {
    expect(
      alertTarget(about('Trip'), null).destination,
      AlertDestination.parentTrack,
    );
  });
}
