// RQF-315: Live ETA map tests with fake team coordinates.
// No Supabase connection is used: the Realtime streams are fakes.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/live_eta_map.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/team_location_service.dart';
import 'package:resqflood_app/services/tracking_request_cache.dart';
import 'package:resqflood_app/services/tracking_service.dart';

class _NoCache implements TrackingRequestCacheStore {
  @override
  Future<SosRequest?> read(String userId) async => null;

  @override
  Future<void> write(String userId, SosRequest request) async {}

  @override
  Future<void> clear(String userId) async {}
}

const _requestId = 'req-315';

// Fake coordinates near UTM Johor Bahru.
const _residentLat = 1.5590;
const _residentLng = 103.6380;
const _teamLat = 1.5450;
const _teamLng = 103.6280;

SosRequest _request({
  String status = 'on_the_way',
  int? eta,
  bool withGps = true,
  bool cached = false,
}) {
  final request = SosRequest(
    id: _requestId,
    residentId: 'resident-1',
    emergencyType: 'Trapped by flood',
    description: '',
    location: '',
    peopleAffected: 2,
    medicalEmergency: false,
    createdAt: DateTime(2026, 12, 9, 10),
    status: status,
    lastKnownEtaMinutes: eta,
    latitude: withGps ? _residentLat : null,
    longitude: withGps ? _residentLng : null,
    lastConfirmedAt: DateTime(2026, 12, 9, 10, 30),
  );
  return cached ? request.asCached() : request;
}

Map<String, dynamic> _teamRow({
  String teamId = 'team-alpha',
  double lat = _teamLat,
  double lng = _teamLng,
  bool broadcasting = true,
  bool onDuty = true,
  String requestId = _requestId,
  String recordedAt = '2026-12-09T02:30:00Z',
}) {
  return {
    'team_id': teamId,
    'request_id': requestId,
    'latitude': lat,
    'longitude': lng,
    'is_broadcasting': broadcasting,
    'is_on_duty': onDuty,
    'recorded_at': recordedAt,
    'mission_status': 'en_route',
  };
}

TeamLocationSnapshot _team() => TeamLocationSnapshot.fromRow(_teamRow())!;

Future<void> _pumpMap(WidgetTester tester, LiveEtaMap map) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: map)),
    ),
  );
  await tester.pump();
}

void main() {
  group('TrackingService.watchTeamLocation (fake Realtime)', () {
    late StreamController<List<Map<String, dynamic>>> teamController;
    late TrackingService service;

    setUp(() {
      teamController = StreamController<List<Map<String, dynamic>>>();
      service = TrackingService.forTesting(
        cache: _NoCache(),
        requestStreamFactory: (_) => const Stream.empty(),
        userIdStreamFactory: () => const Stream.empty(),
        reconnectDelay: const Duration(hours: 1),
        teamLocationStreamFactory: (_) => teamController.stream,
      );
    });

    test('streams moving fake team coordinates live', () async {
      final updates = <TeamLocationUpdate>[];
      final sub = service.watchTeamLocation(_requestId).listen(updates.add);

      teamController.add([_teamRow()]);
      await Future<void>.delayed(Duration.zero);
      teamController.add([_teamRow(lat: 1.5500, lng: 103.6320)]);
      await Future<void>.delayed(Duration.zero);

      expect(updates, hasLength(2));
      expect(updates.every((u) => u.isLive), isTrue);
      expect(updates.first.location!.latitude, _teamLat);
      expect(updates.last.location!.latitude, 1.5500);
      expect(updates.last.location!.longitude, 103.6320);

      await sub.cancel();
    });

    test('missing team location gives null location', () async {
      final updates = <TeamLocationUpdate>[];
      final sub = service.watchTeamLocation(_requestId).listen(updates.add);

      teamController.add([]);
      await Future<void>.delayed(Duration.zero);
      teamController.add([_teamRow(broadcasting: false)]);
      await Future<void>.delayed(Duration.zero);

      expect(updates, hasLength(2));
      expect(updates.every((u) => u.location == null && u.isLive), isTrue);

      await sub.cancel();
    });

    test('keeps last-known team location when Realtime fails', () async {
      final updates = <TeamLocationUpdate>[];
      final sub = service.watchTeamLocation(_requestId).listen(updates.add);

      teamController.add([_teamRow()]);
      await Future<void>.delayed(Duration.zero);
      teamController.addError(Exception('offline'));
      await Future<void>.delayed(Duration.zero);

      expect(updates, hasLength(2));
      expect(updates.last.isLive, isFalse);
      expect(updates.last.location!.latitude, _teamLat);

      await sub.cancel();
    });
  });

  group('TrackingService helpers', () {
    test('latestTeamLocation ignores other requests and off-duty rows', () {
      final latest = TrackingService.latestTeamLocation([
        _teamRow(teamId: 'other', requestId: 'someone-else'),
        _teamRow(teamId: 'off', onDuty: false),
        _teamRow(teamId: 'old', recordedAt: '2026-12-09T02:00:00Z'),
        _teamRow(teamId: 'new', recordedAt: '2026-12-09T02:40:00Z'),
      ], requestId: _requestId);

      expect(latest!.teamId, 'new');
    });

    test('server ETA is used first', () {
      final eta = TrackingService.resolveEta(_request(eta: 12), _team());
      expect(eta.minutes, 12);
      expect(eta.isEstimate, isFalse);
    });

    test('estimates ETA from fake coordinates when server ETA is empty', () {
      // About 1.9 km apart at 20 km/h is about 6 minutes.
      final eta = TrackingService.resolveEta(_request(), _team());
      expect(eta.isEstimate, isTrue);
      expect(eta.minutes, inInclusiveRange(5, 7));
    });

    test('no ETA without server ETA and team location', () {
      final eta = TrackingService.resolveEta(_request(), null);
      expect(eta.isAvailable, isFalse);
    });
  });

  group('LiveEtaMap widget', () {
    testWidgets('shows both markers and ETA text', (tester) async {
      await _pumpMap(
        tester,
        LiveEtaMap(
          request: _request(eta: 12),
          teamLocation: _team(),
          showTiles: false,
        ),
      );

      expect(find.byKey(const ValueKey('resident-marker')), findsOneWidget);
      expect(find.byKey(const ValueKey('team-marker')), findsOneWidget);
      expect(find.text('ETA: 12 min'), findsOneWidget);
      expect(find.text('Rescue team'), findsWidgets);
    });

    testWidgets('shows estimated ETA when server ETA is empty', (tester) async {
      await _pumpMap(
        tester,
        LiveEtaMap(
          request: _request(),
          teamLocation: _team(),
          showTiles: false,
        ),
      );

      expect(find.textContaining('ETA: about'), findsOneWidget);
      expect(
        find.text('Estimated from distance. The team will confirm.'),
        findsOneWidget,
      );
    });

    testWidgets('shows last-known ETA when offline', (tester) async {
      await _pumpMap(
        tester,
        LiveEtaMap(
          request: _request(eta: 12, cached: true),
          teamLocation: _team(),
          teamIsLive: false,
          showTiles: false,
        ),
      );

      expect(find.text('Last-known ETA: 12 min'), findsOneWidget);
      expect(find.textContaining('Offline.'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    });

    testWidgets('offline after restart without GPS still shows ETA', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        LiveEtaMap(
          request: _request(eta: 8, withGps: false, cached: true),
          teamIsLive: false,
          showTiles: false,
        ),
      );

      expect(find.text('Last-known ETA: 8 min'), findsOneWidget);
      expect(find.text('Map not available'), findsOneWidget);
    });

    testWidgets('handles missing team location', (tester) async {
      await _pumpMap(tester, LiveEtaMap(request: _request(), showTiles: false));

      expect(find.byKey(const ValueKey('resident-marker')), findsOneWidget);
      expect(find.byKey(const ValueKey('team-marker')), findsNothing);
      expect(
        find.byKey(const ValueKey('team-location-missing')),
        findsOneWidget,
      );
      expect(find.text('ETA not available yet'), findsOneWidget);
    });

    testWidgets('says team is not assigned for pending requests', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        LiveEtaMap(request: _request(status: 'pending'), showTiles: false),
      );

      expect(find.byKey(const ValueKey('team-not-assigned')), findsOneWidget);
    });

    testWidgets('shows checking text while team location loads', (
      tester,
    ) async {
      await _pumpMap(
        tester,
        LiveEtaMap(request: _request(), isTeamLoading: true, showTiles: false),
      );

      expect(
        find.text('Checking for the rescue team location...'),
        findsOneWidget,
      );
    });
  });
}
