// ResQFlood | First Responder | Testing
//
// RQF-362: mission status order, timestamps, case_updates rows,
// resident tracking mapping and the confirm step before Completed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:resqflood_app/features/responder/home/widgets/current_mission_card.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/mission_service.dart';

/// In-memory copy of `requests` + `case_updates` for one mission.
class FakeMissionBackend implements MissionStatusBackend {
  FakeMissionBackend({this.status = 'assigned', this.failHistory = false});

  static const requestId = '3f2a9c1d-0000-4000-8000-000000000001';

  String status;
  bool failHistory;
  int _clock = 0;
  final List<Map<String, dynamic>> caseUpdates = [];

  DateTime _now() =>
      DateTime.utc(2026, 12, 7, 9, 0).add(Duration(minutes: _clock++));

  @override
  Future<Map<String, dynamic>?> fetchCurrentMission({String? requestId}) async {
    if (!MissionStatusFlow.openStatuses.contains(status)) return null;
    return {
      'id': FakeMissionBackend.requestId,
      'status': status,
      'latitude': 3.07380,
      'longitude': 101.51830,
      'last_known_eta_minutes': 12,
      'updated_at': '2026-12-07T08:55:00Z',
    };
  }

  @override
  Future<String?> fetchStatus(String requestId) async =>
      requestId == FakeMissionBackend.requestId ? status : null;

  @override
  Future<Map<String, dynamic>?> updateRequestStatus({
    required String requestId,
    required String toStatus,
    required Set<String> fromStatuses,
  }) async {
    if (requestId != FakeMissionBackend.requestId) return null;
    if (!fromStatuses.contains(status)) return null;
    status = toStatus;
    return {
      'id': requestId,
      'status': status,
      'updated_at': _now().toIso8601String(),
    };
  }

  @override
  Future<Map<String, dynamic>> insertCaseUpdate({
    required String requestId,
    required String status,
    required String note,
  }) async {
    if (failHistory) throw Exception('insert failed');
    final row = {
      'id': 'cu-${caseUpdates.length + 1}',
      'request_id': requestId,
      'status': status,
      'note': note,
      'created_at': _now().toIso8601String(),
    };
    caseUpdates.add(row);
    return row;
  }
}

Position _position() => Position(
  longitude: 101.5183,
  latitude: 3.0738,
  timestamp: DateTime.utc(2026, 12, 7, 9),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

LocationBroadcastService _broadcast(List<Map<String, dynamic>> upserts) {
  final service = LocationBroadcastService(
    positionReader: () async => _position(),
    upsertWriter: (row) async => upserts.add(Map.of(row)),
  );
  service.configureTeam(
    teamId: 'TEAM-ALPHA',
    stationId: 'STN-01',
    responderId: 'responder-1',
  );
  return service;
}

void main() {
  const id = FakeMissionBackend.requestId;

  group('RQF-362 MissionStatusFlow', () {
    test('only the next step in order is allowed', () {
      expect(MissionStatusFlow.nextStep('assigned'), MissionStep.enRoute);
      expect(MissionStatusFlow.nextStep('on_the_way'), MissionStep.onScene);
      expect(MissionStatusFlow.nextStep('on_scene'), MissionStep.transporting);
      expect(MissionStatusFlow.nextStep('transporting'), MissionStep.completed);
      expect(MissionStatusFlow.nextStep('rescued'), isNull);
      expect(MissionStatusFlow.nextStep('cancelled'), isNull);

      expect(
        MissionStatusFlow.canMoveTo('assigned', MissionStep.onScene),
        isFalse,
      );
      expect(
        MissionStatusFlow.canMoveTo('on_the_way', MissionStep.completed),
        isFalse,
      );
      expect(
        MissionStatusFlow.canMoveTo('on_scene', MissionStep.enRoute),
        isFalse,
      );
    });

    test('statuses map to the resident tracking steps', () {
      for (final step in MissionStep.values) {
        final residentView = SosRequest(
          emergencyType: 'Flood',
          description: '',
          location: '',
          peopleAffected: 1,
          medicalEmergency: false,
          createdAt: DateTime.utc(2026, 12, 7),
          status: step.requestStatus,
        );
        expect(
          residentView.statusLabel,
          step.residentStepLabel,
          reason: '${step.label} must match the resident screen',
        );
      }
      expect(MissionStep.transporting.label, 'Transporting to PPS');
    });
  });

  group('RQF-362 MissionService.updateStatus', () {
    test('full chain writes timestamped case_updates rows in order', () async {
      final backend = FakeMissionBackend();
      final service = MissionService(backend: backend);
      final times = <DateTime>[];

      for (final step in MissionStep.values) {
        final update = await service.updateStatus(requestId: id, step: step);
        expect(update.historySaved, isTrue);
        expect(backend.status, step.requestStatus);
        times.add(update.timestamp);
      }

      expect(backend.status, 'rescued');
      expect(backend.caseUpdates.map((row) => row['status']).toList(), [
        'on_the_way',
        'on_scene',
        'transporting',
        'rescued',
      ]);
      for (var i = 1; i < times.length; i++) {
        expect(times[i].isAfter(times[i - 1]), isTrue);
      }
      expect(
        backend.caseUpdates.every((row) => row['request_id'] == id),
        isTrue,
      );
    });

    test('skipping a step is rejected and nothing is written', () async {
      final backend = FakeMissionBackend();
      final service = MissionService(backend: backend);

      await expectLater(
        service.updateStatus(requestId: id, step: MissionStep.onScene),
        throwsA(isA<MissionStatusOrderException>()),
      );
      await expectLater(
        service.updateStatus(requestId: id, step: MissionStep.completed),
        throwsA(isA<MissionStatusOrderException>()),
      );
      expect(backend.status, 'assigned');
      expect(backend.caseUpdates, isEmpty);
    });

    test('no updates after Completed', () async {
      final backend = FakeMissionBackend(status: 'rescued');
      final service = MissionService(backend: backend);

      await expectLater(
        service.updateStatus(requestId: id, step: MissionStep.enRoute),
        throwsA(isA<MissionStatusOrderException>()),
      );
      expect(backend.caseUpdates, isEmpty);
    });

    test('status still saves if the history row fails', () async {
      final backend = FakeMissionBackend(failHistory: true);
      final update = await MissionService(backend: backend)
          .updateStatus(requestId: id, step: MissionStep.enRoute);

      expect(backend.status, 'on_the_way');
      expect(update.historySaved, isFalse);
    });
  });

  group('RQF-362 CurrentMissionCard', () {
    Future<(FakeMissionBackend, List<Map<String, dynamic>>)> pumpCard(
      WidgetTester tester,
    ) async {
      final backend = FakeMissionBackend();
      final upserts = <Map<String, dynamic>>[];
      final broadcast = _broadcast(upserts);
      addTearDown(broadcast.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CurrentMissionCard(
                broadcastService: broadcast,
                missionService: MissionService(backend: backend),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (backend, upserts);
    }

    Future<void> tapStep(WidgetTester tester, MissionStep step) async {
      final finder = find.byKey(Key('mission_step_${step.name}'));
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('shows case ID, address and ETA', (tester) async {
      await pumpCard(tester);

      expect(find.text('#3F2A9C1D'), findsOneWidget);
      expect(find.text('GPS 3.07380, 101.51830'), findsOneWidget);
      expect(find.text('About 12 min'), findsOneWidget);
      expect(find.text('Response team assigned'), findsOneWidget);
    });

    testWidgets('buttons work in order only, with confirm before Completed', (
      tester,
    ) async {
      final (backend, upserts) = await pumpCard(tester);

      // Out of order: tapping On Scene first does nothing.
      await tapStep(tester, MissionStep.onScene);
      expect(backend.status, 'assigned');

      await tapStep(tester, MissionStep.enRoute);
      expect(backend.status, 'on_the_way');
      expect(find.text('Team on the way'), findsOneWidget);
      expect(upserts.last['mission_status'], 'en_route');

      await tapStep(tester, MissionStep.onScene);
      await tapStep(tester, MissionStep.transporting);
      expect(backend.status, 'transporting');

      // Completed asks first; Cancel keeps the mission open.
      await tapStep(tester, MissionStep.completed);
      expect(find.text('Complete this mission?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('mission_complete_cancel')));
      await tester.pumpAndSettle();
      expect(backend.status, 'transporting');

      await tapStep(tester, MissionStep.completed);
      await tester.tap(find.byKey(const Key('mission_complete_confirm')));
      await tester.pumpAndSettle();

      expect(backend.status, 'rescued');
      expect(find.text('Rescue completed'), findsOneWidget);
      expect(backend.caseUpdates, hasLength(4));
      expect(upserts.last['mission_status'], 'completed');
      // Each saved step shows its time, e.g. "En Route · 17:00".
      expect(find.textContaining('En Route · '), findsOneWidget);
      expect(find.textContaining('Completed · '), findsOneWidget);
    });
  });
}
