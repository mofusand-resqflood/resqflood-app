// RQF-322 open shelters and RQF-323 verified blocked roads (Nearby tab).
import 'package:geolocator/geolocator.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/blocked_roads_list.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/open_shelters_list.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/blocked_road_service.dart';
import 'package:resqflood_app/services/nearby_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNearby extends NearbyService {
  _FakeNearby({this.live, this.cached = const [], this.fail = false});

  final List<Shelter>? live;
  final List<Shelter> cached;
  final bool fail;

  @override
  Stream<List<Shelter>> getOpenShelters() => fail
      ? Stream<List<Shelter>>.error(StateError('offline'))
      : Stream.value(live ?? const []);

  @override
  Future<List<Shelter>> getCachedShelters() async => cached;
}

class _FakeRoads extends BlockedRoadService {
  _FakeRoads({this.roads = const [], this.fail = false});

  final List<BlockedRoad> roads;
  final bool fail;

  @override
  Stream<List<BlockedRoad>> getVerifiedRoads() => fail
      ? Stream<List<BlockedRoad>>.error(StateError('down'))
      : Stream.value(roads);
}

Shelter _shelter(
  String name,
  int capacity,
  int occupied, {
  double? distance,
  String status = 'open',
}) => Shelter(
  id: name,
  name: name,
  address: 'Address of $name',
  latitude: 3.07,
  longitude: 101.51,
  capacity: capacity,
  currentOccupancy: occupied,
  status: status,
  distance: distance,
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RQF-322 Shelter model', () {
    test('free places = capacity minus occupied', () {
      expect(_shelter('A', 200, 150).freePlaces, 50);
      expect(_shelter('B', 100, 100).freePlaces, 0);
    });

    test('reads a database row, with safe defaults', () {
      final s = Shelter.fromJson({
        'id': '1',
        'name': 'Hall',
        'latitude': 3,
        'longitude': 101,
        'capacity': 300,
        'current_occupancy': 120,
        'status': 'open',
      }, distance: 1500);
      expect(s.freePlaces, 180);
      expect(s.distance, 1500);
      expect(Shelter.fromJson({}).status, 'closed');
    });
  });

  group('RQF-322 saved shelter list', () {
    test('is sorted nearest first', () async {
      // The phone is in Shah Alam.
      final rows = [
        {
          'id': 'far',
          'name': 'Far',
          'latitude': 3.30,
          'longitude': 101.70,
          'capacity': 100,
          'current_occupancy': 10,
          'status': 'open',
        },
        {
          'id': 'near',
          'name': 'Near',
          'latitude': 3.08,
          'longitude': 101.52,
          'capacity': 100,
          'current_occupancy': 10,
          'status': 'open',
        },
        {
          'id': 'mid',
          'name': 'Mid',
          'latitude': 3.15,
          'longitude': 101.60,
          'capacity': 100,
          'current_occupancy': 10,
          'status': 'open',
        },
      ];
      SharedPreferences.setMockInitialValues({
        'cached_open_shelters': jsonEncode(rows),
      });

      final shelters = await NearbyService(
        positionReader: () async => Position(
          latitude: 3.0738,
          longitude: 101.5183,
          timestamp: DateTime(2027),
          accuracy: 5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      ).getCachedShelters();

      expect(shelters.map((s) => s.name).toList(), ['Near', 'Mid', 'Far']);
      expect(shelters.every((s) => s.distance != null), isTrue);
    });

    test('is empty when nothing is saved or the value is broken', () async {
      expect(await NearbyService().getCachedShelters(), isEmpty);
      SharedPreferences.setMockInitialValues({'cached_open_shelters': 'oops'});
      expect(await NearbyService().getCachedShelters(), isEmpty);
    });
  });

  group('RQF-322 Open Shelters list', () {
    testWidgets('shows distance, free places and occupancy', (tester) async {
      await _pump(
        tester,
        OpenSheltersList(
          nearbyService: _FakeNearby(
            live: [_shelter('Dewan A', 200, 150, distance: 1200)],
          ),
        ),
      );
      expect(find.text('Open Shelters'), findsOneWidget);
      expect(find.text('Dewan A'), findsOneWidget);
      expect(find.text('1.2 km away'), findsOneWidget);
      expect(find.text('50 free places'), findsOneWidget);
      expect(find.text('150/200'), findsOneWidget);
    });

    testWidgets('a full shelter shows 0 free places and a red bar', (
      tester,
    ) async {
      await _pump(
        tester,
        OpenSheltersList(
          nearbyService: _FakeNearby(live: [_shelter('Full hall', 100, 100)]),
        ),
      );
      expect(find.text('0 free places'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 1.0);
      expect(bar.color, Colors.red);
    });

    testWidgets('an open shelter with room shows a green bar', (tester) async {
      await _pump(
        tester,
        OpenSheltersList(
          nearbyService: _FakeNearby(live: [_shelter('Roomy', 100, 20)]),
        ),
      );
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.color, Colors.green);
    });

    testWidgets('keeps the order it is given (nearest first)', (tester) async {
      await _pump(
        tester,
        OpenSheltersList(
          nearbyService: _FakeNearby(
            live: [
              _shelter('Near', 100, 10, distance: 500),
              _shelter('Far', 100, 10, distance: 9000),
            ],
          ),
        ),
      );
      expect(
        tester.getTopLeft(find.text('Near')).dy,
        lessThan(tester.getTopLeft(find.text('Far')).dy),
      );
    });

    testWidgets('no open shelters says so', (tester) async {
      await _pump(
        tester,
        OpenSheltersList(nearbyService: _FakeNearby(live: [])),
      );
      expect(find.text('No open shelters found nearby.'), findsOneWidget);
    });

    testWidgets('offline: shows the saved list with an Offline tag', (
      tester,
    ) async {
      await _pump(
        tester,
        OpenSheltersList(
          nearbyService: _FakeNearby(
            fail: true,
            cached: [_shelter('Saved hall', 100, 40, distance: 2000)],
          ),
        ),
      );
      expect(find.text('Saved hall'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
    });

    testWidgets('offline with nothing saved says so', (tester) async {
      await _pump(
        tester,
        OpenSheltersList(nearbyService: _FakeNearby(fail: true)),
      );
      expect(find.text('No shelters available offline.'), findsOneWidget);
    });
  });

  group('RQF-323 Blocked Roads list', () {
    testWidgets('shows the road name, note and verified time', (tester) async {
      await _pump(
        tester,
        BlockedRoadsList(
          blockedRoadService: _FakeRoads(
            roads: [
              BlockedRoad(
                id: '1',
                roadName: 'Jalan Kebun',
                note: 'Flood water 1m high',
                latitude: 3.02,
                longitude: 101.47,
                status: 'verified',
                verifiedAt: DateTime.utc(2026, 12, 15, 8, 30),
              ),
            ],
          ),
        ),
      );
      expect(find.text('Blocked Roads'), findsOneWidget);
      expect(find.text('Jalan Kebun'), findsOneWidget);
      expect(find.text('Flood water 1m high'), findsOneWidget);
      expect(find.textContaining('Verified: '), findsOneWidget);
      expect(find.textContaining('(local time)'), findsOneWidget);
    });

    testWidgets('a road without a verified time says it is unavailable', (
      tester,
    ) async {
      await _pump(
        tester,
        BlockedRoadsList(
          blockedRoadService: _FakeRoads(
            roads: [
              BlockedRoad(
                id: '2',
                roadName: 'Jalan X',
                note: '',
                latitude: 0,
                longitude: 0,
                status: 'verified',
              ),
            ],
          ),
        ),
      );
      expect(find.text('Verification time unavailable'), findsOneWidget);
    });

    testWidgets('no verified roads says so', (tester) async {
      await _pump(tester, BlockedRoadsList(blockedRoadService: _FakeRoads()));
      expect(find.text('No verified blocked roads available.'), findsOneWidget);
    });

    testWidgets('an error shows a message, not a crash', (tester) async {
      await _pump(
        tester,
        BlockedRoadsList(blockedRoadService: _FakeRoads(fail: true)),
      );
      expect(
        find.textContaining('Unable to load blocked roads'),
        findsOneWidget,
      );
    });

    test('BlockedRoad reads a database row', () {
      final road = BlockedRoad.fromJson({
        'id': '9',
        'road_name': 'Jalan Y',
        'status': 'verified',
        'verified_at': '2026-12-15T08:30:00Z',
      });
      expect(road.roadName, 'Jalan Y');
      expect(road.status, 'verified');
      expect(road.verifiedAt, isNotNull);
      expect(BlockedRoad.fromJson({}).status, 'pending');
    });
  });
}
