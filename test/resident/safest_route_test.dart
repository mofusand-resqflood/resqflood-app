// RQF-325: tests for the safest route to a shelter (blocked road on the
// way, straight-line fallback when offline, Google Maps link, and the card).
// No real network: OSRM answers, connectivity and Supabase are all faked.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/safest_route_card.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/blocked_road_service.dart';
import 'package:resqflood_app/services/nearby_service.dart';
import 'package:resqflood_app/services/osrm_route_service.dart';
import 'package:resqflood_app/services/route_service.dart';

const origin = LatLng(1.5500, 103.6000);
const shelterPoint = LatLng(1.5500, 103.6200);
const blockedPoint = LatLng(1.5500, 103.6100);

// Direct road goes straight through the blocked road.
const directLine = [origin, blockedPoint, shelterPoint];

// Bypass about 1 km north of the blocked road.
const northLine = [
  origin,
  LatLng(1.5590, 103.6050),
  LatLng(1.5590, 103.6150),
  shelterPoint,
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

final shelter = Shelter(
  id: 's1',
  name: 'SK Taman Banjir',
  address: 'Jalan Utama',
  latitude: shelterPoint.latitude,
  longitude: shelterPoint.longitude,
  capacity: 100,
  currentOccupancy: 10,
  status: 'open',
);

final blockedRoad = BlockedRoad(
  id: 'r1',
  roadName: 'Jalan Banjir',
  note: 'Flooded',
  latitude: blockedPoint.latitude,
  longitude: blockedPoint.longitude,
  status: 'verified',
);

/// Fake OSRM: 2 waypoints give the direct route; 3 waypoints (a via-waypoint
/// beside the blocked road) give the north bypass.
OsrmRouteService fakeOsrm({bool online = true, bool bypassWorks = true}) {
  return OsrmRouteService(
    baseUrl: 'https://osrm.test',
    isOnline: () async => online,
    httpGet: (uri) async {
      final waypoints = uri.pathSegments.last.split(';').length;
      if (waypoints == 2) {
        return OsrmHttpResponse(
          200,
          okBody([routeJson(directLine, 2000, 240)]),
        );
      }
      if (!bypassWorks) {
        return const OsrmHttpResponse(400, '{"code":"NoRoute"}');
      }
      return OsrmHttpResponse(200, okBody([routeJson(northLine, 3400, 420)]));
    },
  );
}

class FakeNearbyService implements NearbyService {
  FakeNearbyService(this.shelters);
  final List<Shelter> shelters;

  @override
  Stream<List<Shelter>> getOpenShelters() => Stream.value(shelters);

  @override
  Future<List<Shelter>> getCachedShelters() async => shelters;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeBlockedRoadService implements BlockedRoadService {
  FakeBlockedRoadService(this.roads);
  final List<BlockedRoad> roads;

  @override
  Stream<List<BlockedRoad>> getVerifiedRoads() => Stream.value(roads);
}

void main() {
  group('RouteService.getSafestRoute', () {
    test('goes around a blocked road on the way', () async {
      final result = await RouteService(osrm: fakeOsrm()).getSafestRoute(
        origin: origin,
        destination: shelter,
        blockedRoads: [blockedRoad],
      );

      expect(result.isOfflineFallback, isFalse);
      expect(result.hasNearbyBlockedRoad, isFalse);
      expect(result.points, northLine);
      expect(result.distanceMeters, 3400);
      expect(result.avoidedBlockedRoads.map((r) => r.id), ['r1']);
    });

    test('keeps the direct route when no road is blocked', () async {
      final result = await RouteService(osrm: fakeOsrm())
          .getSafestRoute(origin: origin, destination: shelter);

      expect(result.points, directLine);
      expect(result.hasNearbyBlockedRoad, isFalse);
      expect(result.avoidedBlockedRoads, isEmpty);
    });

    test('warns when no clear detour exists', () async {
      final result = await RouteService(osrm: fakeOsrm(bypassWorks: false))
          .getSafestRoute(
            origin: origin,
            destination: shelter,
            blockedRoads: [blockedRoad],
          );

      expect(result.isOfflineFallback, isFalse);
      expect(result.points, directLine);
      expect(result.hasNearbyBlockedRoad, isTrue);
      expect(result.avoidedBlockedRoads.map((r) => r.id), ['r1']);
    });

    test('shows a straight-line distance when offline', () async {
      final result = await RouteService(osrm: fakeOsrm(online: false))
          .getSafestRoute(
            origin: origin,
            destination: shelter,
            blockedRoads: [blockedRoad],
          );

      expect(result.isOfflineFallback, isTrue);
      expect(result.points, [origin, shelterPoint]);
      expect(result.durationSeconds, isNull);
      expect(result.durationLabel, 'ETA unavailable offline');
      // 0.02 degrees of longitude at this latitude is about 2.2 km.
      expect(result.distanceMeters, closeTo(2225, 60));
      // The straight line crosses the blocked road, so it is flagged.
      expect(result.hasNearbyBlockedRoad, isTrue);
    });
  });

  group('Google Maps navigation', () {
    test('builds a driving directions link to the shelter', () {
      final uri = RouteService(osrm: fakeOsrm()).googleMapsUri(shelter);
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters['api'], '1');
      expect(uri.queryParameters['destination'], '1.55,103.62');
      expect(uri.queryParameters['travelmode'], 'driving');
    });

    test('opens the link outside the app', () async {
      Uri? opened;
      final service = RouteService(
        osrm: fakeOsrm(),
        launcher: (uri) async {
          opened = uri;
          return true;
        },
      );
      expect(await service.openInGoogleMaps(shelter), isTrue);
      expect(opened, service.googleMapsUri(shelter));
    });

    test('returns false when Google Maps cannot open', () async {
      final service = RouteService(
        osrm: fakeOsrm(),
        launcher: (uri) async => throw Exception('no app'),
      );
      expect(await service.openInGoogleMaps(shelter), isFalse);
    });
  });

  group('SafestRouteCard', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      bool online = true,
      List<BlockedRoad> roads = const [],
      Future<bool> Function(Uri)? launcher,
    }) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SafestRouteCard(
                  routeService: RouteService(
                    osrm: fakeOsrm(online: online),
                    launcher: launcher,
                  ),
                  nearbyService: FakeNearbyService([shelter]),
                  blockedRoadService: FakeBlockedRoadService(roads),
                  initialOrigin: origin,
                ),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
    }

    testWidgets('shows the route around a blocked road', (tester) async {
      await pumpCard(tester, roads: [blockedRoad]);

      expect(find.text('Safest Evacuation Route'), findsOneWidget);
      expect(find.text('To: SK Taman Banjir'), findsOneWidget);
      expect(find.textContaining('Avoiding blocked road'), findsOneWidget);
      expect(find.textContaining('Jalan Banjir'), findsOneWidget);
      expect(find.text('Open in Google Maps'), findsOneWidget);
    });

    testWidgets('shows the straight-line fallback when offline', (
      tester,
    ) async {
      await pumpCard(tester, online: false);

      expect(find.textContaining('Offline fallback'), findsOneWidget);
      expect(find.text('ETA unavailable offline'), findsNothing);
      expect(find.textContaining('ETA unavailable offline'), findsOneWidget);
    });

    testWidgets('opens Google Maps from the button', (tester) async {
      Uri? opened;
      await pumpCard(
        tester,
        launcher: (uri) async {
          opened = uri;
          return true;
        },
      );

      await tester.tap(find.text('Open in Google Maps'));
      await tester.pump();

      expect(opened?.queryParameters['destination'], '1.55,103.62');
    });
  });
}
