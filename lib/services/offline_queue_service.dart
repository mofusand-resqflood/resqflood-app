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

// -------------------------------------------------------------------------
// RQF-385: First responder offline queue.
//
// Mission status updates and road reports reuse the resident queue above
// (same LocalDatabase table on Android, same browser storage on Chrome),
// so they are saved first, sent in the order they were made, and retried
// by SyncService. Panic alerts keep their RQF-361 queue in
// PanicAlertService, and SyncService flushes that queue too.
// -------------------------------------------------------------------------

/// Conflict rule: a mission status can only move forward.
/// The values match MissionStep.requestStatus (RQF-362).
class ResponderStatusRule {
  const ResponderStatusRule._();

  /// Statuses a responder may queue, in the only allowed order.
  static const List<String> forwardStatuses = [
    'on_the_way',
    'on_scene',
    'transporting',
    'rescued',
  ];

  /// Statuses that close the case. Nothing can follow them.
  static const Set<String> finalStatuses = {'rescued', 'closed', 'cancelled'};

  /// Road status values accepted by `road_status.status`.
  static const Set<String> roadStatuses = {'open', 'caution', 'blocked'};

  /// Position of [status] in the mission order. Statuses before
  /// "En Route" are 0. Unknown statuses return null.
  static int? rank(String? status) {
    switch (status) {
      case 'pending':
      case 'acknowledged':
      case 'assigned':
        return 0;
      case 'on_the_way':
        return 1;
      case 'on_scene':
        return 2;
      case 'transporting':
        return 3;
      case 'rescued':
        return 4;
      case 'closed':
      case 'cancelled':
        return 5;
      default:
        return null;
    }
  }

  /// True when moving from [current] to [target] is a forward move.
  /// Same status, backward moves and moves after a final status are false.
  static bool isForward(String? current, String target) {
    if (!forwardStatuses.contains(target)) return false;
    if (finalStatuses.contains(current)) return false;

    final from = rank(current);
    final to = rank(target);
    if (from == null || to == null) return false;
    return to > from;
  }

  /// The later of two statuses (by [rank]). Unknown values lose.
  static String? later(String? a, String? b) {
    final ra = rank(a);
    final rb = rank(b);
    if (ra == null) return rb == null ? null : b;
    if (rb == null) return a;
    return rb > ra ? b : a;
  }
}

/// Added as an extension so existing fakes that implement
/// [OfflineQueueService] (resident tests) keep compiling unchanged.
extension ResponderOfflineQueue on OfflineQueueService {
  static bool _isOpen(OfflineItem item) =>
      item.status == OfflineItemStatus.pending ||
          item.status == OfflineItemStatus.failed ||
          item.status == OfflineItemStatus.syncing;

  Future<OfflineItem> _queueAndRead({
    required String requestType,
    required Map<String, dynamic> payload,
    DateTime? createdAt,
  }) async {
    final id = await addToQueue(
      requestType: requestType,
      payload: jsonEncode(payload),
      createdAt: createdAt,
    );

    if (id <= 0) {
      throw StateError('Offline item could not be added to the queue.');
    }

    final items = await getAllItems();
    return items.firstWhere((item) => item.id == id);
  }

  /// Queues a mission status change for [requestId].
  ///
  /// Conflict rule at queue time: if this phone already queued the same or
  /// a later status for the same case, nothing new is added and that
  /// queued item is returned.
  Future<OfflineItem> queueMissionStatus({
    required String requestId,
    required String toStatus,
    String? note,
    DateTime? tappedAt,
  }) async {
    final id = requestId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(requestId, 'requestId', 'is empty');
    }
    if (!ResponderStatusRule.forwardStatuses.contains(toStatus)) {
      throw ArgumentError.value(toStatus, 'toStatus', 'is not a mission step');
    }

    final queued = await missionStatusItems(id);
    for (final item in queued.reversed) {
      final status = item.decodedPayload['to_status'] as String?;
      if (!ResponderStatusRule.isForward(status, toStatus)) return item;
    }

    final time = (tappedAt ?? DateTime.now()).toUtc();

    return _queueAndRead(
      requestType: LocalDatabase.requestTypeMissionStatus,
      createdAt: time,
      payload: {
        'version': 1,
        'request_id': id,
        'to_status': toStatus,
        'tapped_at': time.toIso8601String(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }

  /// Queues a road report (open / caution / blocked) for `road_status`.
  /// [stationId] is optional: when missing, SyncService reads the
  /// responder's station from `members` before sending.
  Future<OfflineItem> queueResponderRoadReport({
    required String roadName,
    required String status,
    double? latitude,
    double? longitude,
    String? note,
    String? stationId,
    String? zone,
    DateTime? reportedAt,
  }) {
    final road = roadName.trim();
    if (road.isEmpty) {
      throw ArgumentError.value(roadName, 'roadName', 'is empty');
    }
    if (!ResponderStatusRule.roadStatuses.contains(status)) {
      throw ArgumentError.value(status, 'status', 'must be open/caution/blocked');
    }

    final hasLocation = latitude != null && longitude != null;
    final time = (reportedAt ?? DateTime.now()).toUtc();

    return _queueAndRead(
      requestType: LocalDatabase.requestTypeResponderRoadReport,
      createdAt: time,
      payload: {
        'version': 1,
        'road_name': road,
        'status': status,
        if (hasLocation) 'latitude': latitude,
        if (hasLocation) 'longitude': longitude,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        if (stationId != null && stationId.trim().isNotEmpty)
          'station_id': stationId.trim(),
        if (zone != null && zone.trim().isNotEmpty) 'zone': zone.trim(),
        'reported_at': time.toIso8601String(),
      },
    );
  }

  /// Unsent mission status items for [requestId], oldest first.
  Future<List<OfflineItem>> missionStatusItems(String requestId) async {
    final items = await getAllItems();
    return items
        .where(
          (item) =>
      item.requestType == LocalDatabase.requestTypeMissionStatus &&
          _isOpen(item) &&
          item.decodedPayload['request_id'] == requestId,
    )
        .toList();
  }

  /// The latest status this phone queued for [requestId] and has not sent
  /// yet, or null when nothing is waiting.
  Future<String?> latestQueuedMissionStatus(String requestId) async {
    String? latest;
    for (final item in await missionStatusItems(requestId)) {
      latest = ResponderStatusRule.later(
        latest,
        item.decodedPayload['to_status'] as String?,
      );
    }
    return latest;
  }

  /// Status to show on the phone: the server status, moved forward by any
  /// update that is still waiting in the queue.
  Future<String> effectiveMissionStatus(
      String requestId,
      String serverStatus,
      ) async {
    final queued = await latestQueuedMissionStatus(requestId);
    if (queued != null && ResponderStatusRule.isForward(serverStatus, queued)) {
      return queued;
    }
    return serverStatus;
  }

  /// Unsent responder items (status updates and road reports), oldest first.
  Future<List<OfflineItem>> pendingResponderItems() async {
    final items = await getPendingItemsInOrder();
    return items
        .where(
          (item) => LocalDatabase.isResponderRequestType(item.requestType),
    )
        .toList();
  }

  Future<int> getResponderQueuedCount() async =>
      (await pendingResponderItems()).length;
}

// -------------------------------------------------------------------------
// RQF-339: Batch safe check-in & low-battery last-known GPS alerts.
//
// Added as an extension so existing fakes implementing
// [OfflineQueueService] keep compiling unchanged.
// -------------------------------------------------------------------------
extension EmergencyAlertOfflineQueue on OfflineQueueService {
  static const String safeCheckInKind = 'safe_check_in';
  static const String lowBatteryKind = 'low_battery_alert';

  /// Queues a batch safe check-in alert to [recipientPhones] in SQLite.
  Future<OfflineItem> queueSafeCheckIn({
    required List<String> recipientPhones,
    required List<String> recipientNames,
    required String message,
    double? latitude,
    double? longitude,
    DateTime? createdAt,
  }) {
    final time = (createdAt ?? DateTime.now()).toUtc();
    return add(
      type: OfflineItemType.update,
      createdAt: time,
      payload: {
        'version': 1,
        'kind': safeCheckInKind,
        'recipient_phones': recipientPhones,
        'recipient_names': recipientNames,
        'message': message,
        'latitude': ?latitude,
        'longitude': ?longitude,
        'created_at': time.toIso8601String(),
      },
    );
  }

  /// Queues a low-battery (<= 10%) last-known GPS alert in SQLite.
  Future<OfflineItem> queueLowBatteryAlert({
    required int batteryPercent,
    required List<String> recipientPhones,
    required String message,
    double? latitude,
    double? longitude,
    DateTime? createdAt,
  }) {
    final time = (createdAt ?? DateTime.now()).toUtc();
    return add(
      type: OfflineItemType.update,
      createdAt: time,
      payload: {
        'version': 1,
        'kind': lowBatteryKind,
        'battery_percent': batteryPercent,
        'recipient_phones': recipientPhones,
        'message': message,
        'latitude': ?latitude,
        'longitude': ?longitude,
        'created_at': time.toIso8601String(),
      },
    );
  }
}