// RQF-420: tests for the safe route comparison (one blocked road).
// No real network: OSRM answers and connectivity are faked.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/shelter/deliver/widgets/route_comparison_card.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/services/osrm_route_service.dart';

// Shelter and drop-off point on a straight west-east road.
const shelter = LatLng(1.5500, 103.6000);
const dropOff = LatLng(1.5500, 103.6200);

// One blocked (flooded) road in the middle of the direct route.
const blockedPoint = LatLng(1.5500, 103.6100);

// Direct route straight through the blocked road.
const directLine = [shelter, blockedPoint, dropOff];

// Bypass that goes about 1 km north of the blocked road.
const northLine = [
  shelter,
  LatLng(1.5590, 103.6050),
  LatLng(1.5590, 103.6150),
  dropOff,
];

Map<String, dynamic> routeJson(List<LatLng> line, double m, double s) => {
  'distance': m,
  'duration': s,
  'geometry': {
    'type': 'LineString',
    'coordinates': [
      for (final p in line) [p.longitude, p.latitude],
    ],
  },
};

String okBody(List<Map<String, dynamic>> routes) =>
    jsonEncode({'code': 'Ok', 'routes': routes});

final blockedRoad = BlockedRoad(
  id: 'r1',
  roadName: 'Jalan Banjir',
  note: 'Flooded knee deep',
  latitude: blockedPoint.latitude,
  longitude: blockedPoint.longitude,
  status: 'verified',
);

/// Fake OSRM: 2 waypoints gives the direct route (no safe alternative);
/// 3 waypoints (with a via-waypoint) gives the north bypass, but only
/// when [bypassWorks] is true.
OsrmRouteService fakeService({
  bool online = true,
  bool bypassWorks = true,
  List<Uri>? calls,
}) {
  return OsrmRouteService(
    baseUrl: 'https://osrm.test',
    isOnline: () async => online,
    httpGet: (uri) async {
      calls?.add(uri);
      final waypoints = uri.pathSegments.last.split(';').length;
      if (waypoints == 2) {
        return OsrmHttpResponse(
          200,
          okBody([routeJson(directLine, 2200, 240)]),
        );
      }
      if (bypassWorks) {
        return OsrmHttpResponse(200, okBody([routeJson(northLine, 3400, 420)]));
      }
      return const OsrmHttpResponse(
        400,
        '{"code":"NoRoute","message":"Impossible route"}',
      );
    },
  );
}

void main() {
  final avoid = [AvoidArea.fromBlockedRoad(blockedRoad)];

  group('AvoidArea', () {
    test('built from a blocked road', () {
      expect(avoid.first.label, 'Jalan Banjir');
      expect(avoid.first.center, blockedPoint);
      expect(avoid.first.radiusMeters, AvoidArea.defaultRadiusMeters);
    });

    test('direct route touches the blocked road', () {
      expect(avoid.first.touches(directLine), isTrue);
      // A segment passing over the point (no vertex on it) also counts.
      expect(avoid.first.touches([shelter, dropOff]), isTrue);
    });

    test('north bypass keeps away from the blocked road', () {
      expect(avoid.first.touches(northLine), isFalse);
    });
  });

  group('OsrmRouteService.compareRoutes with one blocked road', () {
    test('finds the North Bypass with a via-waypoint', () async {
      final calls = <Uri>[];
      final result = await fakeService(calls: calls)
          .compareRoutes(shelter, dropOff, avoid: avoid);

      expect(result.status, SafeRouteStatus.alternativeFound);
      expect(result.safeLabel, 'North Bypass');
      expect(result.original.distanceLabel, '2.2 km');
      expect(result.original.etaLabel, '4 min');
      expect(result.safe.distanceLabel, '3.4 km');
      expect(result.safe.etaLabel, '7 min');
      expect(result.blockedOnOriginal.single.label, 'Jalan Banjir');
      // Original, alternatives request, then via-waypoint requests.
      expect(calls[1].queryParameters['alternatives'], 'true');
      expect(
        calls.any((u) => u.pathSegments.last.split(';').length == 3),
        isTrue,
      );
    });

    test('falls back to the normal route when avoidance fails', () async {
      final result = await fakeService(bypassWorks: false)
          .compareRoutes(shelter, dropOff, avoid: avoid);

      expect(result.status, SafeRouteStatus.fallback);
      expect(result.isFallback, isTrue);
      expect(result.safe, same(result.original));
      expect(result.safeLabel, 'Normal route (fallback)');
    });

    test('no blocked roads: original route is already safe', () async {
      final calls = <Uri>[];
      final result = await fakeService(calls: calls)
          .compareRoutes(shelter, dropOff);

      expect(result.status, SafeRouteStatus.originalIsSafe);
      expect(calls.length, 1);
    });

    test('offline: straight-line estimate and fallback', () async {
      final result = await fakeService(online: false)
          .compareRoutes(shelter, dropOff, avoid: avoid);

      expect(result.original.isEstimate, isTrue);
      expect(result.status, SafeRouteStatus.fallback);
    });

    test('network error on every call still gives a fallback', () async {
      final service = OsrmRouteService(
        baseUrl: 'https://osrm.test',
        isOnline: () async => true,
        httpGet: (uri) async => throw http.ClientException('no network'),
      );
      final result = await service.compareRoutes(
        shelter,
        dropOff,
        avoid: avoid,
      );
      expect(result.status, SafeRouteStatus.fallback);
    });

    test('existing single-route URL is unchanged (RQF-373)', () {
      final uri = fakeService().buildRouteUri(shelter, dropOff);
      expect(uri.queryParameters['alternatives'], 'false');
      expect(uri.path, '/route/v1/driving/103.6,1.55;103.62,1.55');
    });
  });

  group('RouteComparisonCard', () {
    Future<void> pumpCard(WidgetTester tester, OsrmRouteService service) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RouteComparisonCard(
                from: shelter,
                to: dropOff,
                avoidAreas: avoid,
                service: service,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('shows both routes with distance and ETA', (tester) async {
      await pumpCard(tester, fakeService());
      expect(find.byKey(const Key('route_comparison_loading')), findsOneWidget);
      await tester.pumpAndSettle();

      expect(find.text('Original route'), findsOneWidget);
      expect(find.text('2.2 km  ·  ETA 4 min'), findsOneWidget);
      expect(find.textContaining('Jalan Banjir'), findsOneWidget);
      expect(find.text('North Bypass'), findsOneWidget);
      expect(find.text('3.4 km  ·  ETA 7 min'), findsOneWidget);
      expect(find.textContaining('+1.2 km, +3 min'), findsOneWidget);
    });

    testWidgets('shows the fallback warning', (tester) async {
      await pumpCard(tester, fakeService(bypassWorks: false));
      await tester.pumpAndSettle();

      expect(find.text('Normal route (fallback)'), findsOneWidget);
      expect(find.textContaining('No safe alternative found'), findsOneWidget);
    });

    testWidgets('no demo note for a custom OSRM server', (tester) async {
      await pumpCard(tester, fakeService());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('route_comparison_demo_note')), findsNothing);
    });
  });
}
