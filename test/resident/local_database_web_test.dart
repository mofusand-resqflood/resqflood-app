import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

const queuePrefix = 'rqf307.offline_queue.item.';
const nextIdKey = 'rqf307.offline_queue.next_id';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final database = LocalDatabase.instance;

  Future<int> addItem(
    String clientId, {
    String requestType = 'sos',
    DateTime? createdAt,
  }) {
    return database.addToQueue(
      requestType: requestType,
      payload: jsonEncode({'note': clientId}),
      clientId: clientId,
      createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
    );
  }

  group('LocalDatabase browser storage', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('does not open SQLite on web', () async {
      expect(kIsWeb, isTrue);
      await expectLater(database.database, throwsA(isA<UnsupportedError>()));
    });

    test('stores all types with payloads and generated client IDs', () async {
      for (var i = 0; i < OfflineItemType.values.length; i++) {
        final type = OfflineItemType.values[i];
        final id = await database.addToQueue(
          requestType: type.value,
          payload: jsonEncode({
            'note': 'Bantuan ${type.value}',
            'nested': {'people': 4},
          }),
          createdAt: DateTime.utc(2026, 1, 1, 0, i),
        );
        expect(id, greaterThan(0));
      }

      final items = await database.getAllItems();
      expect(items.map((item) => item.type).toList(), OfflineItemType.values);
      expect(items.map((item) => item.clientId).toSet(), hasLength(3));
      expect(items.every((item) => item.clientId.isNotEmpty), isTrue);
      expect(items.first.decodedPayload['nested'], {'people': 4});
      expect(await database.getQueuedCount(), 3);
    });

    test('supports structured inserts and preserves creation time', () async {
      final createdAt = DateTime.utc(2026, 1, 1, 8);
      final item = await database.insertOfflineItem(
        OfflineItem(
          type: OfflineItemType.update,
          payload: {'note': 'At shelter'},
          createdAt: createdAt,
        ),
      );

      expect(item.id, isNotNull);
      expect(item.clientId, isNotEmpty);
      expect(item.type, OfflineItemType.update);
      expect(item.createdAt, createdAt);
      expect(item.decodedPayload, {'note': 'At shelter'});

      await expectLater(database.insertOfflineItem(item), throwsStateError);
      expect(await database.getAllItems(), hasLength(1));
    });

    test('orders FIFO by creation time and then local ID', () async {
      final early = DateTime.utc(2026, 1, 1, 8);
      final late = early.add(const Duration(minutes: 1));
      final last = await addItem('last', createdAt: late);
      final first = await addItem('first', createdAt: early);
      final second = await addItem('second', createdAt: early);

      final items = await database.getPendingItemsInOrder();
      expect(items.map((item) => item.id), [first, second, last]);
    });

    test(
      'ignores duplicate client IDs without overwriting retry state',
      () async {
        final id = await addItem('stable-client');
        final retryAt = DateTime.utc(2030, 1, 1);

        await database.markFailed(
          id: id,
          retryCount: 2,
          nextRetryAt: retryAt,
          errorMessage: 'Temporary failure',
        );

        final before = (await database.getAllItems()).single.toMap();

        final duplicate = await database.addToQueue(
          requestType: 'road_report',
          payload: '{"note":"must not overwrite"}',
          clientId: 'stable-client',
        );

        expect(duplicate, 0);
        expect((await database.getAllItems()).single.toMap(), before);
        expect(await database.getQueuedCount(), 1);
      },
    );

    test('serializes concurrent inserts and duplicate client checks', () async {
      final duplicateResults = await Future.wait([
        addItem('same-client'),
        addItem('same-client'),
      ]);

      expect(duplicateResults.where((id) => id > 0), hasLength(1));
      expect(duplicateResults.where((id) => id == 0), hasLength(1));

      final ids = await Future.wait([
        addItem('different-a'),
        addItem('different-b'),
        addItem('different-c'),
      ]);

      expect(ids.toSet(), hasLength(3));
      expect(await database.getAllItems(), hasLength(4));
    });

    test('tracks status, retry readiness, and pending counts', () async {
      final id = await addItem('retry-client');
      final original = (await database.getAllItems()).single;
      final retryAt = DateTime.utc(2030, 1, 1);

      await database.markSyncing(id);
      expect(await database.getQueuedCount(), 0);
      expect(await database.getPendingItemsInOrder(), isEmpty);
      expect(
        (await database.getAllItems()).single.status,
        OfflineItemStatus.syncing,
      );

      await database.markFailed(
        id: id,
        retryCount: 2,
        nextRetryAt: retryAt,
        errorMessage: 'Try again',
      );

      final failed = (await database.getPendingItemsInOrder()).single;
      expect(failed.status, OfflineItemStatus.failed);
      expect(failed.retryCount, 2);
      expect(failed.lastError, 'Try again');
      expect(
        failed.isReadyToSync(retryAt.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(failed.isReadyToSync(retryAt), isTrue);
      expect(await database.getQueuedCount(), 1);

      await database.markSynced(id);
      final synced = (await database.getAllItems()).single;

      expect(synced.id, original.id);
      expect(synced.clientId, original.clientId);
      expect(synced.createdAt, original.createdAt);
      expect(synced.payload, original.payload);
      expect(synced.status, OfflineItemStatus.synced);
      expect(synced.retryCount, 2);
      expect(synced.nextRetryAt, isNull);
      expect(synced.lastError, isNull);
      expect(synced.isReadyToSync(retryAt), isFalse);
      expect(await database.getQueuedCount(), 0);
      expect(await database.getPendingItemsInOrder(), isEmpty);
    });

    test('serializes concurrent read-modify-write status changes', () async {
      final id = await addItem('concurrent-status');

      await Future.wait([
        database.markFailed(
          id: id,
          retryCount: 3,
          nextRetryAt: DateTime.utc(2030, 1, 1),
          errorMessage: 'Temporary failure',
        ),
        database.markSynced(id),
      ]);

      final item = (await database.getAllItems()).single;
      expect(item.status, OfflineItemStatus.synced);
      expect(item.retryCount, 3);
      expect(item.nextRetryAt, isNull);
      expect(item.lastError, isNull);
    });

    test('recovers only syncing rows and preserves their metadata', () async {
      final pending = await addItem('pending');
      final failed = await addItem('failed');
      final syncing = await addItem('syncing');
      final synced = await addItem('synced');
      final retryAt = DateTime.utc(2030, 1, 1);

      for (final id in [failed, syncing]) {
        await database.markFailed(
          id: id,
          retryCount: 2,
          nextRetryAt: retryAt,
          errorMessage: 'Offline',
        );
      }

      await database.markSyncing(syncing);
      await database.markSynced(synced);

      final before = (await database.getAllItems()).firstWhere(
        (item) => item.id == syncing,
      );

      await database.recoverStuckSyncingItems();

      final items = await database.getAllItems();
      final byId = {for (final item in items) item.id: item};

      expect(byId[pending]!.status, OfflineItemStatus.pending);
      expect(byId[failed]!.status, OfflineItemStatus.failed);
      expect(byId[synced]!.status, OfflineItemStatus.synced);
      expect(
        byId[syncing]!.toMap(),
        before.copyWith(status: OfflineItemStatus.pending).toMap(),
      );
      expect(await database.getQueuedCount(), 3);

      final recovered = items.map((item) => item.toMap()).toList();
      await database.recoverStuckSyncingItems();

      expect(
        (await database.getAllItems()).map((item) => item.toMap()).toList(),
        recovered,
      );
    });

    test(
      'filters canonical and legacy road types and failed statuses',
      () async {
        await addItem('road', requestType: 'road_report');
        await addItem('legacy-road', requestType: 'blocked_road');

        final sos = await addItem('failed-sos');
        await database.markFailed(
          id: sos,
          retryCount: 1,
          nextRetryAt: DateTime.utc(2030, 1, 1),
          errorMessage: 'Offline',
        );

        final roads = await database.getOfflineItems(
          type: OfflineItemType.roadReport,
        );

        expect(roads, hasLength(2));
        expect(
          roads.map((item) => item.requestType),
          containsAll(['road_report', 'blocked_road']),
        );

        final failed = await database.getOfflineItems(status: 'failed');
        expect(failed.single.id, sos);
        expect(await database.getOfflineItems(status: null), hasLength(3));
      },
    );

    test(
      'deletion and clearing protect syncing rows and other preferences',
      () async {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString('unrelated-setting', 'keep');

        final pending = await addItem('pending');
        final syncing = await addItem('syncing');
        final synced = await addItem('synced');

        await database.markSyncing(syncing);
        await database.markSynced(synced);

        expect(await database.deleteOfflineItem(syncing), 0);
        expect(await database.deleteOfflineItem(pending), 1);
        expect(await database.deleteOfflineItem(999999), 0);
        expect(await database.clearAllOfflineItems(), 1);
        expect((await database.getAllItems()).single.id, syncing);
        expect(preferences.getString('unrelated-setting'), 'keep');

        await database.recoverStuckSyncingItems();
        expect(await database.clearAllOfflineItems(), 1);
        expect(await database.getAllItems(), isEmpty);
      },
    );

    test(
      'rehydrates legacy rows without overwriting unreadable entries',
      () async {
        final createdAt = DateTime.utc(2026, 1, 1);

        SharedPreferences.setMockInitialValues({
          '${queuePrefix}7': jsonEncode({
            'id': 7,
            'request_type': 'blocked_road',
            'payload': '{"note":"legacy"}',
            'status': 'syncing',
            'created_at': createdAt.toIso8601String(),
            'retry_count': 2,
            'next_retry_at': DateTime.utc(2030, 1, 1).toIso8601String(),
            'last_error': 'Disconnected',
          }),
          '${queuePrefix}8': 'invalid-json',
          '${queuePrefix}9': 42,
          nextIdKey: 1,
        });

        final legacy = (await database.getAllItems()).single;
        expect(legacy.clientId, 'legacy-7');

        final newId = await addItem('new-client');
        expect(newId, greaterThan(9));

        await database.recoverStuckSyncingItems();

        final restored = (await database.getAllItems()).firstWhere(
          (item) => item.id == 7,
        );

        expect(
          restored.toMap(),
          legacy.copyWith(status: OfflineItemStatus.pending).toMap(),
        );

        final preferences = await SharedPreferences.getInstance();
        expect(preferences.getString('${queuePrefix}8'), 'invalid-json');
        expect(preferences.getInt('${queuePrefix}9'), 42);
      },
    );

    test('a failed mutation does not block subsequent writes', () async {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('${queuePrefix}99', 'invalid-json');

      await expectLater(
        database.deleteOfflineItem(99),
        throwsA(isA<FormatException>()),
      );

      expect(await addItem('after-error'), greaterThan(0));
      expect(await database.getQueuedCount(), 1);
      expect(preferences.getString('${queuePrefix}99'), 'invalid-json');
    });

    test('rejects unsupported request types without inserting a row', () async {
      await expectLater(
        addItem('invalid', requestType: 'not-supported'),
        throwsArgumentError,
      );

      expect(await database.getAllItems(), isEmpty);
    });
  }, skip: !kIsWeb);
}
