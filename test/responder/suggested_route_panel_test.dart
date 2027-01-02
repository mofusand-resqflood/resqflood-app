// RQF-376: suggested route with one blocked road on the way.
// No network, GPS or Supabase is used.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/responder/maps/widgets/suggested_route_panel.dart';
import 'package:resqflood_app/services/osrm_route_service.dart';

const me = LatLng(1.5500, 103.6300);
const victim = LatLng(1.5500, 103.6500);
const otherVictim = LatLng(1.5700, 103.6300);
const pps = LatLng(1.5300, 103.6300);
const blocked = AvoidArea(center: LatLng(1.5500, 103.6400), label: 'Jalan A');

const victims = [
  RouteVictim(id: 'v1', label: 'P1 RQ-1: Family', position: victim),
  RouteVictim(id: 'v2', label: 'P2 RQ-2: Elderly', position: otherVictim),
];

String _body(List<LatLng> line, double metres) => jsonEncode({
  'code': 'Ok',
  'routes': [
    {
      'distance': metres,
      'duration': metres / 8,
      'geometry': {
        'coordinates': [
          for (final p in line) [p.longitude, p.latitude],
        ],
      },
    },
  ],
});

/// The direct route goes through [blocked]. A request with a via-waypoint
/// gets the bypass, unless [bypassWorks] is false.
OsrmRouteService fakeService(
  List<Uri> calls, {
  bool online = true,
  bool bypassWorks = true,
}) {
  return OsrmRouteService(
    baseUrl: 'https://osrm.test',
    isOnline: () async => online,
    httpGet: (uri) async {
      calls.add(uri);
      final points = [
        for (final pair in uri.pathSegments.last.split(';'))
          LatLng(
            double.parse(pair.split(',')[1]),
            double.parse(pair.split(',')[0]),
          ),
      ];
      final isVia = points.length > 2;
      final line = isVia && bypassWorks
          ? points
          : [points.first, points.last];
      return OsrmHttpResponse(200, _body(line, isVia ? 3100 : 2200));
    },
  );
}

Widget panel(
  OsrmRouteService service, {
  LatLng? origin = me,
  List<RouteVictim> openCases = victims,
  List<AvoidArea> avoid = const [blocked],
  ValueChanged<RouteComparison?>? onRouteChanged,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SuggestedRoutePanel(
        origin: origin,
        victims: openCases,
        ppsDestination: pps,
        ppsLabel: 'Dewan PPS',
        avoidAreas: avoid,
        routeService: service,
        onRouteChanged: onRouteChanged,
      ),
    ),
  );
}

void main() {
  testWidgets('one blocked road on the way gives a bypass', (tester) async {
    RouteComparison? shown;
    await tester.pumpWidget(
      panel(fakeService([]), onRouteChanged: (c) => shown = c),
    );
    await tester.pumpAndSettle();

    expect(shown?.status, SafeRouteStatus.alternativeFound);
    expect(blocked.touches(shown!.safe.points), isFalse);
    expect(find.textContaining('avoids 1 blocked road'), findsOneWidget);
    expect(find.text('3.1 km'), findsOneWidget);
    expect(find.text('6 min'), findsOneWidget);
  });

  testWidgets('falls back to the normal route when no bypass works', (
    tester,
  ) async {
    await tester.pumpWidget(panel(fakeService([], bypassWorks: false)));
    await tester.pumpAndSettle();

    expect(find.text('Normal route (fallback)'), findsOneWidget);
    expect(find.textContaining('Avoidance failed'), findsOneWidget);
  });

  testWidgets('offline never says the way is clear', (tester) async {
    await tester.pumpWidget(
      panel(fakeService([], online: false), avoid: const []),
    );
    await tester.pumpAndSettle();

    expect(find.text('Straight-line estimate'), findsOneWidget);
    expect(find.textContaining('NOT checked'), findsOneWidget);
    expect(find.textContaining('clear of'), findsNothing);
  });

  testWidgets('no GPS means no route from a made-up place', (tester) async {
    final calls = <Uri>[];
    await tester.pumpWidget(panel(fakeService(calls), origin: null));
    await tester.pumpAndSettle();

    expect(calls, isEmpty);
    expect(find.textContaining('Waiting for your GPS'), findsOneWidget);
  });

  testWidgets('the responder can choose another victim or the PPS', (
    tester,
  ) async {
    RouteComparison? shown;
    await tester.pumpWidget(
      panel(
        fakeService([]),
        avoid: const [],
        onRouteChanged: (c) => shown = c,
      ),
    );
    await tester.pumpAndSettle();
    expect(shown?.safe.points.last, victim);

    await tester.tap(find.byKey(const Key('routeVictimPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('P2 RQ-2: Elderly').last);
    await tester.pumpAndSettle();
    expect(shown?.safe.points.last, otherVictim);

    await tester.tap(find.text('PPS'));
    await tester.pumpAndSettle();
    expect(shown?.safe.points.last, pps);
    expect(find.text('To: Dewan PPS'), findsOneWidget);
  });

  testWidgets('small GPS moves do not ask the server again', (tester) async {
    final calls = <Uri>[];
    final service = fakeService(calls);
    await tester.pumpWidget(panel(service, avoid: const []));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));

    // About 20 m.
    await tester.pumpWidget(
      panel(service, origin: const LatLng(1.5502, 103.6300), avoid: const []),
    );
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));

    // About 550 m.
    await tester.pumpWidget(
      panel(service, origin: const LatLng(1.5550, 103.6300), avoid: const []),
    );
    await tester.pumpAndSettle();
    expect(calls, hasLength(2));
  });

  testWidgets('opening with nothing to route to does not crash', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuggestedRoutePanel(
            origin: me,
            routeService: fakeService([]),
            onRouteChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('No destination coordinates available.'), findsOneWidget);
  });
}
