import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/teams/teams_screen.dart';
import 'package:resqflood_app/models/team.dart';
import 'package:resqflood_app/services/duty_status_service.dart';
import 'package:resqflood_app/services/team_service.dart';

class _FakeDutyStatusService extends DutyStatusService {
  @override
  Future<bool> getMyDutyStatus() async => true;

  @override
  Future<MyTeamInfo?> getMyTeam() async => const MyTeamInfo(
    teamName: 'Alpha Boat Team',
    stationName: 'Shah Alam Station',
  );
}

void main() {
  group('RQF-379 Active Teams Realtime Monitoring', () {
    test('TeamService merges live active request load with team rows', () {
      final rawTeams = [
        {
          'id': 't1',
          'name': 'Alpha Boat Team',
          'zone_name': 'Zone A - Shah Alam North',
          'status': 'available',
          'is_active': true,
        },
        {
          'id': 't2',
          'name': 'Beta Rescue Team',
          'zone_name': 'Zone B - Klang Central',
          'status': 'en_route',
          'is_active': true,
        },
        {
          'id': 't3',
          'name': 'Gamma Rapid Unit',
          'zone_name': 'Zone C - Port Klang',
          'status': 'on_scene',
          'is_active': true,
        },
      ];

      final rawRequests = [
        {'id': 'r1', 'assigned_team_id': 't2', 'status': 'assigned'},
        {'id': 'r2', 'assigned_team_id': 't3', 'status': 'in_progress'},
        {'id': 'r3', 'assigned_team_id': 't3', 'status': 'assigned'},
        {'id': 'r4', 'assigned_team_id': 't3', 'status': 'resolved'},
      ];

      final loadMap = TeamService.computeActiveLoadByTeam(rawRequests);
      final teams = TeamService.mergeTeamsWithLoad(
        rawTeams,
        activeLoadByTeamId: loadMap,
      );

      expect(teams, hasLength(3));
      expect(teams[0].statusLabel, 'Available');
      expect(teams[0].currentLoad, 0);
      expect(teams[1].statusLabel, 'En Route');
      expect(teams[1].currentLoad, 1);
      expect(teams[2].statusLabel, 'On Scene');
      expect(teams[2].currentLoad, 2);
    });

    testWidgets(
      'renders 3 teams with zone, status, load, filters, and updates in real time',
      (tester) async {
        final controller = StreamController<List<Team>>.broadcast();
        addTearDown(controller.close);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TeamsScreen(
                dutyStatusService: _FakeDutyStatusService(),
                teamsStream: controller.stream,
              ),
            ),
          ),
        );

        final initialTeams = [
          const Team(
            id: 't1',
            name: 'Alpha Boat Team',
            zoneName: 'Zone A - Shah Alam North',
            status: 'available',
            currentLoad: 0,
            maxLoad: 3,
          ),
          const Team(
            id: 't2',
            name: 'Beta Rescue Team',
            zoneName: 'Zone B - Klang Central',
            status: 'en_route',
            currentLoad: 1,
            maxLoad: 3,
          ),
          const Team(
            id: 't3',
            name: 'Gamma Rapid Unit',
            zoneName: 'Zone C - Port Klang',
            status: 'on_scene',
            currentLoad: 2,
            maxLoad: 3,
          ),
        ];

        controller.add(initialTeams);
        await tester.pumpAndSettle();

        expect(find.text('Alpha Boat Team'), findsOneWidget);
        expect(find.text('Zone A - Shah Alam North'), findsOneWidget);
        expect(find.text('0 / 3 active cases'), findsOneWidget);

        expect(find.text('Beta Rescue Team'), findsOneWidget);
        expect(find.text('Zone B - Klang Central'), findsOneWidget);
        expect(find.text('1 / 3 active case'), findsOneWidget);

        expect(find.text('Gamma Rapid Unit'), findsOneWidget);
        expect(find.text('Zone C - Port Klang'), findsOneWidget);
        expect(find.text('2 / 3 active cases'), findsOneWidget);

        // Filter by "En Route"
        await tester.tap(find.byKey(const Key('teams_filter_en_route')));
        await tester.pumpAndSettle();

        expect(find.text('Beta Rescue Team'), findsOneWidget);
        expect(find.text('Gamma Rapid Unit'), findsNothing);

        // Reset filter to "All"
        await tester.tap(find.byKey(const Key('teams_filter_all')));
        await tester.pumpAndSettle();

        // Emit real-time status & load change for Alpha Boat Team: Available -> On Scene (load 2)
        controller.add([
          initialTeams[0].copyWith(status: 'on_scene', currentLoad: 2),
          initialTeams[1],
          initialTeams[2],
        ]);
        await tester.pumpAndSettle();

        expect(find.text('On Scene'), findsNWidgets(3));
        expect(find.text('2 / 3 active cases'), findsNWidgets(2));
      },
    );
  });

  group('RQF-379 live status and load from missions', () {
    final teamRows = [
      {
        'id': 't1',
        'name': 'Alpha Boat Team',
        'zone_name': 'Zone A',
        'status': 'available',
      },
      {
        'id': 't2',
        'name': 'Beta Land Team',
        'zone_name': 'Zone B',
        'status': 'deployed',
      },
      {
        'id': 't3',
        'name': 'Gamma Unit',
        'zone_name': 'Zone C',
        'status': 'deployed',
      },
    ];

    test('a rescued mission no longer counts as load', () {
      final load = TeamService.computeActiveLoadByTeam([
        {'assigned_team_id': 't1', 'status': 'rescued'},
        {'assigned_team_id': 't1', 'status': 'on_the_way'},
      ]);
      expect(load['t1'], 1);
    });

    test('load counts missions from requests and cases together', () {
      final load = TeamService.computeActiveLoadByTeam([
        {'assigned_team_id': 't2', 'status': 'assigned'},
        {'assigned_team_id': 't2', 'status': 'in_progress'},
      ]);
      expect(load['t2'], 2);
    });

    test('phase: on scene wins over en route, transporting is on scene', () {
      final phases = TeamService.computeActivePhaseByTeam([
        {'assigned_team_id': 't1', 'status': 'on_the_way'},
        {'assigned_team_id': 't1', 'status': 'on_scene'},
        {'assigned_team_id': 't2', 'status': 'assigned'},
        {'assigned_team_id': 't3', 'status': 'transporting'},
        {'assigned_team_id': 't4', 'status': 'rescued'},
        {'assigned_team_id': '', 'status': 'on_scene'},
      ]);
      expect(phases, {'t1': 'on_scene', 't2': 'en_route', 't3': 'on_scene'});
    });

    test('merge shows the live phase instead of the stored status', () {
      final rows = [
        {'assigned_team_id': 't2', 'status': 'assigned'},
        {'assigned_team_id': 't3', 'status': 'on_scene'},
      ];
      final teams = TeamService.mergeTeamsWithLoad(
        teamRows,
        activeLoadByTeamId: TeamService.computeActiveLoadByTeam(rows),
        activePhaseByTeamId: TeamService.computeActivePhaseByTeam(rows),
      );

      expect(teams[0].statusLabel, 'Available');
      expect(teams[1].statusLabel, 'En Route');
      expect(teams[2].statusLabel, 'On Scene');
      expect(teams[2].currentLoad, 1);
    });

    test('a team with no running mission keeps its stored status', () {
      final teams = TeamService.mergeTeamsWithLoad(teamRows);
      expect(teams[0].statusLabel, 'Available');
      expect(teams[1].statusLabel, 'En Route');
    });
  });
}
