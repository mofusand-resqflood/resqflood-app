// RQF-446: one-tap tactical alerts (buttons, send, offline queue, feed).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/widgets/current_mission_card.dart';
import 'package:resqflood_app/models/live_alert.dart';
import 'package:resqflood_app/services/live_alerts_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/location_service.dart';
import 'package:resqflood_app/services/mission_service.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoMission extends MissionService {
  @override
  Future<CurrentMission?> fetchCurrentMission({String? requestId}) async =>
      null;
}

final _tapTime = DateTime.utc(2026, 12, 28, 9);

ResidentLocation _gps({bool lastKnown = false}) => ResidentLocation(
  latitude: 3.0738,
  longitude: 101.5183,
  accuracyMeters: 5,
  capturedAt: _tapTime,
  isLastKnown: lastKnown,
);

/// The row another phone in the station receives. The database adds the team.
Map<String, dynamic> _received(Map<String, dynamic> sent) => {
  ...sent,
  'id': 'a1',
  'team_id': 'team-uuid',
  'team_name': 'Alpha',
  'member_name': 'Lead Ravi',
  'created_at': _tapTime.toIso8601String(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  final sent = <Map<String, dynamic>>[];
  final queued = <Map<String, dynamic>>[];

  TacticalAlertSender sender({
    bool online = true,
    Object? insertError,
    bool gps = true,
  }) => TacticalAlertSender(
    insert: (row) async {
      if (insertError != null) throw insertError;
      sent.add(row);
    },
    queue: (row) async => queued.add(row),
    isOnline: () async => online,
    readLocation: () async => gps ? _gps() : throw Exception('GPS off'),
    now: () => _tapTime,
  );

  setUp(() {
    sent.clear();
    queued.clear();
  });

  group('RQF-446 TacticalAlertSender', () {
    test('online: sends the preset type, GPS and tap time', () async {
      final result = await sender().send(TacticalAlertPreset.needSecondBoat);

      expect(result.queued, isFalse);
      expect(result.hasLocation, isTrue);
      expect(queued, isEmpty);
      expect(sent.single['alert_type'], 'need_second_boat');
      expect(sent.single['latitude'], 3.0738);
      expect(sent.single['longitude'], 101.5183);
      expect(sent.single['tapped_at'], _tapTime.toIso8601String());
    });

    test('offline or weak signal: queued, not lost', () async {
      final offline = await sender(online: false)
          .send(TacticalAlertPreset.roadCutOff);
      final weak = await sender(insertError: Exception('timeout'))
          .send(TacticalAlertPreset.lzClear);

      expect(offline.queued, isTrue);
      expect(weak.queued, isTrue);
      expect(sent, isEmpty);
      expect(queued.map((r) => r['alert_type']), ['road_cut_off', 'lz_clear']);
    });

    test('refused by the server: reported, not queued', () async {
      await expectLater(
        sender(insertError: const TacticalAlertException('No station'))
            .send(TacticalAlertPreset.lzClear),
        throwsA(isA<TacticalAlertException>()),
      );
      expect(queued, isEmpty);
    });

    test('no GPS: still sent, without a location', () async {
      final result = await sender(gps: false).send(TacticalAlertPreset.lzClear);

      expect(result.hasLocation, isFalse);
      expect(sent.single['latitude'], isNull);
    });

    test('slow GPS: the last point is sent, marked last known', () async {
      Future<ResidentLocation?> read(
        Future<ResidentLocation?> Function() gps, {
        Duration later = Duration.zero,
      }) => TacticalAlertSender.readWithFallback(
        gps,
        timeout: const Duration(milliseconds: 10),
        now: _tapTime.add(later),
      );
      Future<ResidentLocation?> slow() => Completer<ResidentLocation?>().future;

      expect((await read(() async => _gps()))?.isLastKnown, isFalse);

      final fallback = await read(slow);
      expect(fallback?.latitude, 3.0738);
      expect(fallback?.isLastKnown, isTrue);

      // Too old to be useful.
      expect(await read(slow, later: const Duration(hours: 1)), isNull);
    });

    test('only errors that can never succeed are permanent', () {
      for (final code in ['42501', 'P0001', '42P01', 'PGRST205', '23514']) {
        expect(TacticalAlertSender.isPermanentError(code), isTrue);
      }
      // Expired login, server down: try again.
      for (final code in ['PGRST301', 'PGRST303', 'PGRST000', '503', '']) {
        expect(TacticalAlertSender.isPermanentError(code), isFalse);
      }
    });
  });

  group('RQF-446 offline queue', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocalDatabase.instance.setTestDatabase(
        await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
      );
    });
    tearDown(LocalDatabase.instance.closeForTesting);

    test('is saved as a responder item with the same client_id', () async {
      await sender(online: false).send(TacticalAlertPreset.roadCutOff);
      final row = queued.single;

      final item = await OfflineQueueService.instance.queueTacticalAlert(row);
      final pending = await OfflineQueueService.instance
          .pendingResponderItems();

      expect(item.requestType, LocalDatabase.requestTypeTacticalAlert);
      expect(item.clientId, row['client_id']);
      expect(pending.single.decodedPayload['client_id'], row['client_id']);
      expect(pending.single.decodedPayload['alert_type'], 'road_cut_off');
      expect(pending.single.decodedPayload['latitude'], 3.0738);
    });
  });

  group('RQF-446 station feed', () {
    test('shows type, team, sender and GPS', () {
      final alert = LiveAlert.fromTacticalAlert(
        _received({
          'alert_type': 'medical_escort_needed',
          'latitude': 3.0738,
          'longitude': 101.5183,
          'location_is_last_known': true,
          'tapped_at': _tapTime.toIso8601String(),
        }),
      );

      expect(alert?.type, LiveAlertType.tactical);
      expect(alert?.title, 'Medical Escort Needed');
      expect(
        alert?.message,
        'Alpha · Lead Ravi · GPS 3.07380, 101.51830 (last known)',
      );
      expect(alert?.timestamp, _tapTime);
      expect(LiveAlert.fromTacticalAlert({'id': 'x'}), isNull);
    });

    test('a second phone receives the alert in Live Alerts', () async {
      await sender().send(TacticalAlertPreset.needSecondBoat);

      final alerts = await LiveAlertsService(
        caseUpdates: Stream.value(const []),
        roadReports: Stream.value(const []),
        panicAlerts: Stream.value(const []),
        urgentNeeds: Stream.value(const []),
        queuedItems: Stream.value(const []),
        tacticalAlerts: Stream.value([_received(sent.single)]),
        now: () => _tapTime,
      ).watch().firstWhere((list) => list.isNotEmpty);

      expect(alerts.single.title, 'Need 2nd Boat');
    });

    test('the feed still works when the table is missing', () async {
      final alerts = LiveAlertsService(
        caseUpdates: Stream.value(const []),
        roadReports: Stream.value(const []),
        panicAlerts: Stream.value(const []),
        urgentNeeds: Stream.value(const []),
        queuedItems: Stream.value(const []),
        tacticalAlerts: Stream.error(Exception('no table')),
      ).watch();
      expect(await alerts.first, isEmpty);
    });
  });

  group('RQF-446 buttons on the mission card', () {
    Future<void> pumpCard(
      WidgetTester tester,
      TacticalAlertSender tacticalSender, {
      double textScale = 1,
    }) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final broadcast = LocationBroadcastService();
      addTearDown(broadcast.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 900),
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: CurrentMissionCard(
                  broadcastService: broadcast,
                  missionService: _NoMission(),
                  tacticalAlertSender: tacticalSender,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('four large buttons, one tap sends, no dialog', (tester) async {
      await pumpCard(tester, sender());

      for (final preset in TacticalAlertPreset.values) {
        final button = find.byKey(Key('tactical_${preset.value}'));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(80));
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          find.text('"${preset.label}" sent to your station.'),
          findsOneWidget,
        );
      }
      expect(sent.map((r) => r['alert_type']), [
        'need_second_boat',
        'road_cut_off',
        'medical_escort_needed',
        'lz_clear',
      ]);
    });

    testWidgets('fast repeated taps send once', (tester) async {
      final gps = Completer<ResidentLocation?>();
      await pumpCard(
        tester,
        TacticalAlertSender(
          insert: (row) async => sent.add(row),
          queue: (row) async => queued.add(row),
          isOnline: () async => true,
          readLocation: () => gps.future,
        ),
      );
      final button = find.byKey(const Key('tactical_lz_clear'));
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Sending...'), findsOneWidget);
      await tester.tap(button);

      gps.complete(_gps());
      await tester.pumpAndSettle();
      expect(sent, hasLength(1));
    });

    testWidgets('tells the responder when the alert is queued', (tester) async {
      await pumpCard(tester, sender(online: false), textScale: 2);
      final button = find.byKey(const Key('tactical_road_cut_off'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('is saved and will be sent'), findsOneWidget);
    });

    testWidgets('shows the radio fallback when the server refuses', (
      tester,
    ) async {
      await pumpCard(
        tester,
        sender(insertError: const TacticalAlertException('No station')),
      );
      await tester.tap(find.byKey(const Key('tactical_lz_clear')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Use your radio. (No station)'), findsOne);

      // The same for a queued alert that is refused after reconnect.
      final conflict = SyncService.instance.lastConflict;
      addTearDown(() => conflict.value = null);
      conflict.value = '${TacticalAlertSender.refusedPrefix} No station';
      await tester.pump();
      expect(find.byKey(const Key('tactical_refused')), findsOneWidget);
    });
  });
}
