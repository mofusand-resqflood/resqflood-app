// RQF-381: Reports screen with the STN-ALPHA sample figures. No Supabase.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/reports/reports_screen.dart';
import 'package:resqflood_app/services/analytics_service.dart';

class FakeAnalytics implements AnalyticsService {
  // RQF-341
  @override
  Future<FloodedRoadStats?> getFloodedRoadStats() async =>
      const FloodedRoadStats();

  @override
  Future<StationActivitySummary?> getMyStationActivitySummary() async {
    return const StationActivitySummary(
      stationId: 'alpha',
      receivedCount: 9,
      completedCount: 3,
      unassignedCount: 6,
      pendingCount: 6,
      offlineOriginCount: 2,
      smsCount: 2,
      offlineSyncCount: 0,
      unlinkedCount: 7,
    );
  }
}

void main() {
  testWidgets('shows station figures and the shift briefing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReportsScreen(analyticsService: FakeAnalytics())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Station Activity'), findsOneWidget);
    expect(find.text('33% of received requests completed'), findsOneWidget);
    expect(find.text('2 SMS · 0 sync'), findsOneWidget);
    expect(find.textContaining('7 request(s) have no station'), findsOneWidget);

    await tester.tap(find.text('Shift briefing'));
    await tester.pumpAndSettle();
    expect(find.text('Generate Shift Briefing'), findsOneWidget);
  });
}
