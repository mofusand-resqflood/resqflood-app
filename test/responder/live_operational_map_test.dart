// RQF-367: the Home tab map shows live data, not sample data.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/command_center_screen.dart';
import 'package:resqflood_app/features/responder/home/widgets/live_operational_map.dart';
import 'package:resqflood_app/features/responder/home/widgets/mini_operational_map.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/mission_service.dart';
import 'package:resqflood_app/services/team_location_service.dart';

class _NoMissionBackend implements MissionStatusBackend {
  @override
  Future<Map<String, dynamic>?> fetchCurrentMission({
    String? requestId,
  }) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not used here');
}

RescueCase _case(String id, String priority) => RescueCase(
  id: id,
  caseRef: 'RQ-$id',
  title: 'Case $id',
  priority: priority,
  status: 'pending',
  latitude: 1.56,
  longitude: 103.64,
  isDuplicate: false,
  isOfflineSync: false,
  createdAt: DateTime(2026, 12, 21),
);

TeamLocationSnapshot _team(String id) => TeamLocationSnapshot(
  teamId: id,
  latitude: 1.55,
  longitude: 103.63,
  recordedAt: DateTime(2026, 12, 21),
);

BlockedRoad _road(String id) => BlockedRoad(
  id: id,
  roadName: 'Jalan $id',
  note: 'Flooded',
  latitude: 1.57,
  longitude: 103.65,
  status: 'verified',
);

Shelter _shelter(String id) => Shelter(
  id: id,
  name: 'PPS $id',
  address: 'Skudai',
  latitude: 1.58,
  longitude: 103.66,
  capacity: 100,
  currentOccupancy: 10,
  status: 'open',
);

OperationalMapLoader _loader({
  bool failCases = false,
  bool failTeams = false,
  bool failRoads = false,
  bool failShelters = false,
}) {
  return OperationalMapLoader(
    casesLoader: () async {
      if (failCases) throw StateError('offline');
      return [_case('live-1', 'P1'), _case('live-2', 'P3')];
    },
    teamsLoader: () async {
      if (failTeams) throw StateError('offline');
      return [_team('TEAM-A'), _team('TEAM-B')];
    },
    roadsLoader: () async {
      if (failRoads) throw StateError('offline');
      return [_road('road-1')];
    },
    sheltersLoader: () async {
      if (failShelters) throw StateError('offline');
      return [_shelter('pps-1'), _shelter('pps-2')];
    },
  );
}

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('RQF-367 OperationalMapLoader', () {
    test('loads cases, teams, road closures and PPS as real data', () async {
      final result = await _loader().load();

      expect(result.failedLayers, isEmpty);
      expect(result.data.isSample, isFalse);
      expect(result.data.cases.map((c) => c.id), ['live-1', 'live-2']);
      expect(result.data.teams.map((t) => t.teamId), ['TEAM-A', 'TEAM-B']);
      expect(result.data.roadClosures.map((r) => r.id), ['road-1']);
      expect(result.data.ppsLocations.map((p) => p.id), ['pps-1', 'pps-2']);
    });

    test('hides the signed-in responder own team ("other teams")', () async {
      final result = await _loader().load(excludeTeamId: 'TEAM-A');
      expect(result.data.teams.map((t) => t.teamId), ['TEAM-B']);
    });

    test('one failing layer does not hide the others', () async {
      final result = await _loader(failTeams: true).load();

      expect(result.failedLayers, ['teams']);
      expect(result.data.teams, isEmpty);
      expect(result.data.cases, hasLength(2));
      expect(result.data.ppsLocations, hasLength(2));
    });

    test(
      'every layer failing gives an empty map and names all layers',
      () async {
        final result = await _loader(
          failCases: true,
          failTeams: true,
          failRoads: true,
          failShelters: true,
        ).load();

        expect(result.data.isEmpty, isTrue);
        expect(result.failedLayers, hasLength(4));
        expect(result.data.isSample, isFalse);
      },
    );

    test('a layer that never answers times out instead of hanging', () async {
      final loader = OperationalMapLoader(
        casesLoader: () => Completer<List<RescueCase>>().future,
        teamsLoader: () async => [],
        roadsLoader: () async => [],
        sheltersLoader: () async => [],
        timeout: const Duration(milliseconds: 50),
      );
      final result = await loader.load();
      expect(result.failedLayers, ['cases']);
    });
  });

  group('RQF-367 LiveOperationalMap', () {
    testWidgets(
      'shows a loading card, then the live pins and no sample badge',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            LiveOperationalMap(
              loader: _loader(),
              showTiles: false,
              refreshInterval: null,
            ),
          ),
        );
        expect(find.byKey(const Key('live_map_loading')), findsOneWidget);

        await tester.pumpAndSettle();

        expect(find.byKey(const Key('live_map_loading')), findsNothing);
        expect(find.byType(MiniOperationalMap), findsOneWidget);
        expect(find.byKey(const Key('mini_map_sample_badge')), findsNothing);
        expect(find.byKey(const ValueKey('case-pin-live-1')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('team-marker-TEAM-B')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('road-closure-road-1')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('pps-marker-pps-1')), findsOneWidget);
        expect(find.byKey(const Key('live_map_partial')), findsNothing);
      },
    );

    testWidgets('names the layer that could not load', (tester) async {
      await tester.pumpWidget(
        _wrap(
          LiveOperationalMap(
            loader: _loader(failRoads: true, failShelters: true),
            showTiles: false,
            refreshInterval: null,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final note = tester.widget<Text>(
        find.byKey(const Key('live_map_partial')),
      );
      expect(note.data, contains('road closures'));
      expect(note.data, contains('PPS locations'));
      expect(find.byKey(const ValueKey('case-pin-live-1')), findsOneWidget);
    });

    testWidgets('refreshes on its timer and stops when removed', (
      tester,
    ) async {
      var calls = 0;
      final loader = OperationalMapLoader(
        casesLoader: () async {
          calls++;
          return [_case('live-$calls', 'P2')];
        },
        teamsLoader: () async => [],
        roadsLoader: () async => [],
        sheltersLoader: () async => [],
      );

      await tester.pumpWidget(
        _wrap(
          LiveOperationalMap(
            loader: loader,
            showTiles: false,
            refreshInterval: const Duration(seconds: 30),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);

      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byKey(const ValueKey('case-pin-live-2')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 61));
      expect(calls, 2);
    });
  });

  group('RQF-367 Home tab uses the live map', () {
    testWidgets('CommandCenterScreen without fixed data loads live pins', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final broadcast = LocationBroadcastService();
      addTearDown(broadcast.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: CommandCenterScreen(
            broadcastService: broadcast,
            missionService: MissionService(backend: _NoMissionBackend()),
            mapLoader: _loader(),
            showMapTiles: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LiveOperationalMap), findsOneWidget);
      expect(find.byKey(const Key('mini_map_sample_badge')), findsNothing);
      expect(find.byKey(const ValueKey('case-pin-live-1')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('case-pin-sample-case-1')),
        findsNothing,
      );
    });

    test(
      'the Home tab shows the map by default (the shell does not hide it)',
      () {
        const home = CommandCenterScreen(showAppBar: false);
        expect(home.showMiniMap, isTrue);
      },
    );
  });
}
