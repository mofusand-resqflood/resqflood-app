
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/active_request_screen.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/tracking_request_cache.dart';
import 'package:resqflood_app/services/tracking_service.dart';

class FakeTrackingCache implements TrackingRequestCacheStore {
  @override
  Future<SosRequest?> read(String userId) async => null;

  @override
  Future<void> write(String userId, SosRequest request) async {}

  @override
  Future<void> clear(String userId) async {}
}

void main() {
  late StreamController<List<Map<String, dynamic>>> requestController;
  late TrackingService trackingService;

  setUp(() {
    requestController = StreamController<List<Map<String, dynamic>>>();

    trackingService = TrackingService.forTesting(
      cache: FakeTrackingCache(),
      requestStreamFactory: (_) => requestController.stream,
      userIdStreamFactory: () => Stream<String?>.value('resident-123'),
      reconnectDelay: const Duration(seconds: 30),
    );
  });

  tearDown(() async {
    await requestController.close();
  });

  Future<void> pumpActiveRequestScreen(
      WidgetTester tester,
      ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ActiveRequestScreen(
          trackingService: trackingService,
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('ActiveRequestScreen empty state', () {
    testWidgets('shows loading indicator before request data arrives', (
        tester,
        ) async {
      await pumpActiveRequestScreen(tester);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('shows empty state when there are no requests', (
        tester,
        ) async {
      await pumpActiveRequestScreen(tester);

      requestController.add([]);

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text('You do not have an active emergency request.'),
        findsOneWidget,
      );

      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    for (final status in ['rescued', 'closed', 'cancelled']) {
      testWidgets(
        'shows empty state for a $status request',
            (tester) async {
          await pumpActiveRequestScreen(tester);

          requestController.add([
            {
              'id': 'request-123',
              'resident_id': 'resident-123',
              'help_type': 'Walking Support',
              'description': 'Test request',
              'location': 'Test location',
              'people_count': 2,
              'medical_emergency': false,
              'status': status,
              'created_at': '2026-12-07T10:00:00.000',
            },
          ]);

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          expect(
            find.text('You do not have an active emergency request.'),
            findsOneWidget,
          );
        },
      );
    }
  });
}
