import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/reports/widgets/activity_summary_card.dart';
import 'package:resqflood_app/features/responder/reports/widgets/operational_quality_card.dart';
import 'package:resqflood_app/services/analytics_service.dart';

void main() {
  group('StationActivitySummary', () {
    test('parses station activity counts from an RPC response', () {
      final summary = StationActivitySummary.fromJson({
        'station_id': 'station-123',
        'received_count': 12,
        'completed_count': 8,
        'unassigned_count': 2,
        'pending_count': 3,
        'offline_origin_count': 4,
        'sms_count': 1,
        'offline_sync_count': 3,
      });

      expect(summary.stationId, 'station-123');
      expect(summary.receivedCount, 12);
      expect(summary.completedCount, 8);
      expect(summary.unassignedCount, 2);
      expect(summary.pendingCount, 3);
      expect(summary.offlineOriginCount, 4);
      expect(summary.smsCount, 1);
      expect(summary.offlineSyncCount, 3);
    });

    test('uses zero for missing or invalid count values', () {
      final summary = StationActivitySummary.fromJson({
        'station_id': 'station-123',
        'received_count': null,
        'completed_count': 'not-a-number',
      });

      expect(summary.receivedCount, 0);
      expect(summary.completedCount, 0);
      expect(summary.unassignedCount, 0);
      expect(summary.pendingCount, 0);
      expect(summary.offlineOriginCount, 0);
    });
  });

  testWidgets('activity card displays received and completed figures',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ActivitySummaryCard(
            receivedCount: 12,
            completedCount: 8,
          ),
        ),
      ),
    );

    expect(find.text('Requests Received vs Responses Completed'),
        findsOneWidget);
    expect(find.text('Received'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('67% of received requests completed'), findsOneWidget);
  });

  testWidgets('operational quality card displays station metrics',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OperationalQualityCard(
            unassignedCount: 2,
            pendingCount: 3,
            offlineOriginCount: 3,
            smsCount: 1,
            offlineSyncCount: 2,
          ),
        ),
      ),
    );

    expect(find.text('Unassigned'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Offline-Origin'), findsOneWidget);
    expect(find.text('1 SMS · 2 sync'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsNWidgets(2));
  });
}
