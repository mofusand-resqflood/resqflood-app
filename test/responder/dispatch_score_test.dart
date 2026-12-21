// RQF-364: AI dispatch recommendation, rule-based scoring (the fallback used
// when the AI function fails). 10 sample cases with hand-worked scores.
//
// Score = criticality + water depth + distance + duplicates - workload,
// kept between 0 and 100.
//   criticality: P1/critical 40, P2/high 28, P3 18, other 12
//   depth: >=1.5 m 25, >=0.8 m 18, >=0.3 m 12, below 6, unknown 5
//   distance: <=2 km 25, <=5 km 20, <=10 km 14, <=20 km 8, else 3;
//             no GPS but same station 18; otherwise 10
//   duplicates: 8 per nearby report within 75 m and 3 h, at most 24
//   workload: -12 per active mission, at most -36
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/dispatch_service.dart';

const _baseLat = 1.5000;
const _baseLon = 103.7000;
final _now = DateTime.utc(2026, 12, 21, 8);

/// A latitude [km] kilometres north of the case.
double _northOf(double km) => _baseLat + km / 111.195;

DispatchCandidateCase _case({
  String id = 'case-1',
  String priority = 'P1',
  double? depth,
  double? lat = _baseLat,
  double? lon = _baseLon,
  String? stationId,
}) => DispatchCandidateCase(
  id: id,
  caseRef: 'RQ-$id',
  title: 'Sample case $id',
  priority: priority,
  createdAt: _now,
  waterDepthMeters: depth,
  latitude: lat,
  longitude: lon,
  stationId: stationId,
);

DispatchCandidateTeam _team(
  String id, {
  double? km,
  int active = 0,
  String? stationId,
}) => DispatchCandidateTeam(
  id: id,
  name: 'Team $id',
  stationId: stationId,
  latitude: km == null ? null : _northOf(km),
  longitude: km == null ? null : _baseLon,
  activeCases: active,
);

DispatchRecommendation _recommend(
  DispatchCandidateCase target,
  List<DispatchCandidateTeam> teams, {
  List<DispatchCandidateCase> others = const [],
}) => DispatchService.computeRuleBasedRecommendation(
  targetCase: target,
  teams: teams,
  allCases: [target, ...others],
);

void main() {
  group('RQF-364 rule-based scoring: 10 sample cases', () {
    test('1. P1, 1.6 m deep, team 0.5 km away and free scores 90', () {
      final rec = _recommend(_case(depth: 1.6), [_team('a', km: 0.5)]);
      expect(rec.score, 90); // 40 + 25 + 25
      expect(rec.recommendedTeamId, 'a');
      expect(rec.rankedTeams.first.distanceKm, closeTo(0.5, 0.05));
    });

    test('2. P2 (high), 0.9 m, team about 3 km away scores 66', () {
      final rec = _recommend(_case(priority: 'high', depth: 0.9), [
        _team('a', km: 3),
      ]);
      expect(rec.score, 66); // 28 + 18 + 20
    });

    test('3. P3, 0.4 m, team about 8 km away scores 44', () {
      final rec = _recommend(_case(priority: 'P3', depth: 0.4), [
        _team('a', km: 8),
      ]);
      expect(rec.score, 44); // 18 + 12 + 14
    });

    test('4. low priority, no depth, no GPS, same station scores 35', () {
      final rec = _recommend(
        _case(priority: 'low', lat: null, lon: null, stationId: 'STN-1'),
        [_team('a', stationId: 'STN-1')],
      );
      expect(rec.score, 35); // 12 + 5 + 18
      expect(rec.rankedTeams.first.distanceKm, isNull);
    });

    test('5. critical, 0.1 m, team about 12 km away scores 54', () {
      final rec = _recommend(_case(priority: 'critical', depth: 0.1), [
        _team('a', km: 12),
      ]);
      expect(rec.score, 54); // 40 + 6 + 8
    });

    test('6. no GPS and no station match gives the middle distance score', () {
      final rec = _recommend(
        _case(priority: 'P2', depth: 0.5, lat: null, lon: null),
        [_team('a')],
      );
      expect(rec.score, 50); // 28 + 12 + 10
    });

    test('7. a team more than 20 km away gets the lowest distance score', () {
      final rec = _recommend(_case(priority: 'P1', depth: 1.5), [
        _team('far', km: 30),
      ]);
      expect(rec.score, 68); // 40 + 25 + 3
    });

    test(
      '8. three duplicate reports add 24 points and the score stops at 100',
      () {
        final target = _case(depth: 1.5);
        final dupes = [
          for (var i = 1; i <= 3; i++)
            _case(id: 'dup-$i', lat: _northOf(0.02 * i)),
        ];
        final rec = _recommend(target, [_team('a', km: 0.5)], others: dupes);
        expect(rec.duplicateClusterIds, ['dup-1', 'dup-2', 'dup-3']);
        expect(rec.score, 100); // 40 + 25 + 25 + 24 = 114, kept at 100
        expect(
          rec.reason,
          contains('3 nearby duplicate reports within 75m/3h'),
        );
      },
    );

    test('9. a busy team close by loses to a free team farther away', () {
      final rec = _recommend(_case(priority: 'P2', depth: 0.9), [
        _team('busy', km: 1, active: 2), // 28 + 18 + 25 - 24 = 47
        _team('free', km: 6), // 28 + 18 + 14 = 60
      ]);
      expect(rec.recommendedTeamId, 'free');
      expect(rec.rankedTeams.map((t) => t.score), [60, 47]);
    });

    test('10. the workload penalty stops at 36 however many missions', () {
      final rec = _recommend(_case(priority: 'P2', depth: 0.9), [
        _team('swamped', km: 1, active: 10),
      ]);
      expect(rec.score, 35); // 28 + 18 + 25 - 36
    });
  });

  group('RQF-364 ranking details', () {
    test('equal scores: the nearer team comes first', () {
      final rec = _recommend(_case(depth: 1.0), [
        _team('farther', km: 1.5),
        _team('nearer', km: 0.5),
      ]);
      expect(rec.rankedTeams.map((t) => t.score).toSet(), hasLength(1));
      expect(rec.rankedTeams.map((t) => t.teamId), ['nearer', 'farther']);
    });

    test('the reason names the priority, depth, distance and team load', () {
      final rec = _recommend(_case(depth: 0.8), [_team('a', km: 0.5)]);
      expect(rec.isRuleFallback, isTrue);
      expect(rec.reason, contains('P1 priority'));
      expect(rec.reason, contains('0.8m water depth'));
      expect(rec.reason, contains('Team a is 0.5 km away'));
      expect(rec.reason, contains('team is currently free'));
    });

    test('with no available team it says so instead of guessing', () {
      expect(() => _recommend(_case(), const []), throwsA(isA<StateError>()));
    });

    test('the case and team convert to the JSON the AI function expects', () {
      final json = _case(depth: 1.2).toJson();
      expect(json['case_ref'], 'RQ-case-1');
      expect(json['water_depth_m'], 1.2);
      expect(json['created_at'], '2026-12-21T08:00:00.000Z');
      expect(_team('a', km: 1, active: 2).toJson()['active_cases'], 2);
    });
  });
}
