import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  testWidgets('activity card displays received and completed figures', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ActivitySummaryCard(receivedCount: 12, completedCount: 8),
        ),
      ),
    );

    expect(
      find.text('Requests Received vs Responses Completed'),
      findsOneWidget,
    );
    expect(find.text('Received'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('67% of received requests completed'), findsOneWidget);
  });

  testWidgets('operational quality card displays station metrics', (
    tester,
  ) async {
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
  group('RQF-382 AnalyticsService', () {
    late List<http.Request> requests;

    AnalyticsService service(Object responseBody) {
      requests = [];

      final client = SupabaseClient(
        'https://example.test',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode(responseBody),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );

      addTearDown(client.dispose);
      return AnalyticsService(client: client);
    }

    test('loads area performance and parses nullable median', () async {
      final analytics = service([
        {
          'zone': 'Zone A',
          'received': 12,
          'active': 5,
          'resolved': 7,
          'median_ack_minutes': 8.5,
        },
        {
          'zone': 'Zone B',
          'received': 3,
          'active': 1,
          'resolved': 2,
          'median_ack_minutes': null,
        },
      ]);

      final result = await analytics.getMyStationAreaPerformance(
        range: 'this_shift',
      );

      expect(requests, hasLength(1));
      expect(
        requests.single.url.path.split('/').last,
        'get_my_station_area_performance',
      );
      expect(jsonDecode(requests.single.body), {'p_range': 'this_shift'});

      expect(result, hasLength(2));
      expect(result.first.zone, 'Zone A');
      expect(result.first.received, 12);
      expect(result.first.active, 5);
      expect(result.first.resolved, 7);
      expect(result.first.medianAckMinutes, 8.5);
      expect(result.last.zone, 'Zone B');
      expect(result.last.medianAckMinutes, isNull);
    });

    test('loads team performance and parses metrics', () async {
      final analytics = service([
        {
          'team_id': 'team-1',
          'team_name': 'Rescue Alpha',
          'resolved_cases': 9,
          'median_arrival_minutes': 14.25,
          'current_load': 3,
        },
        {
          'team_id': 'team-2',
          'team_name': 'Rescue Bravo',
          'resolved_cases': 0,
          'median_arrival_minutes': null,
          'current_load': 0,
        },
      ]);

      final result = await analytics.getMyStationTeamPerformance();

      expect(requests, hasLength(1));
      expect(
        requests.single.url.path.split('/').last,
        'get_my_station_team_performance',
      );
      expect(jsonDecode(requests.single.body), {'p_range': 'today'});

      expect(result, hasLength(2));
      expect(result.first.teamId, 'team-1');
      expect(result.first.teamName, 'Rescue Alpha');
      expect(result.first.resolvedCases, 9);
      expect(result.first.medianArrivalMinutes, 14.25);
      expect(result.first.currentLoad, 3);
      expect(result.last.medianArrivalMinutes, isNull);
      expect(result.last.currentLoad, 0);
    });

    test('rejects unsupported date ranges without making a request', () async {
      final analytics = service([]);

      await expectLater(
        analytics.getMyStationAreaPerformance(range: 'last_week'),
        throwsArgumentError,
      );

      await expectLater(
        analytics.getMyStationTeamPerformance(range: 'yesterday'),
        throwsArgumentError,
      );

      expect(requests, isEmpty);
    });

    test('rejects an unexpected RPC response shape', () async {
      final analytics = service({'unexpected': true});

      await expectLater(
        analytics.getMyStationAreaPerformance(),
        throwsFormatException,
      );
    });
  });
}
