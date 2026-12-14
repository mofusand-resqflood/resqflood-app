import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:resqflood_app/features/responder/home/widgets/mission_status_buttons.dart';
import 'package:resqflood_app/features/responder/shell/profile_sheet.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/duty_status_service.dart';

Position _fakePosition({
  double latitude = 3.4508,
  double longitude = 102.4176,
}) {
  return Position(
    longitude: longitude,
    latitude: latitude,
    timestamp: DateTime.utc(2026, 11, 30, 12, 0),
    accuracy: 8.5,
    altitude: 15.0,
    altitudeAccuracy: 2.0,
    heading: 90.0,
    headingAccuracy: 5.0,
    speed: 4.2,
    speedAccuracy: 1.0,
  );
}

class _FakeDutyStatusService extends DutyStatusService {
  _FakeDutyStatusService({bool initialStatus = true}) : _onDuty = initialStatus;

  bool _onDuty;

  @override
  Future<bool> getMyDutyStatus() async => _onDuty;

  @override
  Future<bool> setMyDutyStatus(bool onDuty) async {
    _onDuty = onDuty;
    return _onDuty;
  }
}

void main() {
  group('RQF-363 LocationBroadcastService', () {
    test('sends team_locations upsert on every status update and every 30s during active mission, then stops on Completed', () async {
      final upserts = <Map<String, dynamic>>[];
      final progressUpdates = <Map<String, dynamic>>[];
      var tick = 0;

      final service = LocationBroadcastService(
        broadcastInterval: const Duration(milliseconds: 50),
        positionReader: () async {
          tick++;
          return _fakePosition(
            latitude: 3.4500 + (tick * 0.0001),
            longitude: 102.4170 + (tick * 0.0001),
          );
        },
        upsertWriter: (row) async {
          upserts.add(Map<String, dynamic>.from(row));
        },
        requestStatusWriter: (requestId, status, note) async {
          progressUpdates.add({
            'request_id': requestId,
            'status': status,
            'note': note,
          });
        },
      );

      service.configureTeam(
        teamId: 'TEAM-ALPHA',
        stationId: 'STN-TEMERLOH-01',
        responderId: 'responder-uuid-1',
      );

      await service.onMissionStatusUpdated(
        ResponderMissionStatus.enRoute,
        requestId: 'req-999',
      );

      expect(service.isBroadcasting, isTrue);
      expect(upserts.length, 1);
      expect(upserts.last['team_id'], 'TEAM-ALPHA');
      expect(upserts.last['mission_status'], 'en_route');
      expect(upserts.last['is_broadcasting'], isTrue);
      expect(upserts.last['request_id'], 'req-999');

      await Future<void>.delayed(const Duration(milliseconds: 130));
      expect(upserts.length, greaterThanOrEqualTo(3));

      final countBeforeOnScene = upserts.length;

      await service.onMissionStatusUpdated(ResponderMissionStatus.onScene);

      expect(upserts.length, countBeforeOnScene + 1);
      expect(upserts.last['mission_status'], 'on_scene');
      expect(service.isBroadcasting, isTrue);

      await service.onMissionStatusUpdated(ResponderMissionStatus.completed);

      expect(service.isBroadcasting, isFalse);
      expect(upserts.last['mission_status'], 'completed');
      expect(upserts.last['is_broadcasting'], isFalse);

      final countAtCompleted = upserts.length;

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(upserts.length, countAtCompleted);

      expect(
        progressUpdates
            .map((row) => '${row['request_id']}:${row['status']}')
            .toList(),
        ['req-999:on_the_way', 'req-999:on_scene', 'req-999:rescued'],
      );

      expect(progressUpdates.map((row) => row['note']).toList(), [
        'Rescue team is on the way.',
        'Rescue team has arrived at the location.',
        'Rescue operation completed.',
      ]);

      service.dispose();
    });

    test('stops broadcasting immediately when switched Off Duty', () async {
      final upserts = <Map<String, dynamic>>[];

      final service = LocationBroadcastService(
        broadcastInterval: const Duration(milliseconds: 50),
        positionReader: () async => _fakePosition(),
        upsertWriter: (row) async {
          upserts.add(Map<String, dynamic>.from(row));
        },
        requestStatusWriter: (_, _, _) async {},
      );

      service.configureTeam(
        teamId: 'TEAM-BRAVO',
        stationId: 'STN-TEMERLOH-01',
        responderId: 'responder-uuid-2',
      );

      await service.onMissionStatusUpdated(
        ResponderMissionStatus.transporting,
        requestId: 'req-555',
      );

      expect(service.isBroadcasting, isTrue);

      await service.setOnDuty(false);

      expect(service.isOnDuty, isFalse);
      expect(service.isBroadcasting, isFalse);
      expect(upserts.last['is_on_duty'], isFalse);
      expect(upserts.last['is_broadcasting'], isFalse);

      final countAfterOffDuty = upserts.length;

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(upserts.length, countAfterOffDuty);

      service.dispose();
    });

    test('30-minute active mission battery drain stays within budget', () {
      final service = LocationBroadcastService();
      final report = service.estimate30MinBatteryUsage();

      expect(report.totalBroadcasts, 60);
      expect(report.estimatedBatteryDrainPercent, lessThan(3.0));
      expect(report.isWithinBudget, isTrue);

      service.dispose();
    });
  });

  group('RQF-316 responder progress updates', () {
    test('writes all four resident progress statuses and notes', () async {
      final progressUpdates = <Map<String, dynamic>>[];

      final service = LocationBroadcastService(
        broadcastInterval: const Duration(hours: 1),
        positionReader: () async => _fakePosition(),
        upsertWriter: (_) async {},
        requestStatusWriter: (requestId, status, note) async {
          expect(requestId, 'req-rqf316');

          progressUpdates.add({
            'request_id': requestId,
            'status': status,
            'note': note,
          });
        },
      );

      service.configureTeam(
        teamId: 'TEAM-RQF316',
        stationId: 'STN-01',
        responderId: 'responder-rqf316',
      );

      await service.onMissionStatusUpdated(
        ResponderMissionStatus.enRoute,
        requestId: 'req-rqf316',
      );

      await service.onMissionStatusUpdated(ResponderMissionStatus.onScene);
      await service.onMissionStatusUpdated(ResponderMissionStatus.transporting);
      await service.onMissionStatusUpdated(ResponderMissionStatus.completed);

      expect(progressUpdates.map((row) => row['status']).toList(), [
        'on_the_way',
        'on_scene',
        'transporting',
        'rescued',
      ]);

      expect(progressUpdates.map((row) => row['request_id']).toSet(), {
        'req-rqf316',
      });

      expect(progressUpdates.map((row) => row['note']).toList(), [
        'Rescue team is on the way.',
        'Rescue team has arrived at the location.',
        'Resident is being transported.',
        'Rescue operation completed.',
      ]);

      expect(service.isBroadcasting, isFalse);

      service.dispose();
    });

    test('does not write progress when no request is attached', () async {
      final requestStatuses = <String>[];

      final service = LocationBroadcastService(
        broadcastInterval: const Duration(hours: 1),
        positionReader: () async => _fakePosition(),
        upsertWriter: (_) async {},
        requestStatusWriter: (_, status, _) async {
          requestStatuses.add(status);
        },
      );

      service.configureTeam(
        teamId: 'TEAM-RQF316',
        stationId: 'STN-01',
        responderId: 'responder-rqf316',
      );

      await service.onMissionStatusUpdated(ResponderMissionStatus.enRoute);

      expect(requestStatuses, isEmpty);

      service.dispose();
    });
  });

  group('RQF-363 UI Integration', () {
    testWidgets(
      'MissionStatusButtons triggers GPS broadcast and ProfileSheet Off Duty stops it',
      (tester) async {
        final upserts = <Map<String, dynamic>>[];

        final service = LocationBroadcastService(
          broadcastInterval: const Duration(seconds: 30),
          positionReader: () async => _fakePosition(),
          upsertWriter: (row) async {
            upserts.add(Map<String, dynamic>.from(row));
          },
          requestStatusWriter: (_, _, _) async {},
        );

        final dutyStatusService = _FakeDutyStatusService(initialStatus: true);

        service.configureTeam(
          teamId: 'TEAM-CHARLIE',
          stationId: 'STN-01',
          responderId: 'responder-uuid-3',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  MissionStatusButtons(
                    broadcastService: service,
                    requestId: 'req-101',
                  ),
                  ProfileSheet(
                    broadcastService: service,
                    dutyStatusService: dutyStatusService,
                    stationId: 'STN-01',
                    memberId: 'MEM-12',
                    fullName: 'Afina Soleha',
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        await tester.tap(find.text('En Route'));
        await tester.pumpAndSettle();

        expect(service.isBroadcasting, isTrue);
        expect(find.text('Live Team GPS Active (every 30s)'), findsOneWidget);
        expect(upserts.last['mission_status'], 'en_route');

        final dutyFinder = find.byKey(const Key('responder_duty_switch'));

        var dutyLoaded = false;

        for (var attempt = 0; attempt < 50; attempt++) {
          await tester.pump(const Duration(milliseconds: 20));

          final tile = tester.widget<SwitchListTile>(dutyFinder);

          if (tile.value && tile.onChanged != null) {
            dutyLoaded = true;
            break;
          }
        }

        expect(
          dutyLoaded,
          isTrue,
          reason: 'ProfileSheet failed to load the fake On Duty status.',
        );

        final dutyTile = tester.widget<SwitchListTile>(dutyFinder);

        dutyTile.onChanged!(false);

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        expect(dutyStatusService._onDuty, isFalse);
        expect(service.isOnDuty, isFalse);
        expect(service.isBroadcasting, isFalse);
        expect(find.text('GPS Broadcast Paused (Off Duty)'), findsOneWidget);
        expect(upserts.last['is_broadcasting'], isFalse);

        service.dispose();
      },
    );
  });
}
