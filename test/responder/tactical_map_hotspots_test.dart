// ResQFlood | First Responder | Testing
//
// RQF-375: tactical map with SOS pins, my position and Hotspots Detected
// (3 or more open cases within 300 m). Tested with 20 fake cases.
// No Supabase, no GPS and no map tiles are used.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/responder/maps/tactical_map_screen.dart';
import 'package:resqflood_app/features/responder/maps/widgets/hotspot_layer.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/services/hotspot_service.dart';

// Base point near UTM Skudai.
const _lat = 1.5590;
const _lon = 103.6380;

/// Degrees of latitude for [metres] metres north.
double _north(double metres) => metres / 111195;

RescueCase _case(
  String id, {
  String priority = 'P3',
  String status = 'pending',
  double metresNorth = 0,
  double metresEast = 0,
  bool gps = true,
}) {
  return RescueCase(
    id: id,
    caseRef: 'RQ-$id',
    title: 'Fake case $id',
    priority: priority,
    status: status,
    // Near the equator 1 degree of longitude is also about 111 km.
    latitude: gps ? _lat + _north(metresNorth) : null,
    longitude: gps ? _lon + _north(metresEast) : null,
    isDuplicate: false,
    isOfflineSync: false,
    createdAt: DateTime(2026, 12, 21, 8),
  );
}

/// 20 fake cases:
/// - Hotspot A: 5 cases within 200 m of the base point (one is P1).
/// - Hotspot B: 3 cases 2 km east, within 250 m of each other.
/// - Pair C: only 2 open cases close together (not a hotspot), plus one
///   RESOLVED case next to them that must not count.
/// - 8 single cases, each more than 1 km from any other case.
/// - 1 open case with no GPS (cannot be pinned).
List<RescueCase> twentyFakeCases() => [
  // Hotspot A (5)
  _case('a1', priority: 'P2'),
  _case('a2', priority: 'P1', metresNorth: 120),
  _case('a3', metresNorth: -150),
  _case('a4', priority: 'P4', metresEast: 180),
  _case('a5', metresEast: -200),
  // Hotspot B (3)
  _case('b1', priority: 'P2', metresEast: 2000),
  _case('b2', metresEast: 2250),
  _case('b3', priority: 'P4', metresEast: 2000, metresNorth: 200),
  // Pair C (2 open + 1 resolved)
  _case('c1', metresNorth: 3000),
  _case('c2', priority: 'P2', metresNorth: 3100),
  _case('c3', status: 'resolved', metresNorth: 3200),
  // 8 single cases
  _case('s1', priority: 'P1', metresNorth: -2000),
  _case('s2', metresNorth: -4000),
  _case('s3', priority: 'P2', metresNorth: -6000),
  _case('s4', priority: 'P4', metresEast: -2000),
  _case('s5', metresEast: -4000),
  _case('s6', metresEast: -6000),
  _case('s7', priority: 'P2', metresNorth: 6000),
  _case('s8', metresNorth: 6000, metresEast: 4000),
  // No GPS
  _case('n1', priority: 'P1', gps: false),
];

Widget _wrap(
  List<RescueCase> cases, {
  LatLng? me,
  Stream<LatLng>? position,
  ValueChanged<RescueCase>? onOpenCase,
}) {
  return MaterialApp(
    home: TacticalMapScreen(
      showTiles: false,
      casesStream: () => Stream.value(cases),
      cachedCasesLoader: () async => const [],
      positionStream: position ?? (me == null ? null : Stream.value(me)),
      onOpenCase: onOpenCase ?? (_) {},
    ),
  );
}

void main() {
  group('RQF-375 HotspotService (3 or more cases within 300 m)', () {
    const service = HotspotService();

    test('the rule is 300 m and 3 cases', () {
      expect(HotspotService.defaultRadiusMeters, 300);
      expect(HotspotService.defaultMinCases, 3);
    });

    test('20 fake cases make exactly 2 hotspots: 5 cases and 3 cases', () {
      final cases = twentyFakeCases();
      expect(cases, hasLength(20));

      final hotspots = service.detect(cases);
      expect(hotspots, hasLength(2));

      final a = hotspots[0];
      final b = hotspots[1];
      expect(a.count, 5);
      expect(a.cases.map((c) => c.id).toSet(), {'a1', 'a2', 'a3', 'a4', 'a5'});
      expect(a.topPriority, 'P1');
      expect(a.cases.first.id, 'a2', reason: 'highest priority first');

      expect(b.count, 3);
      expect(b.cases.map((c) => c.id).toSet(), {'b1', 'b2', 'b3'});
      expect(b.topPriority, 'P2');
    });

    test('every case in a hotspot is within 300 m of its centre', () {
      for (final h in service.detect(twentyFakeCases())) {
        for (final c in h.cases) {
          final d = HotspotService.distanceMeters(
            h.center.latitude,
            h.center.longitude,
            c.latitude!,
            c.longitude!,
          );
          expect(d, lessThanOrEqualTo(300));
        }
      }
    });

    test('a case is never in two hotspots', () {
      final ids = [
        for (final h in service.detect(twentyFakeCases()))
          ...h.cases.map((c) => c.id),
      ];
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('resolved cases and cases without GPS do not count', () {
      final hotspots = service.detect(twentyFakeCases());
      final ids = [for (final h in hotspots) ...h.cases.map((c) => c.id)];
      expect(ids, isNot(contains('c3')));
      expect(ids, isNot(contains('n1')));
      // c1 + c2 are only 2 open cases, so no hotspot there.
      expect(ids, isNot(contains('c1')));
    });

    test('2 cases close together are not a hotspot', () {
      expect(
        service.detect([_case('x'), _case('y', metresNorth: 50)]),
        isEmpty,
      );
    });

    test('a case 299 m away counts, a case 310 m away does not', () {
      final inside = service.detect([
        _case('x'),
        _case('y', metresNorth: 100),
        _case('z', metresNorth: 299),
      ]);
      expect(inside, hasLength(1));
      expect(inside.first.count, 3);

      final outside = service.detect([
        _case('x'),
        _case('y', metresNorth: 100),
        _case('z', metresNorth: -310),
      ]);
      // x is the best centre (y within 100 m), z is 310 m from x and
      // 410 m from y, so only 2 cases are close: no hotspot.
      expect(outside, isEmpty);
    });

    test('same cases give the same result every time', () {
      final first = service.detect(twentyFakeCases());
      final second = service.detect(twentyFakeCases().reversed.toList());
      expect(second.map((h) => h.id).toList(), first.map((h) => h.id).toList());
    });

    test('haversine: 0.001 degrees of latitude is about 111 m', () {
      final d = HotspotService.distanceMeters(_lat, _lon, _lat + 0.001, _lon);
      expect(d, closeTo(111.2, 0.5));
    });
  });

  group('RQF-375 TacticalMapScreen with 20 fake cases', () {
    testWidgets('shows a pin for every open case with GPS', (tester) async {
      await tester.pumpWidget(_wrap(twentyFakeCases()));
      await tester.pump();

      // 20 cases - 1 resolved - 1 without GPS = 18 pins.
      expect(
        find.byKey(const ValueKey('tactical-case-pin-a2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tactical-case-pin-s8')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tactical-case-pin-c3')), findsNothing);
      expect(find.byKey(const ValueKey('tactical-case-pin-n1')), findsNothing);
      expect(find.text('18 open case(s)'), findsOneWidget);
      expect(find.byKey(const Key('tactical_no_gps_note')), findsOneWidget);
    });

    testWidgets('pins are coloured by priority', (tester) async {
      await tester.pumpWidget(_wrap(twentyFakeCases()));
      await tester.pump();

      Color pinColor(String id) => tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(ValueKey('tactical-case-pin-$id')),
              matching: find.byType(Icon),
            ),
          )
          .color!;

      expect(pinColor('a2'), Colors.red); // P1
      expect(pinColor('a1'), Colors.orange); // P2
      expect(pinColor('a3'), Colors.blue); // P3
      expect(pinColor('a4'), Colors.grey); // P4
    });

    testWidgets('shows my live position', (tester) async {
      final position = StreamController<LatLng>();
      await tester.pumpWidget(
        _wrap(twentyFakeCases(), position: position.stream),
      );
      await tester.pump();
      expect(find.byKey(const Key('my_position_marker')), findsNothing);

      position.add(const LatLng(_lat, _lon));
      await tester.pump();
      expect(find.byKey(const Key('my_position_marker')), findsOneWidget);

      await position.close();
    });

    testWidgets('shows a note when the GPS cannot be used', (tester) async {
      await tester.pumpWidget(
        _wrap(twentyFakeCases(), position: Stream.error(Exception('no gps'))),
      );
      await tester.pump();
      expect(find.byKey(const Key('tactical_location_note')), findsOneWidget);
      expect(find.byKey(const Key('my_position_marker')), findsNothing);
    });

    testWidgets('Hotspots Detected layer shows 2 hotspots with counts', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(twentyFakeCases()));
      await tester.pump();

      expect(find.text('Hotspots Detected (2)'), findsOneWidget);
      expect(find.byType(HotspotLayer), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('hotspot-count-hotspot-a2')),
            )
            .data,
        '5',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('hotspot-count-hotspot-b1')),
            )
            .data,
        '3',
      );
    });

    testWidgets('the hotspot layer can be switched off and on', (tester) async {
      await tester.pumpWidget(_wrap(twentyFakeCases()));
      await tester.pump();

      await tester.tap(find.byKey(const Key('hotspot_toggle')));
      await tester.pump();
      expect(find.byType(HotspotLayer), findsNothing);
      // Case pins stay.
      expect(
        find.byKey(const ValueKey('tactical-case-pin-a2')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('hotspot_toggle')));
      await tester.pump();
      expect(find.byType(HotspotLayer), findsOneWidget);
    });

    testWidgets('tapping a pin opens Case Details for that case', (
      tester,
    ) async {
      RescueCase? opened;
      await tester.pumpWidget(
        _wrap(twentyFakeCases(), onOpenCase: (c) => opened = c),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey('tactical-case-pin-s1')),
        warnIfMissed: false,
      );
      await tester.pump();

      expect(opened?.id, 's1');
    });

    testWidgets('no hotspots when there are fewer than 3 close cases', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap([_case('x'), _case('y', metresNorth: 50)]));
      await tester.pump();

      expect(find.text('Hotspots Detected (0)'), findsOneWidget);
      expect(find.byKey(const Key('hotspot_layer')), findsNothing);
    });

    testWidgets('uses saved cases when live cases cannot load', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TacticalMapScreen(
            showTiles: false,
            casesStream: () => Stream.error(Exception('offline')),
            cachedCasesLoader: () async => twentyFakeCases(),
            positionStream: const Stream.empty(),
            onOpenCase: (_) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const Key('tactical_saved_cases_note')),
        findsOneWidget,
      );
      expect(find.text('Hotspots Detected (2)'), findsOneWidget);
    });
  });
}
