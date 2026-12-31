import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:resqflood_app/features/responder/reports/reports_screen.dart';
import 'package:resqflood_app/services/analytics_service.dart';

class FakeAnalyticsService implements AnalyticsService {
  FakeAnalyticsService({this.failuresRemaining = 0});

  int failuresRemaining;
  final List<String> areaRanges = [];
  final List<String> teamRanges = [];

  void _maybeFail() {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw Exception('Simulated analytics failure');
    }
  }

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

  // RQF-341
  @override
  Future<FloodedRoadStats?> getFloodedRoadStats() async =>
      const FloodedRoadStats();

  @override
  Future<List<AreaPerformance>> getMyStationAreaPerformance({
    String range = 'today',
  }) async {
    areaRanges.add(range);
    _maybeFail();

    return const [
      AreaPerformance(
        zone: 'Zone A',
        received: 12,
        active: 5,
        resolved: 7,
        medianAckMinutes: 8.5,
      ),
    ];
  }

  @override
  Future<List<TeamPerformance>> getMyStationTeamPerformance({
    String range = 'today',
  }) async {
    teamRanges.add(range);
    _maybeFail();

    return const [
      TeamPerformance(
        teamId: 'team-1',
        teamName: 'Rescue Alpha',
        resolvedCases: 9,
        medianArrivalMinutes: 14.25,
        currentLoad: 3,
      ),
    ];
  }
}

void main() {
  group('ReportsScreen', () {
    late FakeAnalyticsService analytics;

    setUp(() {
      analytics = FakeAnalyticsService();
    });

    Widget buildApp() {
      return MaterialApp(
        home: Scaffold(body: ReportsScreen(analyticsService: analytics)),
      );
    }

    Future<void> pumpUntilReportsLoaded(WidgetTester tester) async {
      await tester.pump();
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows station figures and shift briefing', (tester) async {
      await tester.pumpWidget(buildApp());
      await pumpUntilReportsLoaded(tester);

      expect(find.text('Station Activity'), findsOneWidget);
      expect(find.text('33% of received requests completed'), findsOneWidget);
      expect(find.text('2 SMS \u00B7 0 sync'), findsOneWidget);
      expect(
        find.textContaining('7 request(s) have no station'),
        findsOneWidget,
      );

      await tester.tap(find.text('Shift briefing'));
      await tester.pumpAndSettle();

      expect(find.text('Generate Shift Briefing'), findsOneWidget);
    });

    testWidgets('loads and displays area and team performance', (tester) async {
      await tester.pumpWidget(buildApp());
      await pumpUntilReportsLoaded(tester);

      await scrollTo(tester, find.text('Performance Reports'));

      expect(find.text('Performance Reports'), findsOneWidget);
      expect(find.text('Reporting Period'), findsOneWidget);

      await scrollTo(tester, find.text('Zone A'));

      expect(find.text('Area Performance by Zone'), findsOneWidget);
      expect(find.text('Zone A'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('8.5 min'), findsOneWidget);
      expect(analytics.areaRanges, ['today']);
      expect(analytics.teamRanges, ['today']);

      await scrollTo(tester, find.text('Rescue Alpha'));

      expect(find.text('Team Performance'), findsOneWidget);
      expect(find.text('Rescue Alpha'), findsOneWidget);
      expect(find.text('14.3 min'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('changes reporting period to This Shift', (tester) async {
      await tester.pumpWidget(buildApp());
      await pumpUntilReportsLoaded(tester);

      await scrollTo(tester, find.text('This Shift'));
      await tester.tap(find.text('This Shift'));
      await pumpUntilReportsLoaded(tester);

      expect(analytics.areaRanges, ['today', 'this_shift']);
      expect(analytics.teamRanges, ['today', 'this_shift']);
      expect(find.textContaining('Current 8-hour shift'), findsOneWidget);
    });

    testWidgets('shows error and retries successfully', (tester) async {
      analytics.failuresRemaining = 1;

      await tester.pumpWidget(buildApp());
      await pumpUntilReportsLoaded(tester);

      const errorMessage =
          'Unable to load performance reports. Please try again.';

      await scrollTo(tester, find.text(errorMessage));

      expect(find.text(errorMessage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reports_retry_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('reports_retry_button')));
      await pumpUntilReportsLoaded(tester);

      await scrollTo(tester, find.text('Area Performance by Zone'));

      expect(find.text('Area Performance by Zone'), findsOneWidget);
      expect(analytics.areaRanges, ['today', 'today']);
      expect(analytics.teamRanges, ['today', 'today']);
    });
  });
}
