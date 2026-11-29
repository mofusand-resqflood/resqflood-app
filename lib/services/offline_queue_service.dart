import 'dart:async';
import 'dart:convert';

import '../models/offline_item.dart';
import 'local_database.dart';

typedef QueueItemAddedCallback = Future<void> Function();

class OfflineQueueService {
  OfflineQueueService._();

  static final OfflineQueueService instance = OfflineQueueService._();

  final LocalDatabase _database = LocalDatabase.instance;

  final StreamController<int> _queueCountController =
      StreamController<int>.broadcast();

  final StreamController<List<OfflineItem>> _itemsController =
      StreamController<List<OfflineItem>>.broadcast();

  /// Optional hook registered by SyncService to flush immediately when online.
  QueueItemAddedCallback? onItemQueued;

  Stream<int> get queueCountStream => _queueCountController.stream;

  Stream<List<OfflineItem>> get itemsStream => _itemsController.stream;

  Future<int> getQueuedCount() async {
    return _database.getQueuedCount();
  }

  Future<List<OfflineItem>> getPendingItemsInOrder() async {
    return _database.getPendingItemsInOrder();
  }

  Future<List<OfflineItem>> getAllItems() async {
    return _database.getAllItems();
  }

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

  /// String-based API used by SyncService and existing app services.
  Future<int> addToQueue({
    required String requestType,
    required String payload,
    String? clientId,
    DateTime? createdAt,
  }) async {
    final id = await _database.addToQueue(
      requestType: requestType,
      payload: payload,
      clientId: clientId,
      createdAt: createdAt,
    );

    await refreshQueueCount();

    if (id > 0 && onItemQueued != null) {
      unawaited(onItemQueued!());
    }

    return id;
  }

  /// Adds a structured SOS, update, or road report to the local queue.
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

  Future<OfflineItem> queueSos(Map<String, dynamic> payload) {
    return add(type: OfflineItemType.sos, payload: payload);
  }

  Future<OfflineItem> queueQuickUpdate(Map<String, dynamic> payload) {
    return add(type: OfflineItemType.update, payload: payload);
  }

  Future<OfflineItem> queueRoadReport(Map<String, dynamic> payload) {
    return add(type: OfflineItemType.roadReport, payload: payload);
  }

  /// Lists queued items, optionally filtered by type or status.
  Future<List<OfflineItem>> list({
    OfflineItemType? type,
    String? status = 'pending',
  }) {
    return _database.getOfflineItems(type: type, status: status);
  }

  /// Removes an item from the local queue, unless it is currently syncing.
  Future<bool> remove(int id) async {
    final deletedRows = await _database.deleteOfflineItem(id);
    await refreshQueueCount();
    return deletedRows > 0;
  }

  Future<void> recoverStuckItems() async {
    await _database.recoverStuckSyncingItems();
    await refreshQueueCount();
  }

  Future<void> markSyncing(int id) async {
    await _database.markSyncing(id);
    await refreshQueueCount();
  }

  Future<void> markSynced(int id) async {
    await _database.markSynced(id);
    await refreshQueueCount();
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

    await refreshQueueCount();
  }

  Future<void> dispose() async {
    await _queueCountController.close();
    await _itemsController.close();
  }
}
