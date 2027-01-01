// RQF-385: First responder offline cache and sync.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/connectivity_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeConnectivity implements ConnectivityService {
  FakeConnectivity({this.connected = false});

  bool connected;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  void setConnected(bool value) {
    connected = value;
    _controller.add(value);
  }

  @override
  Future<bool> checkConnection() async => connected;

  @override
  Stream<bool> get connectionStream async* {
    yield connected;
    yield* _controller.stream.distinct();
  }

  Future<void> close() => _controller.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  final localDb = LocalDatabase.instance;
  final queue = OfflineQueueService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await localDb.setTestDatabase(db);
  });

  tearDown(() async {
    await localDb.closeForTesting();
  });

  group('ResponderStatusRule (status can only move forward)', () {
    test('allows only forward moves', () {
      expect(ResponderStatusRule.isForward('assigned', 'on_the_way'), isTrue);
      expect(ResponderStatusRule.isForward('on_the_way', 'on_scene'), isTrue);
      expect(ResponderStatusRule.isForward('on_scene', 'on_the_way'), isFalse);
      expect(ResponderStatusRule.isForward('on_scene', 'on_scene'), isFalse);
      expect(ResponderStatusRule.isForward('rescued', 'transporting'), isFalse);
      expect(ResponderStatusRule.isForward('cancelled', 'on_scene'), isFalse);
      expect(ResponderStatusRule.isForward('assigned', 'closed'), isFalse);
    });

    test('later() keeps the latest status', () {
      expect(ResponderStatusRule.later('on_scene', 'on_the_way'), 'on_scene');
      expect(ResponderStatusRule.later(null, 'on_scene'), 'on_scene');
      expect(ResponderStatusRule.later('transporting', 'x'), 'transporting');
    });
  });

  group('Responder offline queue', () {
    test('queues 3 status updates in order and blocks backward ones', () async {
      final t = DateTime.utc(2026, 12, 12, 9);

      await queue.queueMissionStatus(
        requestId: 'case-1',
        toStatus: 'on_the_way',
        tappedAt: t,
      );
      await queue.queueMissionStatus(
        requestId: 'case-1',
        toStatus: 'on_scene',
        tappedAt: t.add(const Duration(minutes: 1)),
      );
      await queue.queueMissionStatus(
        requestId: 'case-1',
        toStatus: 'transporting',
        tappedAt: t.add(const Duration(minutes: 2)),
      );

      // Backward / repeated taps do not add new items.
      await queue.queueMissionStatus(requestId: 'case-1', toStatus: 'on_scene');

      final items = await queue.pendingResponderItems();
      expect(items.map((item) => item.decodedPayload['to_status']), [
        'on_the_way',
        'on_scene',
        'transporting',
      ]);
      expect(await queue.latestQueuedMissionStatus('case-1'), 'transporting');
      expect(
        await queue.effectiveMissionStatus('case-1', 'assigned'),
        'transporting',
      );
      expect(
        await queue.effectiveMissionStatus('case-1', 'rescued'),
        'rescued',
      );
    });

    test('queues a road report and rejects bad values', () async {
      final item = await queue.queueResponderRoadReport(
        roadName: 'Jalan Kebun',
        status: 'blocked',
        latitude: 3.0,
        longitude: 101.5,
      );
      expect(item.requestType, LocalDatabase.requestTypeResponderRoadReport);
      expect(item.decodedPayload['status'], 'blocked');

      expect(
        () => queue.queueResponderRoadReport(roadName: 'X', status: 'flooded'),
        throwsArgumentError,
      );
      expect(
        () => queue.queueMissionStatus(requestId: 'c', toStatus: 'closed'),
        throwsArgumentError,
      );
    });

    test('resident item types are still validated', () async {
      expect(
        () => localDb.addToQueue(requestType: 'bad_type', payload: '{}'),
        throwsArgumentError,
      );
    });
  });

  group('Responder case cache and Last Sync', () {
    test('saves assigned and nearby cases without duplicates', () async {
      await localDb.saveResponderCases(
        userId: 'responder-1',
        assigned: [
          {'id': 'a', 'status': 'assigned'},
        ],
        nearby: [
          {'id': 'a', 'status': 'assigned'},
          {'id': 'b', 'status': 'pending'},
        ],
      );

      final snapshot = await localDb.readResponderCases('responder-1');
      expect(snapshot.assigned.map((r) => r['id']), ['a']);
      expect(snapshot.nearby.map((r) => r['id']), ['b']);
      expect(snapshot.cachedAt, isNotNull);

      final other = await localDb.readResponderCases('responder-2');
      expect(other.isEmpty, isTrue);
    });

    test('stores Last Sync per account', () async {
      final time = DateTime.utc(2026, 12, 12, 10, 30);
      await localDb.saveLastSyncAt('responder-1', time);
      expect(await localDb.readLastSyncAt('responder-1'), time);
      expect(await localDb.readLastSyncAt('responder-2'), isNull);
    });
  });

  group('SyncService with responder items', () {
    test(
      'airplane mode: 3 queued updates are sent in order after reconnect',
      () async {
        final connectivity = FakeConnectivity(connected: false);
        final sent = <String>[];
        final calls = <String>[];

        final sync = SyncService.forTesting(
          connectivityService: connectivity,
          queueService: queue,
          itemHandler: (item) async {
            calls.add('item');
            sent.add('${item.decodedPayload['to_status']}');
          },
          currentUserId: () => 'responder-1',
          panicAlertFlusher: () async => calls.add('panic'),
          caseCacheRefresher: () async {
            calls.add('cache');
            return true;
          },
        );

        await sync.start();
        sync.authorizeResponder('responder-1');
        expect(sync.authorizedRole, SyncAccountRole.responder);

        final t = DateTime.utc(2026, 12, 12, 9);
        for (final (i, status) in [
          'on_the_way',
          'on_scene',
          'transporting',
        ].indexed) {
          await queue.queueMissionStatus(
            requestId: 'case-1',
            toStatus: status,
            tappedAt: t.add(Duration(minutes: i)),
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(sent, isEmpty);
        expect(await queue.getResponderQueuedCount(), 3);
        expect(sync.lastSyncAt.value, isNull);

        connectivity.setConnected(true);
        await Future<void>.delayed(const Duration(milliseconds: 200));

        expect(sent, ['on_the_way', 'on_scene', 'transporting']);
        expect(calls.first, 'panic');
        expect(calls, contains('cache'));
        expect(await queue.getResponderQueuedCount(), 0);
        expect(sync.lastSyncAt.value, isNotNull);

        await sync.dispose();
        await connectivity.close();
      },
    );

    test('a failed item is retried and keeps the order', () async {
      final connectivity = FakeConnectivity(connected: true);
      final attempts = <String>[];
      var failOnce = true;

      final sync = SyncService.forTesting(
        connectivityService: connectivity,
        queueService: queue,
        itemHandler: (item) async {
          final status = '${item.decodedPayload['to_status']}';
          attempts.add(status);
          if (failOnce && status == 'on_scene') {
            failOnce = false;
            throw Exception('weak signal');
          }
        },
        currentUserId: () => 'responder-1',
        panicAlertFlusher: () async {},
        caseCacheRefresher: () async => true,
      );

      final t = DateTime.utc(2026, 12, 12, 9);
      await queue.queueMissionStatus(
        requestId: 'case-2',
        toStatus: 'on_the_way',
        tappedAt: t,
      );
      await queue.queueMissionStatus(
        requestId: 'case-2',
        toStatus: 'on_scene',
        tappedAt: t.add(const Duration(minutes: 1)),
      );
      await queue.queueMissionStatus(
        requestId: 'case-2',
        toStatus: 'transporting',
        tappedAt: t.add(const Duration(minutes: 2)),
      );

      sync.authorizeResponder('responder-1');
      await sync.syncPendingItems();

      expect(attempts, ['on_the_way', 'on_scene']);
      expect(sync.lastSyncAt.value, isNull);

      final failed = (await queue.getAllItems()).firstWhere(
        (item) => item.status == OfflineItemStatus.failed,
      );
      expect(failed.decodedPayload['to_status'], 'on_scene');
      expect(failed.retryCount, 1);

      await sync.syncPendingItems(
        nowOverride: DateTime.now().add(const Duration(minutes: 1)),
      );

      expect(attempts, ['on_the_way', 'on_scene', 'on_scene', 'transporting']);
      expect(await queue.getResponderQueuedCount(), 0);
      expect(sync.lastSyncAt.value, isNotNull);

      await sync.dispose();
      await connectivity.close();
    });
  });
}
