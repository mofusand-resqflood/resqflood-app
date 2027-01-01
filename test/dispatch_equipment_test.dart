// RQF-372: equipment type suggestion rules and the AI call with rule fallback.
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/dispatch_service.dart';

DispatchCandidateCase caseWith(double? depth, int people) {
  return DispatchCandidateCase(
    id: 'c1',
    caseRef: 'REQ-1',
    title: 'Flood rescue',
    priority: 'P1',
    createdAt: DateTime(2026, 12, 14, 8),
    waterDepthMeters: depth,
    peopleCount: people,
  );
}

const rankedTeams = [
  RankedDispatchTeam(
    teamId: 't-boat',
    teamName: 'Alpha Boat Team',
    score: 80,
    activeCases: 0,
  ),
  RankedDispatchTeam(
    teamId: 't-land',
    teamName: 'Beta Land Team',
    score: 70,
    activeCases: 0,
  ),
];

const teams = [
  DispatchCandidateTeam(id: 't-land', name: 'Beta Land Team'),
  DispatchCandidateTeam(id: 't-boat', name: 'Alpha Boat Team'),
];

const fullStock = [
  DispatchEquipment(
    teamId: 't-boat',
    category: 'boat',
    name: 'Rescue Boat',
    quantity: 1,
  ),
  DispatchEquipment(
    teamId: 't-boat',
    category: 'life_jackets',
    name: 'Life Vests',
    quantity: 10,
  ),
  DispatchEquipment(
    teamId: 't-land',
    category: '4wd_truck',
    name: '4x4 Truck',
    quantity: 1,
  ),
];

List<DispatchEquipment> stockWith({
  bool boatReady = true,
  bool truckReady = true,
}) {
  return [
    DispatchEquipment(
      teamId: 't-boat',
      category: 'boat',
      quantity: 1,
      isAvailable: boatReady,
    ),
    DispatchEquipment(
      teamId: 't-land',
      category: '4wd_truck',
      quantity: truckReady ? 1 : 0,
    ),
  ];
}

class Sample {
  const Sample(
    this.name,
    this.depth,
    this.people,
    this.stock,
    this.type,
    this.checked,
    this.available,
    this.teamId, {
    this.reasonHas,
  });

  final String name;
  final double? depth;
  final int people;
  final List<DispatchEquipment> stock;
  final String type;
  final bool checked;
  final bool available;
  final String? teamId;
  final String? reasonHas;
}

void main() {
  const boat = DispatchService.boatType;
  const truck = DispatchService.truckType;

  final samples = <Sample>[
    Sample('1 deep water', 1.2, 2, fullStock, boat, true, true, 't-boat'),
    Sample('2 exactly 0.8m', 0.8, 1, fullStock, boat, true, true, 't-boat'),
    Sample(
      '3 just under 0.8m',
      0.79,
      1,
      fullStock,
      truck,
      true,
      true,
      't-land',
    ),
    Sample(
      '4 crowd at 0.6m',
      0.6,
      6,
      fullStock,
      boat,
      true,
      true,
      't-boat',
      reasonHas: 'boat is safer',
    ),
    Sample(
      '5 small group at 0.6m',
      0.6,
      4,
      fullStock,
      truck,
      true,
      true,
      't-land',
    ),
    Sample(
      '6 depth unknown',
      null,
      1,
      fullStock,
      truck,
      true,
      true,
      't-land',
      reasonHas: 'unknown',
    ),
    Sample(
      '7 boat unavailable',
      1.5,
      2,
      stockWith(boatReady: false),
      truck,
      true,
      true,
      't-land',
      reasonHas: 'not available',
    ),
    Sample(
      '8 truck out of stock',
      0.3,
      1,
      stockWith(truckReady: false),
      boat,
      true,
      true,
      't-boat',
      reasonHas: 'not available',
    ),
    Sample(
      '9 nothing ready',
      1.0,
      3,
      stockWith(boatReady: false, truckReady: false),
      boat,
      true,
      false,
      null,
      reasonHas: 'Confirm stock',
    ),
    Sample(
      '10 no inventory rows',
      1.0,
      3,
      const [],
      boat,
      false,
      false,
      null,
      reasonHas: 'not checked',
    ),
  ];

  group('suggestEquipment, 10 sample cases', () {
    for (final s in samples) {
      test(s.name, () {
        final result = DispatchService.suggestEquipment(
          targetCase: caseWith(s.depth, s.people),
          rankedTeams: rankedTeams,
          equipment: s.stock,
        );

        expect(result.type, s.type);
        expect(result.checked, s.checked);
        expect(result.available, s.available);
        expect(result.teamId, s.teamId);
        if (s.reasonHas != null) {
          expect(result.reason, contains(s.reasonHas!));
        }
      });
    }

    test('gear of a team that cannot be assigned is ignored', () {
      final result = DispatchService.suggestEquipment(
        targetCase: caseWith(1.2, 1),
        rankedTeams: const [
          RankedDispatchTeam(
            teamId: 't-land',
            teamName: 'Beta Land Team',
            score: 70,
            activeCases: 0,
          ),
        ],
        equipment: fullStock,
      );
      // The boat belongs to a team that cannot be assigned, so it does not
      // count and the truck is suggested instead.
      expect(result.type, truck);
      expect(result.teamId, 't-land');
      expect(result.reason, contains('not available'));
    });

    test('classifyEquipment reads the category first, then the name', () {
      String? type(String category, [String name = '']) =>
          DispatchService.classifyEquipment(
            DispatchEquipment(
              teamId: 't',
              category: category,
              name: name,
              quantity: 1,
            ),
          );

      expect(type('boat'), boat);
      expect(type('4wd_truck'), truck);
      expect(type('general', 'Spare Boat'), boat);
      expect(type('life_jackets', 'Life Vests'), isNull);
    });
  });

  group('rule-based recommendation', () {
    test('without an equipment list it behaves as before', () {
      final result = DispatchService.computeRuleBasedRecommendation(
        targetCase: caseWith(1.2, 2),
        teams: teams,
        allCases: [caseWith(1.2, 2)],
      );
      expect(result.equipment, isNull);
      expect(result.reason, isNot(contains('Fibre Rescue Boat')));
    });

    test('prefers the team that owns the suggested equipment', () {
      final result = DispatchService.computeRuleBasedRecommendation(
        targetCase: caseWith(1.2, 2),
        teams: teams,
        allCases: [caseWith(1.2, 2)],
        equipment: fullStock,
      );
      expect(result.recommendedTeamId, 't-boat');
      expect(result.equipment!.type, boat);
      expect(result.reason, contains('Fibre Rescue Boat'));
      expect(result.isRuleFallback, isTrue);
    });
  });

  group('recommendForCase', () {
    Map<String, dynamic> aiAnswer({
      bool withEquipment = true,
      String teamId = 't-boat',
    }) {
      return {
        'recommended_team_id': teamId,
        'recommended_team_name': 'Alpha Boat Team',
        'score': 88,
        'reason': 'Boat is needed for 1.2m water and Alpha has one ready.',
        'source': 'ai',
        if (withEquipment) ...{
          'equipment_type': boat,
          'equipment_checked': true,
          'equipment_available': true,
          'equipment_quantity': 1,
          'equipment_team_id': 't-boat',
          'equipment_reason':
              'Water depth 1.2m is 0.8m or more, so a boat is needed.',
        },
      };
    }

    test('uses the AI answer when it is complete', () async {
      final service = DispatchService(
        remoteCaseRecommender: (c, t, e) async => aiAnswer(),
      );
      final result = await service.recommendForCase(
        targetCase: caseWith(1.2, 2),
        teams: teams,
        equipment: fullStock,
      );

      expect(result.isRuleFallback, isFalse);
      expect(result.recommendedTeamId, 't-boat');
      expect(result.reason, contains('Alpha has one ready'));
      expect(result.equipment!.type, boat);
    });

    test('falls back to the rules when the call returns nothing', () async {
      final service = DispatchService(
        remoteCaseRecommender: (c, t, e) async => null,
      );
      final result = await service.recommendForCase(
        targetCase: caseWith(1.2, 2),
        teams: teams,
        equipment: fullStock,
      );

      expect(result.isRuleFallback, isTrue);
      expect(result.equipment!.type, boat);
      expect(result.recommendedTeamId, 't-boat');
    });

    test('falls back to the rules when the call fails', () async {
      final service = DispatchService(
        remoteCaseRecommender: (c, t, e) async => throw Exception('offline'),
      );
      final result = await service.recommendForCase(
        targetCase: caseWith(0.3, 1),
        teams: teams,
        equipment: fullStock,
      );

      expect(result.isRuleFallback, isTrue);
      expect(result.equipment!.type, truck);
    });

    test('an older function without equipment fields is not trusted', () async {
      final service = DispatchService(
        remoteCaseRecommender: (c, t, e) async =>
            aiAnswer(withEquipment: false),
      );
      final result = await service.recommendForCase(
        targetCase: caseWith(1.2, 2),
        teams: teams,
        equipment: fullStock,
      );

      expect(result.isRuleFallback, isTrue);
      expect(result.equipment, isNotNull);
    });

    test('a team that was not asked about is not trusted', () async {
      final service = DispatchService(
        remoteCaseRecommender: (c, t, e) async =>
            aiAnswer(teamId: 'someone-else'),
      );
      final result = await service.recommendForCase(
        targetCase: caseWith(1.2, 2),
        teams: teams,
        equipment: fullStock,
      );

      expect(result.isRuleFallback, isTrue);
      expect(result.recommendedTeamId, 't-boat');
    });
  });
}
