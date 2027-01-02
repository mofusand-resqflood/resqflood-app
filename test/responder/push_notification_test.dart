// RQF-387: where a tapped notification goes.
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_routes.dart';
import 'package:resqflood_app/services/push_notification_service.dart';

void main() {
  test('an assignment or critical case opens that case', () {
    for (final type in ['assignment', 'critical_case']) {
      final target = PushNotificationService.destinationFor({
        'type': type,
        'request_id': 'case-1',
      });
      expect(target.route, AppRoutes.responderCaseDetails);
      expect(target.caseId, 'case-1');
    }
  });

  test('a panic alert opens the responder home', () {
    final target = PushNotificationService.destinationFor({
      'type': 'panic_alert',
      'panic_alert_id': 'p1',
    });
    expect(target.route, AppRoutes.responder);
  });

  test('a notification without a case opens the requests', () {
    final target = PushNotificationService.destinationFor(const {});
    expect(target.route, AppRoutes.responderRequests);
  });
}
