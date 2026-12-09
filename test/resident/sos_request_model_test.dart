
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/sos_request.dart';void main() {
  final createdAt = DateTime(2026, 12, 7, 10);

  SosRequest buildRequest({
    String? id = 'request-123',
    String status = 'pending',
  }) {
    return SosRequest(
      id: id,
      emergencyType: 'Walking Support',
      description: 'Flood rescue assistance needed',
      location: 'Test location',
      peopleAffected: 3,
      medicalEmergency: false,
      createdAt: createdAt,
      status: status,
    );
  }

  group('SosRequest.isActive', () {
    const activeStatuses = [
      'pending',
      'acknowledged',
      'assigned',
      'on_the_way',
      'on_scene',
      'transporting',
    ];

    for (final status in activeStatuses) {
      test('$status request with an ID is active', () {
        final request = buildRequest(status: status);

        expect(request.isActive, isTrue);
      });
    }

    const completedStatuses = [
      'rescued',
      'closed',
      'cancelled',
    ];

    for (final status in completedStatuses) {
      test('$status request is not active', () {
        final request = buildRequest(status: status);

        expect(request.isActive, isFalse);
      });
    }

    test('request without an ID is not active', () {
      final request = buildRequest(id: null, status: 'pending');

      expect(request.isActive, isFalse);
    });

    test('unknown status is not active', () {
      final request = buildRequest(status: 'unknown');

      expect(request.isActive, isFalse);
    });
  });

  group('SosRequest.statusLabel', () {
    test('closed request has the correct label', () {
      expect(
        buildRequest(status: 'closed').statusLabel,
        'Request closed',
      );
    });

    test('cancelled request has the correct label', () {
      expect(
        buildRequest(status: 'cancelled').statusLabel,
        'Request cancelled',
      );
    });

    test('rescued request has the completed label', () {
      expect(
        buildRequest(status: 'rescued').statusLabel,
        'Rescue completed',
      );
    });
  });
}
