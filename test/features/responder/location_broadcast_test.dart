import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:resqflood_app/features/responder/home/widgets/mission_status_buttons.dart';
import 'package:resqflood_app/features/responder/shell/profile_sheet.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';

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

void main() {
  group('RQF-363 LocationBroadcastService', () {
    test(
      'sends team_locations upsert on every status update and every 30s during active mission, then stops on Completed',
          () async {
        final upserts = <Map<String, dynamic>>[];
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
        );

        service.configureTeam(
        teamId: 'TEAM-ALPHA',
        stationId: 'STN-TEMERLOH-01',
        responderId: 'responder-uuid-1',
        );

        // 1. Transition to En Route -> immediate upsert + periodic timer starts.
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

        // 2. Wait for two periodic timer intervals while active.
        await Future<void>.delayed(const Duration(milliseconds: 130));
        expect(upserts.length, greaterThanOrEqualTo(3));

        // 3. Transition to On Scene -> immediate upsert.
        final countBeforeOnScene = upserts.length;
        await service.onMissionStatusUpdated(ResponderMissionStatus.onScene);
        expect(upserts.length, countBeforeOnScene + 1);
        expect(upserts.last['mission_status'], 'on_scene');
        expect(service.isBroadcasting, isTrue);

        // 4. Transition to Completed -> final upsert with is_broadcasting=false & timer stops.
        await service.onMissionStatusUpdated(ResponderMissionStatus.completed);
        expect(service.isBroadcasting, isFalse);
        expect(upserts.last['mission_status'], 'completed');
        expect(upserts.last['is_broadcasting'], isFalse);

        final countAtCompleted = upserts.length;
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(upserts.length, countAtCompleted);

        service.dispose();
      },
    );

    test('stops broadcasting immediately when switched Off Duty', () async {
      final upserts = <Map<String, dynamic>>[];

      final service = LocationBroadcastService(
      broadcastInterval: const Duration(milliseconds: 50),
      positionReader: () async => _fakePosition(),
      upsertWriter: (row) async {
      upserts.add(Map<String, dynamic>.from(row));
      },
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

      // Toggle Off Duty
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
        );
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

        // Tap En Route
        await tester.tap(find.text('En Route'));
        await tester.pumpAndSettle();

        expect(service.isBroadcasting, isTrue);
        expect(find.text('Live Team GPS Active (every 30s)'), findsOneWidget);
        expect(upserts.last['mission_status'], 'en_route');

        // Toggle Off Duty in ProfileSheet
        await tester.tap(find.byKey(const Key('responder_duty_switch')));
        await tester.pumpAndSettle();

        expect(service.isBroadcasting, isFalse);
        expect(find.text('GPS Broadcast Paused (Off Duty)'), findsOneWidget);
        expect(upserts.last['is_broadcasting'], isFalse);

        service.dispose();
      },
    );
  });
}
