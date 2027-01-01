import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/widgets/dispatch_command_card.dart';
import 'package:resqflood_app/services/dispatch_service.dart';

void main() {
  final baseTime = DateTime.utc(2026, 12, 14, 8, 0);

  final sampleTeams = [
    const DispatchCandidateTeam(
      id: 'team-alpha',
      name: 'Alpha Swift Boat',
      stationId: 'STN-JB1',
      zone: 'Zone A',
      latitude: 1.4930,
      longitude: 103.7415,
      activeCases: 0,
    ),
    const DispatchCandidateTeam(
      id: 'team-bravo',
      name: 'Bravo 4x4 Unit',
      stationId: 'STN-JB1',
      zone: 'Zone B',
      latitude: 1.5200,
      longitude: 103.7600,
      activeCases: 1,
    ),
    const DispatchCandidateTeam(
      id: 'team-charlie',
      name: 'Charlie Medical Squad',
      stationId: 'STN-JB2',
      zone: 'Zone C',
      latitude: 1.5800,
      longitude: 103.8200,
      activeCases: 2,
    ),
  ];

  // 10 sample cases covering criticality, water depth, distance, and 75m/3h duplicate clustering
  final tenSampleCases = [
    // 1. Critical + deep water + nearby + duplicate cluster
    DispatchCandidateCase(
      id: 'case-01',
      caseRef: 'SOS-001',
      title: 'Elderly trapped on roof, chest-deep water',
      priority: 'critical',
      waterDepthMeters: 1.6,
      latitude: 1.4927,
      longitude: 103.7414,
      peopleCount: 4,
      createdAt: baseTime,
      stationId: 'STN-JB1',
    ),
    // 2. Duplicate of case-01 (~38m away, 45 mins later -> within 75m & 3h)
    DispatchCandidateCase(
      id: 'case-02',
      caseRef: 'SOS-002',
      title: 'Neighbor SOS from same flooded row',
      priority: 'critical',
      waterDepthMeters: 1.5,
      latitude: 1.49304,
      longitude: 103.7414,
      peopleCount: 3,
      createdAt: baseTime.add(const Duration(minutes: 45)),
      stationId: 'STN-JB1',
    ),
    // 3. Same coords as case-01, but 4 hours later -> OUTSIDE 3h duplicate window
    DispatchCandidateCase(
      id: 'case-03',
      caseRef: 'SOS-003',
      title: 'Late afternoon water rise at same street',
      priority: 'high',
      waterDepthMeters: 0.9,
      latitude: 1.4927,
      longitude: 103.7414,
      createdAt: baseTime.add(const Duration(hours: 4)),
      stationId: 'STN-JB1',
    ),
    // 4. ~120m away from case-01 -> OUTSIDE 75m duplicate radius
    DispatchCandidateCase(
      id: 'case-04',
      caseRef: 'SOS-004',
      title: 'Blocked lane two blocks north',
      priority: 'high',
      waterDepthMeters: 0.8,
      latitude: 1.4938,
      longitude: 103.7414,
      createdAt: baseTime.add(const Duration(minutes: 20)),
      stationId: 'STN-JB1',
    ),
    // 5. High priority near Bravo 4x4 Unit
    DispatchCandidateCase(
      id: 'case-05',
      caseRef: 'SOS-005',
      title: 'Pregnant resident needs evacuation transport',
      priority: 'high',
      waterDepthMeters: 1.0,
      latitude: 1.5205,
      longitude: 103.7602,
      createdAt: baseTime.add(const Duration(minutes: 15)),
      stationId: 'STN-JB1',
    ),
    // 6. Normal priority shallow water
    DispatchCandidateCase(
      id: 'case-06',
      caseRef: 'SOS-006',
      title: 'Ankle-deep water inside ground floor',
      priority: 'normal',
      waterDepthMeters: 0.25,
      latitude: 1.5000,
      longitude: 103.7450,
      createdAt: baseTime.add(const Duration(minutes: 30)),
      stationId: 'STN-JB1',
    ),
    // 7. Missing GPS coordinates -> station fallback matching
    DispatchCandidateCase(
      id: 'case-07',
      caseRef: 'SOS-007',
      title: 'SMS distress without GPS fix',
      priority: 'high',
      waterDepthMeters: 1.1,
      latitude: null,
      longitude: null,
      createdAt: baseTime.add(const Duration(minutes: 35)),
      stationId: 'STN-JB2',
    ),
    // 8. P1 legacy priority format
    DispatchCandidateCase(
      id: 'case-08',
      caseRef: 'SOS-008',
      title: 'Disabled resident stranded in Taman Pelangi',
      priority: 'P1',
      waterDepthMeters: 1.4,
      latitude: 1.4935,
      longitude: 103.7420,
      createdAt: baseTime.add(const Duration(minutes: 40)),
      stationId: 'STN-JB1',
    ),
    // 9. P3 medium-low priority near Charlie
    DispatchCandidateCase(
      id: 'case-09',
      caseRef: 'SOS-009',
      title: 'Family requesting walking support to PPS',
      priority: 'P3',
      waterDepthMeters: 0.5,
      latitude: 1.5795,
      longitude: 103.8195,
      createdAt: baseTime.add(const Duration(minutes: 50)),
      stationId: 'STN-JB2',
    ),
    // 10. Normal priority with unknown water depth
    DispatchCandidateCase(
      id: 'case-10',
      caseRef: 'SOS-010',
      title: 'Minor road inundation welfare check',
      priority: 'normal',
      waterDepthMeters: null,
      latitude: 1.5100,
      longitude: 103.7500,
      createdAt: baseTime.add(const Duration(hours: 1)),
      stationId: 'STN-JB1',
    ),
  ];

  test('Duplicate clustering groups cases within 75m and 3 hours only', () {
    final cluster = DispatchService.findDuplicateCluster(
      tenSampleCases[0],
      tenSampleCases,
    );
    expect(cluster, equals(['case-02']));
  });

  test(
    'Evaluates all 10 sample cases with rule-based fallback when AI fails',
    () async {
      final service = DispatchService(
        remoteRecommender: (_, __, ___) async {
          throw Exception('Edge Function timeout');
        },
      );

      for (final sample in tenSampleCases) {
        final rec = await service.getNextRecommendation(
          overrideCases: [sample],
          overrideTeams: sampleTeams,
        );
        expect(rec, isNotNull, reason: 'Failed on ${sample.caseRef}');
        expect(rec!.isRuleFallback, isTrue);
        expect(rec.recommendedTeamId, isNotEmpty);
        expect(rec.reason, contains(rec.recommendedTeamName));
        expect(rec.score, inInclusiveRange(0, 100));
      }

      // Verify top overall recommendation across the full 10-case batch
      final batchTop = await service.getNextRecommendation(
        overrideCases: tenSampleCases,
        overrideTeams: sampleTeams,
      );
      expect(batchTop!.targetCase.id, equals('case-01'));
      expect(batchTop.recommendedTeamId, equals('team-alpha'));
      expect(batchTop.hasDuplicates, isTrue);
      expect(batchTop.duplicateCount, equals(1));
    },
  );

  testWidgets(
    'DispatchCommandCard displays recommendation and handles Accept & Override',
    (tester) async {
      final assignments = <({String caseId, String teamId, bool isOverride})>[];

      final service = DispatchService(
        remoteRecommender: (targetCase, teams, allCases) async => {
          'case_id': targetCase.id,
          'recommended_team_id': 'team-alpha',
          'recommended_team_name': 'Alpha Swift Boat',
          'score': 98,
          'reason': 'Critical priority with 1.6m depth; Alpha Swift Boat is 0.1 km away.',
          'source': 'ai',
          'duplicate_cluster_ids': ['case-02'],
        },
        assignmentWriter:
            ({
              required String caseId,
              required String teamId,
              required bool isOverride,
            }) async {
              assignments.add((
                caseId: caseId,
                teamId: teamId,
                isOverride: isOverride,
              ));
            },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DispatchCommandCard(
                dispatchService: service,
                initialCases: [
                  tenSampleCases[0],
                  tenSampleCases[1],
                  tenSampleCases[4],
                ],
                initialTeams: sampleTeams,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Dispatch Command'), findsOneWidget);
      expect(find.text('AI Recommended'), findsOneWidget);
      expect(find.text('SOS-001'), findsOneWidget);
      expect(find.text('Alpha Swift Boat'), findsOneWidget);
      expect(find.text('Cluster: +1 within 75m/3h'), findsOneWidget);

      // 1. Tap Accept on SOS-001 -> assigns team-alpha
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();

      expect(assignments.length, equals(1));
      expect(assignments.first.caseId, equals('case-01'));
      expect(assignments.first.teamId, equals('team-alpha'));
      expect(assignments.first.isOverride, isFalse);

      // Next highest priority case (SOS-002) is now shown; tap Override -> pick Bravo 4x4 Unit
      expect(find.text('SOS-002'), findsOneWidget);
      await tester.tap(find.text('Override'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bravo 4x4 Unit').last);
      await tester.pumpAndSettle();

      expect(assignments.length, equals(2));
      expect(assignments.last.caseId, equals('case-02'));
      expect(assignments.last.teamId, equals('team-bravo'));
      expect(assignments.last.isOverride, isTrue);
    },
  );
}
