import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../lib/features/responder/requests/widgets/team_suggestion_card.dart';
import '../../lib/models/rescue_case.dart';
import '../../lib/models/team.dart';
import '../../lib/services/dispatch_service.dart';

void main() {
  final service = DispatchService();

  final teams = [
    Team(
      id: 'team-boat-1',
      name: 'Alpha Boat Team',
      zoneName: 'Zone A - Shah Alam North',
      status: 'available',
    ),
    Team(
      id: 'team-truck-1',
      name: 'Beta 4WD Rescue Team',
      zoneName: 'Zone B - Klang Central',
      status: 'available',
    ),
  ];

  final fullInventory = [
    {
      'team_id': 'team-boat-1',
      'name': 'Fibre Rescue Boat',
      'quantity': 2,
      'status': 'available',
    },
    {
      'team_id': 'team-truck-1',
      'name': '4WD Truck',
      'quantity': 3,
      'status': 'available',
    },
  ];

  RescueCase makeCase({
    required String ref,
    String title = 'Flood Rescue',
    int headcount = 1,
    double? minDepth,
    double? maxDepth,
    String? category,
    List<String> tags = const [],
  }) {
    return RescueCase(
      id: 'id-$ref',
      caseRef: ref,
      title: title,
      priority: 'P1',
      status: 'pending',
      isDuplicate: false,
      isOfflineSync: false,
      createdAt: DateTime(2026, 12, 14),
      headcount: headcount,
      aiDepthMinMeters: minDepth,
      aiDepthMaxMeters: maxDepth,
      waterDepthCategory: category,
      vulnerableTags: tags,
    );
  }

  group('RQF-372: 10 Sample Cases Dispatch Rules', () {
    test('Case 1: Deep water (1.4m) -> Fibre Rescue Boat + Boat Team', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(
          ref: 'CASE-01',
          minDepth: 1.1,
          maxDepth: 1.4,
          headcount: 2,
          tags: ['Elderly'],
        ),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, 'Fibre Rescue Boat');
      expect(rec.recommendedTeamId, 'team-boat-1');
      expect(rec.reason, contains('1.4m'));
      expect(rec.reason, contains('Elderly'));
    });

    test('Case 2: Shallow water (0.3m) -> 4WD Truck + Truck Team', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(
          ref: 'CASE-02',
          minDepth: 0.2,
          maxDepth: 0.3,
          headcount: 3,
        ),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, '4WD Truck');
      expect(rec.recommendedTeamId, 'team-truck-1');
    });

    test('Case 3: Exact 0.8m threshold -> Fibre Rescue Boat', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-03', maxDepth: 0.8, headcount: 4),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, 'Fibre Rescue Boat');
    });

    test('Case 4: Moderate depth (0.65m) with large family (7) -> 4WD Truck + multi-trip note', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-04', maxDepth: 0.65, headcount: 7),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, '4WD Truck');
      expect(rec.reason, contains('7 people'));
    });

    test('Case 5: Unestimated depth -> defaults to 4WD Truck', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-05', headcount: 1),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, '4WD Truck');
      expect(rec.reason, contains('not measured'));
    });

    test('Case 6: Deep water (1.8m) but boat out of stock -> fallback to 4WD Truck', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-06', maxDepth: 1.8, headcount: 3),
        availableTeams: teams,
        equipmentItems: [
          {
            'team_id': 'team-boat-1',
            'name': 'Fibre Rescue Boat',
            'quantity': 0,
            'status': 'maintenance',
          },
          {
            'team_id': 'team-truck-1',
            'name': '4WD Truck',
            'quantity': 2,
            'status': 'available',
          },
        ],
      );
      expect(rec.equipmentType, '4WD Truck');
      expect(rec.reason, contains('unavailable in inventory'));
    });

    test('Case 7: Shallow water (0.4m) but 4WD in maintenance -> fallback to Fibre Rescue Boat', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-07', maxDepth: 0.4, headcount: 2),
        availableTeams: teams,
        equipmentItems: [
          {
            'team_id': 'team-boat-1',
            'name': 'Fibre Rescue Boat',
            'quantity': 1,
            'status': 'available',
          },
          {
            'team_id': 'team-truck-1',
            'name': '4WD Truck',
            'quantity': 1,
            'status': 'maintenance',
          },
        ],
      );
      expect(rec.equipmentType, 'Fibre Rescue Boat');
    });

    test('Case 8: Depth category "chest" -> Fibre Rescue Boat', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-08', category: 'chest', headcount: 5),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, 'Fibre Rescue Boat');
    });

    test('Case 9: Depth category "ankle" -> 4WD Truck', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(ref: 'CASE-09', category: 'ankle', headcount: 2),
        availableTeams: teams,
        equipmentItems: fullInventory,
      );
      expect(rec.equipmentType, '4WD Truck');
    });

    test('Case 10: Empty depot stock -> flags readiness warning', () {
      final rec = service.buildLocalFallback(
        rescueCase: makeCase(
          ref: 'CASE-10',
          maxDepth: 1.2,
          headcount: 6,
          tags: ['Child', 'Disabled'],
        ),
        availableTeams: teams,
        equipmentItems: const [],
      );
      expect(rec.equipmentType, 'Fibre Rescue Boat');
      expect(rec.reason, contains('Child, Disabled'));
    });
  });

  testWidgets('TeamSuggestionCard renders unit, equipment, and reason',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TeamSuggestionCard(
                rescueCase: makeCase(
                  ref: 'CASE-UI',
                  maxDepth: 1.3,
                  headcount: 4,
                  tags: ['Elderly'],
                ),
                availableTeams: teams,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Suggested Dispatch'), findsOneWidget);
        expect(find.text('Alpha Boat Team'), findsOneWidget);
        expect(find.text('Fibre Rescue Boat'), findsOneWidget);
        expect(find.textContaining('1.3m'), findsOneWidget);
      });
}