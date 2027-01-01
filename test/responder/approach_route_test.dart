// RQF-373: tests for OsrmRouteService and ApproachRouteCard.
// No real network: OSRM answers and connectivity are faked.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/responder/requests/widgets/approach_route_card.dart';
import 'package:resqflood_app/services/osrm_route_service.dart';

// Three real locations in Johor Bahru.
const utm = LatLng(1.5590, 103.6380); // UTM Skudai
const tamanUniversiti = LatLng(1.5430, 103.6260); // Taman Universiti
const jbSentral = LatLng(1.4634, 103.7647); // JB Sentral

String okBody(List<LatLng> line, double meters, double seconds) => jsonEncode({
  'code': 'Ok',
  'routes': [
    {
      'distance': meters,
      'duration': seconds,
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          for (final p in line) [p.longitude, p.latitude],
        ],
      },
    },
  ],
});

OsrmRouteService fakeService({
  bool online = true,
  OsrmHttpResponse? response,
  Object? error,
}) {
  return OsrmRouteService(
    baseUrl: 'https://osrm.test/',
    isOnline: () async => online,
    httpGet: (uri) async {
      if (error != null) throw error;
      return response!;
    },
  );
}

void main() {
  group('OsrmRouteService', () {
    test('builds the request URL with longitude first', () {
      final uri = fakeService().buildRouteUri(utm, tamanUniversiti);
      expect(uri.host, 'osrm.test');
      expect(uri.path, '/route/v1/driving/103.638,1.559;103.626,1.543');
      expect(uri.queryParameters['geometries'], 'geojson');
      expect(uri.queryParameters['overview'], 'full');
    });

    test('parses an OSRM route answer', () {
      final route = OsrmRouteService.parseRouteResponse(
        okBody([utm, const LatLng(1.55, 103.63), tamanUniversiti], 2400, 300),
      );
      expect(route.source, RouteSource.osrm);
      expect(route.points.length, 3);
      expect(route.points.first.latitude, closeTo(1.5590, 1e-9));
      expect(route.points.first.longitude, closeTo(103.6380, 1e-9));
      expect(route.distanceLabel, '2.4 km');
      expect(route.etaLabel, '5 min');
    });

    test('NoRoute answer throws noRoute', () {
      expect(
        () => OsrmRouteService.parseRouteResponse(
          '{"code":"NoRoute","message":"Impossible route"}',
        ),
        throwsA(
          isA<OsrmRouteException>().having(
            (e) => e.reason,
            'reason',
            RouteFallbackReason.noRoute,
          ),
        ),
      );
    });

    test('bad JSON throws badResponse', () {
      expect(
        () => OsrmRouteService.parseRouteResponse('<html>'),
        throwsA(isA<OsrmRouteException>()),
      );
    });

    test('offline gives a straight-line estimate without a request', () async {
      var called = false;
      final service = OsrmRouteService(
        isOnline: () async => false,
        httpGet: (uri) async {
          called = true;
          return const OsrmHttpResponse(200, '');
        },
      );
      final route = await service.getRouteOrEstimate(utm, jbSentral);
      expect(called, isFalse);
      expect(route.isEstimate, isTrue);
      expect(route.fallbackReason, RouteFallbackReason.offline);
      expect(route.points, [utm, jbSentral]);
      // UTM to JB Sentral is about 17.6 km in a straight line.
      expect(route.distanceKm, inInclusiveRange(17, 18.5));
      // 25 km/h: about 42 minutes.
      expect(route.eta.inMinutes, inInclusiveRange(40, 45));
    });

    test('socket error falls back to straight line', () async {
      final route = await fakeService(error: http.ClientException('no network'))
          .getRouteOrEstimate(utm, tamanUniversiti);
      expect(route.isEstimate, isTrue);
      expect(route.fallbackReason, RouteFallbackReason.offline);
    });

    test('HTTP 500 falls back to straight line', () async {
      final route = await fakeService(
        response: const OsrmHttpResponse(500, 'oops'),
      ).getRouteOrEstimate(utm, tamanUniversiti);
      expect(route.isEstimate, isTrue);
      expect(route.fallbackReason, RouteFallbackReason.serverError);
    });

    test('ETA label formats hours', () {
      const route = ApproachRoute(
        points: [utm, jbSentral],
        distanceMeters: 850,
        durationSeconds: 3900,
        source: RouteSource.osrm,
      );
      expect(route.distanceLabel, '850 m');
      expect(route.etaLabel, '1 h 05 min');
    });
  });

  group('ApproachRouteCard', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      required OsrmRouteService service,
      LatLng? start,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ApproachRouteCard(
                victimPosition: tamanUniversiti,
                victimLabel: 'RQ-1001',
                positionProvider: () async => start,
                routeService: service,
                showTiles: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows OSRM distance and ETA', (tester) async {
      await pumpCard(
        tester,
        start: utm,
        service: fakeService(
          response: OsrmHttpResponse(
            200,
            okBody([utm, tamanUniversiti], 3100, 420),
          ),
        ),
      );
      expect(find.text('3.1 km'), findsOneWidget);
      expect(find.text('7 min'), findsOneWidget);
      expect(find.byKey(const Key('approach_route_osrm_note')), findsOneWidget);
      expect(find.byKey(const Key('approach_route_line')), findsOneWidget);
    });

    testWidgets('shows straight-line estimate when offline', (tester) async {
      await pumpCard(tester, start: utm, service: fakeService(online: false));
      expect(
        find.byKey(const Key('approach_route_estimate_note')),
        findsOneWidget,
      );
      expect(find.text('ETA (estimate)'), findsOneWidget);
      expect(find.textContaining('You are offline.'), findsOneWidget);
    });

    testWidgets('asks for GPS when position is missing', (tester) async {
      await pumpCard(tester, start: null, service: fakeService());
      expect(
        find.byKey(const Key('approach_route_no_position')),
        findsOneWidget,
      );
    });
  });
}
