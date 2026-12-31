// RQF-341: flooded roads for responders and shelter managers: passability
// tiers, water trends, offline queue, vehicle routes, statistics, briefing and
// trust badges. No network, GPS or Supabase is used.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/responder/maps/widgets/road_detail_sheet.dart';
import 'package:resqflood_app/features/responder/maps/widgets/suggested_route_panel.dart';
import 'package:resqflood_app/features/responder/reports/reports_screen.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/route_comparison_card.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/demand_inundation_map.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/road_status.dart';
import 'package:resqflood_app/services/analytics_service.dart';
import 'package:resqflood_app/services/osrm_route_service.dart';
import 'package:resqflood_app/services/road_status_service.dart';
import 'package:resqflood_app/services/shift_briefing_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:resqflood_app/widgets/road_trust_badge.dart';

const _roadId = '11111111-2222-4333-8444-555555555555';
const _from = LatLng(1.5500, 103.6000);
const _flooded = LatLng(1.5500, 103.6100);
const _to = LatLng(1.5500, 103.6200);

const _official = FloodRoadInfo(
  floodType: FloodType.riverOverflow,
  passability: PassabilityTier.closedLight,
  trend: WaterTrend.rising,
  depthCm: 40,
  category: RoadCategory.federal,
  routeNumber: 'FT 001',
  sectionKm: 'KM 12.5',
  district: 'Kluang',
  floodedLengthM: 300,
  detourNote: 'Use Jalan B',
  source: RoadSourceType.officialJkr,
);

BlockedRoad _road(FloodRoadInfo flood, {String id = _roadId}) => BlockedRoad(
  id: id,
  roadName: 'Jalan Banjir',
  note: '',
  latitude: _flooded.latitude,
  longitude: _flooded.longitude,
  status: 'verified',
  flood: flood,
);

/// Two points give the direct way through the flood, three points a bypass.
OsrmRouteService _osrm() => OsrmRouteService(
  baseUrl: 'https://osrm.test',
  isOnline: () async => true,
  httpGet: (uri) async {
    final points = [
      for (final pair in uri.pathSegments.last.split(';'))
        [for (final n in pair.split(',')) double.parse(n)],
    ];
    return OsrmHttpResponse(
      200,
      jsonEncode({
        'code': 'Ok',
        'routes': [
          {
            'distance': points.length * 1000,
            'duration': 300,
            'geometry': {'coordinates': points},
          },
        ],
      }),
    );
  },
);

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

class _Analytics implements AnalyticsService {
  _Analytics(this.roads);

  final FloodedRoadStats? roads;

  @override
  Future<StationActivitySummary?> getMyStationActivitySummary() async => null;

  @override
  Future<FloodedRoadStats?> getFloodedRoadStats() async => roads;

  @override
  Future<List<AreaPerformance>> getMyStationAreaPerformance({
    String range = 'today',
  }) async => const [];

  @override
  Future<List<TeamPerformance>> getMyStationTeamPerformance({
    String range = 'today',
  }) async => const [];
}

// The same shape as the get_flooded_road_stats() database function.
final _stats = FloodedRoadStats.fromJson(const {
  'active': 2,
  'reopened': 1,
  'flooded_to_receded_minutes': 185,
  'receded_to_reopened_minutes': 30.4,
  'flooded_to_reopened_minutes': null,
  'by_district': [
    {'label': 'Kluang', 'active': 2, 'reopened': 0},
    {'label': 'unknown', 'active': 0, 'reopened': 1},
  ],
  'by_category': [
    {'label': 'FT', 'active': 1, 'reopened': 1},
    {'label': 'J', 'active': 1, 'reopened': 0},
  ],
  'by_depth': [
    {'label': 'above_waist', 'active': 2, 'reopened': 1},
  ],
  'by_trend': [
    {'label': 'rising', 'active': 1, 'reopened': 0},
    {'label': 'receding', 'active': 1, 'reopened': 1},
  ],
});

void main() {
  group('passability tiers and water trends', () {
    for (final tier in PassabilityTier.values) {
      for (final trend in WaterTrend.values) {
        test(
          '${tier.code} with ${trend.code} water is saved and read',
          () async {
            Map<String, dynamic>? patch;
            final service = RoadStatusService(
              userIdReader: () => 'responder-1',
              floodUpdater: (id, row) async => patch = {'id': id, ...row},
            );
            final outcome = await service.updateFloodStatus(
              road: const RoadStatus(
                id: _roadId,
                roadName: 'Jalan Test',
                status: 'pending',
              ),
              flood: FloodRoadInfo(passability: tier, trend: trend),
            );

            expect(outcome, RoadReportOutcome.sent);
            expect(patch!['status'], 'verified');

            // What a second account reads from the same row.
            final read = RoadStatus.fromJson({...patch!, 'road_name': 'x'});
            expect(read.displayTier, tier);
            expect(read.flood.trend, trend);
            expect(read.toBlockedRoad().displayTier, tier);
          },
        );
      }
    }

    test('only a light vehicle is stopped by a 4WD only road', () {
      bool blocks(PassabilityTier tier, VehicleProfile vehicle) =>
          _road(FloodRoadInfo(passability: tier)).blocks(vehicle);

      for (final vehicle in VehicleProfile.values) {
        expect(blocks(PassabilityTier.closedAll, vehicle), isTrue);
        expect(
          blocks(PassabilityTier.closedLight, vehicle),
          vehicle == VehicleProfile.light,
        );
        expect(blocks(PassabilityTier.oneLane, vehicle), isFalse);
        expect(blocks(PassabilityTier.passable, vehicle), isFalse);
      }
    });

    test('a reopened road blocks nobody', () {
      final road = _road(
        const FloodRoadInfo(
          passability: PassabilityTier.closedAll,
          stage: FloodStage.reopened,
        ),
      );
      expect(road.blocks(VehicleProfile.light), isFalse);
      expect(road.displayTier, PassabilityTier.passable);
    });

    test('all details survive the copy saved on the phone', () {
      final copy = BlockedRoad.fromJson(
        jsonDecode(jsonEncode(_road(_official).toJson()))
            as Map<String, dynamic>,
      );
      expect(copy.flood.toJson(), _official.toJson());
      expect(copy.flood.depthLabel, 'Knee (40 cm)');
      expect(copy.source, RoadSourceType.officialJkr);
    });
  });

  group('offline', () {
    test('a flood update is queued with its time', () async {
      Map<String, dynamic>? queued;
      final service = RoadStatusService(
        userIdReader: () => 'responder-1',
        floodUpdater: (_, _) async => throw const SocketException('offline'),
        hazardUpdateQueuer: (payload) async => queued = payload,
      );
      final outcome = await service.updateFloodStatus(
        road: const RoadStatus(
          id: _roadId,
          roadName: 'Jalan Test',
          status: 'verified',
        ),
        flood: _official,
      );

      expect(outcome, RoadReportOutcome.savedOffline);
      expect(queued!['road_id'], _roadId);
      expect(queued!['flood_update'], isTrue);
      expect(queued!['passability'], 'closed_light');
      expect(queued!['flood_updated_at'], isNotNull);
    });

    test('a new report keeps its flood fields in the queue', () async {
      Map<String, dynamic>? queued;
      final service = RoadStatusService(
        userIdReader: () => 'responder-1',
        rowInserter: (_) async => throw const SocketException('offline'),
        offlineQueuer: (payload) async => queued = payload,
      );
      await service.reportRoad(
        roadName: 'Jalan Test',
        latitude: 1.5,
        longitude: 103.6,
        flood: _official,
      );
      expect(queued!['passability'], 'closed_light');
      expect(queued!['road_category'], 'FT');
      // Trust and votes are set by the server only.
      expect(queued!.containsKey('source_type'), isFalse);
    });

    test('responders and residents may send their queued road reports', () {
      bool may(String type, SyncAccountRole role) =>
          SyncService.roleMaySend(type, role);

      expect(may('road_report', SyncAccountRole.responder), isTrue);
      expect(may('road_report', SyncAccountRole.resident), isTrue);
      expect(may('sos', SyncAccountRole.responder), isFalse);
    });
  });

  group('vehicle routes on the same trip', () {
    final avoid = [AvoidArea.fromBlockedRoad(_road(_official))];

    test(
      'a light vehicle goes around, a 4WD and a lorry pass with care',
      () async {
        final light = await _osrm().compareRoutes(_from, _to, avoid: avoid);
        expect(light.status, SafeRouteStatus.alternativeFound);
        expect(avoid.single.touches(light.safe.points), isFalse);
        expect(light.cautions, isEmpty);

        for (final vehicle in [
          VehicleProfile.highClearance,
          VehicleProfile.heavyLorry,
        ]) {
          final high = await _osrm().compareRoutes(
            _from,
            _to,
            avoid: avoid,
            vehicle: vehicle,
          );
          expect(high.status, SafeRouteStatus.originalIsSafe);
          expect(
            high.cautions.single.cautionLabel,
            '4WD Only · Knee (40 cm) · Rising',
          );
        }
      },
    );

    test('a road closed to all is avoided by a 4WD too', () async {
      final result = await _osrm().compareRoutes(
        _from,
        _to,
        avoid: [
          AvoidArea.fromBlockedRoad(
            _road(const FloodRoadInfo(passability: PassabilityTier.closedAll)),
          ),
        ],
        vehicle: VehicleProfile.highClearance,
      );
      expect(result.status, SafeRouteStatus.alternativeFound);
    });

    testWidgets('responder panel shows the caution and detour', (tester) async {
      RouteComparison? shown;
      await tester.pumpWidget(
        _app(
          SuggestedRoutePanel(
            origin: _from,
            victims: const [
              RouteVictim(id: 'v1', label: 'Family', position: _to),
            ],
            avoidAreas: avoid,
            routeService: _osrm(),
            onRouteChanged: (route) => shown = route,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(shown!.status, SafeRouteStatus.alternativeFound);
      expect(find.textContaining('4WD Only'), findsNothing);

      final chip = find.byKey(const Key('vehicle_highClearance'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(shown!.vehicle, VehicleProfile.highClearance);
      expect(shown!.status, SafeRouteStatus.originalIsSafe);
      expect(find.textContaining('4WD Only · Knee'), findsOneWidget);
      expect(
        find.textContaining('Official detour: Use Jalan B'),
        findsOneWidget,
      );
    });

    testWidgets('shelter card changes with the vehicle', (tester) async {
      await tester.pumpWidget(
        _app(
          RouteComparisonCard(
            from: _from,
            to: _to,
            avoidAreas: avoid,
            service: _osrm(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('4WD Only'), findsNothing);

      await tester.tap(find.byKey(const Key('vehicle_heavyLorry')));
      await tester.pumpAndSettle();
      expect(find.textContaining('4WD Only · Knee'), findsOneWidget);
    });
  });

  testWidgets('road details show trust, votes and save a new status', (
    tester,
  ) async {
    FloodRoadInfo? saved;
    await tester.pumpWidget(
      _app(
        RoadDetailSheet(
          road: RoadStatus.fromBlockedRoad(
            _road(
              FloodRoadInfo.fromJson({
                ..._official.toJson(),
                'needs_recheck': true,
                'water_receded_votes': 3,
              }),
            ),
          ),
          onVerify: () async {},
          onUpdateFlood: (flood) async => saved = flood,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Official JKR'), findsOneWidget);
    expect(find.byKey(const Key('road_needs_recheck')), findsOneWidget);
    expect(find.text('0 still flooded, 3 water receded'), findsOneWidget);

    // The form is already open because residents disagree.
    for (final finder in [
      find.widgetWithText(ChoiceChip, 'Passable / Receded'),
      find.widgetWithText(ChoiceChip, 'Reopened'),
      find.byKey(const Key('flood_save_button')),
    ]) {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    expect(saved!.passability, PassabilityTier.passable);
    expect(saved!.stage, FloodStage.reopened);
    // The other fields are kept.
    expect(saved!.routeNumber, 'FT 001');
  });

  group('flooded road statistics', () {
    Future<void> open(WidgetTester tester, FloodedRoadStats? stats) async {
      tester.view.physicalSize = const Size(1200, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportsScreen(analyticsService: _Analytics(stats)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('card shows the groups and average times', (tester) async {
      await open(tester, _stats);
      for (final text in [
        '2 active · 1 reopened',
        'Kluang',
        'Not recorded',
        'Federal (FT)',
        'State (J)',
        'Above waist',
        'Rising',
        'Receding',
        'Flooded to receded: 3 h 05 min',
        'Receded to reopened: 30 min',
        'Flooded to reopened: no data yet',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('empty and failed figures are different', (tester) async {
      await open(tester, const FloodedRoadStats());
      expect(find.text('No flooded roads recorded.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await open(tester, null);
      expect(find.text('No flooded roads recorded.'), findsNothing);
      expect(find.textContaining('not available right now'), findsOneWidget);
    });

    testWidgets('one tap puts the summary in the briefing', (tester) async {
      await open(tester, _stats);
      await tester.tap(find.byKey(const Key('include_roads_in_briefing')));
      await tester.pumpAndSettle();

      final draft = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .map((field) => field.controller.text)
          .join();
      expect(draft, contains('Total: 2 active, 1 reopened'));
      expect(draft, contains('Kluang 2 active / 0 reopened'));
      expect(find.text('Written by hand'), findsOneWidget);
    });

    test('a second insert replaces the first and keeps other text', () {
      final time = DateTime(2026, 12, 29, 8);
      final first = ShiftBriefingService.floodedRoadsText(_stats, time);
      final second = ShiftBriefingService.floodedRoadsText(
        const FloodedRoadStats(),
        time,
      );
      var draft = ShiftBriefingService.insertFloodedRoads('My notes', first);
      draft = ShiftBriefingService.insertFloodedRoads('$draft\nEnd', second);

      expect(draft, 'My notes\n\n$second\nEnd');
    });
  });

  testWidgets('shelter map shows the road with its trust badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        DemandInundationMap(
          areas: const [],
          onAreaSelected: (_) {},
          showTiles: false,
          loadZones: () async => FloodZoneData(
            sectors: [
              FloodSector(
                id: 's1',
                name: 'Sector 1',
                severity: FloodSeverity.values.first,
                shelterId: 'none',
                pin: const LatLng(1.5600, 103.6150),
                points: const [_from, _to, LatLng(1.5700, 103.6100)],
              ),
            ],
          ),
          loadRoads: () async => [_road(_official)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pin = find.byKey(const ValueKey('demand_road_$_roadId'));
    await tester.tap(pin);
    await tester.pumpAndSettle();
    expect(find.byType(RoadTrustBadge), findsOneWidget);
    expect(find.text('Detour: Use Jalan B'), findsOneWidget);
  });
}
