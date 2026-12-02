import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/offline_item.dart';
import 'local_database.dart';

typedef QueueItemAddedCallback = Future<void> Function();

class OfflineQueueService {
  OfflineQueueService._();

  static final OfflineQueueService instance =
      OfflineQueueService._();

  final LocalDatabase _database = LocalDatabase.instance;

  static String? ownerIdOf(OfflineItem item) {
    final data = item.decodedPayload;

    final owner =
        item.requestType == 'sos' && data['version'] == 2
            ? data['actor_id']
            : data['_rqf_owner_id'];

    return owner is String && owner.trim().isNotEmpty
        ? owner
        : null;
  }

  String _bindCurrentOwner(String requestType, String payload) {
    try {
      final data = jsonDecode(payload);

      if (data is! Map<String, dynamic> ||
          (requestType == 'sos' && data['version'] == 2) ||
          data.containsKey('_rqf_owner_id')) {
        return payload;
      }

      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return payload;

      return jsonEncode({
        ...data,
        '_rqf_owner_id': userId,
      });
    } catch (_) {
      // Preserve the entry even without auth/valid JSON. Production sync
      // parks unknown-owner entries rather than assigning another user.
      return payload;
    }
  }

  final StreamController<int> _queueCountController =
      StreamController<int>.broadcast();

  final StreamController<List<OfflineItem>> _itemsController =
      StreamController<List<OfflineItem>>.broadcast();

  QueueItemAddedCallback? onItemQueued;

  Stream<int> get queueCountStream =>
      _queueCountController.stream;

  Stream<List<OfflineItem>> get itemsStream =>
      _itemsController.stream;

  Future<int> getQueuedCount() => _database.getQueuedCount();

  Future<List<OfflineItem>> getPendingItemsInOrder() =>
      _database.getPendingItemsInOrder();

  Future<List<OfflineItem>> getAllItems() =>
      _database.getAllItems();

  Future<void> refreshQueueCount() async {
    final count = await getQueuedCount();

    if (!_queueCountController.isClosed) {
      _queueCountController.add(count);
    }

    if (!_itemsController.isClosed) {
      final items = await getAllItems();
      _itemsController.add(items);
    }
  }

  Future<void> _refreshQueueCountSafely() async {
    try {
      await refreshQueueCount();
    } catch (_) {
      // Persisted queue state remains authoritative.
    }
  }

  Future<int> addToQueue({
    required String requestType,
    required String payload,
    String? clientId,
    DateTime? createdAt,
  }) async {
    final id = await _database.addToQueue(
      requestType: requestType,
      payload: _bindCurrentOwner(requestType, payload),
      clientId: clientId,
      createdAt: createdAt,
    );

    try {
      await _refreshQueueCountSafely();
    } catch (_) {}

    if (id > 0) {
      final callback = onItemQueued;

      if (callback != null) {
        unawaited(_notifyItemQueued(callback));
      }
    }

    return id;
  }

  Future<void> _notifyItemQueued(
    QueueItemAddedCallback callback,
  ) async {
    try {
      await callback();
    } catch (_) {
      // The item remains saved for the next sync pass.
    }
  }

  Future<OfflineItem> add({
    required OfflineItemType type,
    required Map<String, dynamic> payload,
    DateTime? createdAt,
  }) async {
    final id = await addToQueue(
      requestType: type.value,
      payload: jsonEncode(payload),
      createdAt: createdAt,
    );

    if (id <= 0) {
      throw StateError('Offline item could not be added to the queue.');
    }

    final items = await getAllItems();
    return items.firstWhere((item) => item.id == id);
  }

  Future<OfflineItem> queueSos(Map<String, dynamic> payload) =>
      add(type: OfflineItemType.sos, payload: payload);

  Future<OfflineItem> queueQuickUpdate(
    Map<String, dynamic> payload,
  ) => add(type: OfflineItemType.update, payload: payload);

  Future<OfflineItem> queueRoadReport(
    Map<String, dynamic> payload,
  ) => add(type: OfflineItemType.roadReport, payload: payload);

  Future<List<OfflineItem>> list({
    OfflineItemType? type,
    String? status = 'pending',
  }) => _database.getOfflineItems(type: type, status: status);

  Future<bool> remove(int id) async {
    final deletedRows = await _database.deleteOfflineItem(id);
    await _refreshQueueCountSafely();
    return deletedRows > 0;
  }

  Future<void> recoverStuckItems() async {
    await _database.recoverStuckSyncingItems();
    await _refreshQueueCountSafely();
  }

  Future<void> markSyncing(int id) async {
    await _database.markSyncing(id);
    await _refreshQueueCountSafely();
  }

  Future<void> markSynced(int id) async {
    await _database.markSynced(id);
    await _refreshQueueCountSafely();
  }

  Future<void> markFailed({
    required int id,
    required int retryCount,
    required DateTime nextRetryAt,
    required String errorMessage,
  }) async {
    await _database.markFailed(
      id: id,
      retryCount: retryCount,
      nextRetryAt: nextRetryAt,
      errorMessage: errorMessage,
    );

    await _refreshQueueCountSafely();
  }

  Future<void> dispose() async {
    await _queueCountController.close();
    await _itemsController.close();
  }
}
