// ResQFlood | First Responder | Testing
//
// RQF-367: mini operational map with sample data, and the Command Center
// (Home) tab assembling its sections. No Supabase and no map tiles are used.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/responder/home/command_center_screen.dart';
import 'package:resqflood_app/features/responder/home/widgets/current_mission_card.dart';
import 'package:resqflood_app/features/responder/home/widgets/dispatch_command_card.dart';
import 'package:resqflood_app/features/responder/home/widgets/mini_operational_map.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/mission_service.dart';

/// Backend with no assigned mission, so CurrentMissionCard needs no Supabase.
class _NoMissionBackend implements MissionStatusBackend {
  @override
  Future<Map<String, dynamic>?> fetchCurrentMission({
    String? requestId,
  }) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not used here');
}

RescueCase _case(
  String id,
  String priority, {
  String status = 'pending',
  bool withGps = true,
}) {
  return RescueCase(
    id: id,
    caseRef: 'RQ-$id',
    title: 'Case $id',
    priority: priority,
    status: status,
    latitude: withGps ? 1.5600 : null,
    longitude: withGps ? 103.6400 : null,
    isDuplicate: false,
    isOfflineSync: false,
    createdAt: DateTime(2026, 12, 11),
  );
}

Widget _wrapMap(
  MiniOperationalMapData data, {
  ValueChanged<RescueCase>? onTap,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: MiniOperationalMap(
          data: data,
          showTiles: false,
          onCaseTap: onTap,
        ),
      ),
    ),
  );
}

Color _pinColor(WidgetTester tester, String caseId) {
  final icon = tester.widget<Icon>(
    find.descendant(
      of: find.byKey(ValueKey('case-pin-$caseId')),
      matching: find.byType(Icon),
    ),
  );
  return icon.color!;
}

void main() {
  group('RQF-367 MiniOperationalMap', () {
    testWidgets('shows every layer from the sample data', (tester) async {
      final data = MiniOperationalMapData.sample();
      await tester.pumpWidget(_wrapMap(data));
      await tester.pumpAndSettle();

      // Sample data is clearly labelled.
      expect(find.byKey(const Key('mini_map_sample_badge')), findsOneWidget);

      // Victim pins.
      for (final c in data.cases) {
        expect(find.byKey(ValueKey('case-pin-${c.id}')), findsOneWidget);
      }
      // Other teams.
      for (final t in data.teams) {
        expect(find.byKey(ValueKey('team-marker-${t.teamId}')), findsOneWidget);
      }
      // Road closures.
      for (final r in data.roadClosures) {
        expect(find.byKey(ValueKey('road-closure-${r.id}')), findsOneWidget);
      }
      // PPS locations.
      for (final p in data.ppsLocations) {
        expect(find.byKey(ValueKey('pps-marker-${p.id}')), findsOneWidget);
      }
      // Hazard zones are polygons.
      final hazardLayer = tester.widget<PolygonLayer>(
        find.byKey(const Key('mini_map_hazard_layer')),
      );
      expect(hazardLayer.polygons, hasLength(data.hazardZones.length));

      // Legend counts.
      expect(find.text('P1 (1)'), findsOneWidget);
      expect(find.text('P2 (1)'), findsOneWidget);
      expect(find.text('P3 (1)'), findsOneWidget);
      expect(find.text('P4 (1)'), findsOneWidget);
      expect(find.text('Teams (2)'), findsOneWidget);
      expect(find.text('Hazard zones (2)'), findsOneWidget);
      expect(find.text('Road closures (2)'), findsOneWidget);
      expect(find.text('PPS (2)'), findsOneWidget);
    });

    testWidgets('case pins are coloured by priority', (tester) async {
      final data = MiniOperationalMapData(
        cases: [
          _case('a', 'P1'),
          _case('b', 'P2'),
          _case('c', 'P3'),
          _case('d', 'P4'),
        ],
      );
      await tester.pumpWidget(_wrapMap(data));
      await tester.pumpAndSettle();

      expect(_pinColor(tester, 'a'), Colors.red);
      expect(_pinColor(tester, 'b'), Colors.orange);
      expect(_pinColor(tester, 'c'), Colors.blue);
      expect(_pinColor(tester, 'd'), Colors.grey);
    });

    testWidgets('resolved cases and cases without GPS get no pin', (
      tester,
    ) async {
      final data = MiniOperationalMapData(
        cases: [
          _case('open', 'P1'),
          _case('done', 'P1', status: 'resolved'),
          _case('nogps', 'P2', withGps: false),
        ],
      );
      await tester.pumpWidget(_wrapMap(data));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('case-pin-open')), findsOneWidget);
      expect(find.byKey(const ValueKey('case-pin-done')), findsNothing);
      expect(find.byKey(const ValueKey('case-pin-nogps')), findsNothing);
      expect(find.byKey(const Key('mini_map_no_gps_note')), findsOneWidget);
      expect(find.byKey(const Key('mini_map_sample_badge')), findsNothing);
    });

    testWidgets('hazard zones with fewer than 3 points are skipped', (
      tester,
    ) async {
      const data = MiniOperationalMapData(
        hazardZones: [
          MapHazardZone(
            id: 'bad',
            name: 'Line only',
            points: [LatLng(1.55, 103.63), LatLng(1.56, 103.64)],
          ),
        ],
      );
      await tester.pumpWidget(_wrapMap(data));
      await tester.pumpAndSettle();

      final layer = tester.widget<PolygonLayer>(
        find.byKey(const Key('mini_map_hazard_layer')),
      );
      expect(layer.polygons, isEmpty);
      expect(find.byKey(const Key('mini_map_empty')), findsOneWidget);
    });

    testWidgets('tapping a case pin reports that case', (tester) async {
      RescueCase? tapped;
      await tester.pumpWidget(
        _wrapMap(
          MiniOperationalMapData(cases: [_case('a', 'P1')]),
          onTap: (c) => tapped = c,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('case-pin-a')));
      await tester.pump();
      expect(tapped?.id, 'a');
    });
  });

  group('RQF-367 CommandCenterScreen', () {
    testWidgets('Home tab assembles mission, dispatch and map sections', (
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
            mapData: MiniOperationalMapData.sample(),
            showMapTiles: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Command Center'), findsOneWidget);
      expect(find.byType(CurrentMissionCard), findsOneWidget);
      expect(find.byType(DispatchCommandCard), findsOneWidget);
      expect(find.byType(MiniOperationalMap), findsOneWidget);
      expect(
        find.byKey(const ValueKey('case-pin-sample-case-1')),
        findsOneWidget,
      );
    });
  });
}
