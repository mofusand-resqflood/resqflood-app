import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/sos_service.dart';

SosRequest buildTestRequest() {
  return SosRequest(
    emergencyType: 'Rescue',
    description: 'Residents trapped upstairs',
    location: 'Jalan Merdeka, Kedah',
    peopleAffected: 3,
    medicalEmergency: true,
    createdAt: DateTime(2026, 11, 30, 12),
  );
}

class FakeSosQueue {
  final List<OfflineItem> items = [];
  int nextId = 1;
  int addCount = 0;
  String? lastClientId;
  String? lastRequestType;

  Future<int> addToQueue({
    required String requestType,
    required String payload,
    String? clientId,
  }) async {
    addCount++;
    lastClientId = clientId;
    lastRequestType = requestType;

    if (items.any((item) => item.clientId == clientId)) {
      return 0;
    }

    final id = nextId++;

    items.add(
      OfflineItem(
        id: id,
        clientId: clientId,
        requestType: requestType,
        payload: payload,
        status: OfflineItemStatus.pending,
        createdAt: DateTime.now(),
      ),
    );

    return id;
  }

  Future<List<OfflineItem>> getAllItems() async {
    return List.unmodifiable(items);
  }

  Future<void> markSynced(String caseId) async {
    final index = items.indexWhere((item) => item.clientId == caseId);

    if (index != -1) {
      items[index] = items[index].copyWith(
        status: OfflineItemStatus.synced,
        clearNextRetryAt: true,
        clearLastError: true,
      );
    }
  }
}

void main() {
  group('RQF-314 SOS submission', () {
    test('prepares a version 2 SOS envelope with a stable case UUID', () {
      final queue = FakeSosQueue();

      final service = SosService.forTesting(
        currentUserId: () => 'resident-123',
        addToQueue: queue.addToQueue,
        getAllItems: queue.getAllItems,
        syncPendingItems: () async {},
      );

      final prepared = service.prepare(
        buildTestRequest(),
        latitude: 5.4164,
        longitude: 100.3327,
      );

      final envelope = prepared.toQueueJson();

      expect(
        prepared.id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(envelope['version'], 2);
      expect(envelope['case_id'], prepared.id);
      expect(envelope['actor_id'], 'resident-123');

      final payload = envelope['payload'] as Map<String, dynamic>;
      expect(payload['help_type'], 'Rescue');
      expect(payload['people_count'], 3);
      expect(payload['latitude'], 5.4164);
      expect(payload['longitude'], 100.3327);
    });

    test('queues as sos and reuses the same case UUID on retry', () async {
      final queue = FakeSosQueue();

      final service = SosService.forTesting(
        currentUserId: () => 'resident-123',
        addToQueue: queue.addToQueue,
        getAllItems: queue.getAllItems,
        syncPendingItems: () async {},
      );

      final prepared = service.prepare(buildTestRequest());

      final first = await service.submit(prepared, queueOnly: true);
      final second = await service.submit(prepared, queueOnly: true);

      expect(first.id, prepared.id);
      expect(first.isQueued, isTrue);
      expect(second.id, prepared.id);
      expect(second.isQueued, isTrue);

      expect(queue.addCount, 1);
      expect(queue.lastRequestType, 'sos');
      expect(queue.lastClientId, prepared.id);
      expect(queue.items, hasLength(1));
      expect(queue.items.single.clientId, prepared.id);

      final envelope =
          jsonDecode(queue.items.single.payload) as Map<String, dynamic>;

      expect(envelope['version'], 2);
      expect(envelope['case_id'], prepared.id);
    });

    test(
      'reports server confirmation only after queue status is synced',
      () async {
        final queue = FakeSosQueue();
        var syncCalled = false;

        final service = SosService.forTesting(
          currentUserId: () => 'resident-123',
          addToQueue: queue.addToQueue,
          getAllItems: queue.getAllItems,
          syncPendingItems: () async {
            syncCalled = true;
            await queue.markSynced(queue.lastClientId!);
          },
        );

        final prepared = service.prepare(buildTestRequest());
        final result = await service.submit(prepared);

        expect(syncCalled, isTrue);
        expect(result.id, prepared.id);
        expect(result.isQueued, isFalse);
        expect(queue.items.single.status, OfflineItemStatus.synced);
        expect(prepared.serverConfirmed, isTrue);
      },
    );

    test('does not prepare a request without a signed-in resident', () {
      final queue = FakeSosQueue();

      final service = SosService.forTesting(
        currentUserId: () => null,
        addToQueue: queue.addToQueue,
        getAllItems: queue.getAllItems,
        syncPendingItems: () async {},
      );

      expect(
        () => service.prepare(buildTestRequest()),
        throwsA(isA<StateError>()),
      );
    });
  });
}
