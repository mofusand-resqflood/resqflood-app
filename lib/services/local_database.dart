import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../models/household.dart';
import '../models/offline_item.dart';
import 'responder_case_cache.dart';
import 'session_work.dart';

/// RQF-385: cached assigned and nearby cases for one first responder.
class ResponderCasesSnapshot {
  const ResponderCasesSnapshot({
    required this.assigned,
    required this.nearby,
    this.cachedAt,
  });

  static const ResponderCasesSnapshot empty = ResponderCasesSnapshot(
    assigned: [],
    nearby: [],
  );

  /// Open cases assigned to the responder or their team.
  final List<Map<String, dynamic>> assigned;

  /// Open cases near the responder (or newest in their station when the
  /// location is unknown). Never includes an assigned case.
  final List<Map<String, dynamic>> nearby;

  /// When the cases were downloaded. Null when nothing is cached.
  final DateTime? cachedAt;

  bool get isEmpty => assigned.isEmpty && nearby.isEmpty;
}

/// RQF-437: households of the manager's shelter saved on this phone.
class ShelterHouseholdsSnapshot {
  const ShelterHouseholdsSnapshot({required this.households, this.cachedAt});

  static const ShelterHouseholdsSnapshot empty = ShelterHouseholdsSnapshot(
    households: {},
  );

  /// Household code to household.
  final Map<String, Household> households;

  /// When the list was last downloaded. Null when it never was.
  final DateTime? cachedAt;
}

class LocalDatabase {
  LocalDatabase._();

  static final LocalDatabase instance = LocalDatabase._();

  static const String tableOfflineQueue = 'offline_queue';
  static const int schemaVersion = 2;

  static const String _webQueuePrefix = 'rqf307.offline_queue.item.';
  static const String _webNextIdKey = 'rqf307.offline_queue.next_id';

  // RQF-385: first responder items in the same offline queue.
  static const String requestTypeMissionStatus = 'mission_status';
  static const String requestTypeResponderRoadReport = 'responder_road_report';

  // RQF-446: one-tap tactical alert saved while offline.
  static const String requestTypeTacticalAlert = 'tactical_alert';

  /// Queue types used by the first responder role. They are stored in the
  /// same table / browser storage as the resident items.
  static const Set<String> responderRequestTypes = {
    requestTypeMissionStatus,
    requestTypeResponderRoadReport,
    requestTypeTacticalAlert,
  };

  // RQF-339: batch safe check-in / low-battery alert saved while offline.
  /// The SOS photo, sent after the SOS itself.
  static const String requestTypeSosPhoto = 'sos_photo';

  static const String requestTypeEmergencyAlert = 'emergency_alert';

  // RQF-437: shelter manager items in the same offline queue.
  static const String requestTypeShelterCheckIn = 'shelter_check_in';
  static const String requestTypeShelterCheckOut = 'shelter_check_out';
  static const String requestTypeShelterManualHousehold =
      'shelter_manual_household';

  static const Set<String> shelterRequestTypes = {
    requestTypeShelterCheckIn,
    requestTypeShelterCheckOut,
    requestTypeShelterManualHousehold,
  };

  static bool isShelterRequestType(String requestType) =>
      shelterRequestTypes.contains(requestType);

  // RQF-437: the "rqf.shelter." prefix is already cleared on logout by
  // SessionService. Conflicts stay, like the unsent queue, because the
  // manager must still see them. They hold no name and no health notes.
  static const String _shelterHouseholdsPrefix = 'rqf.shelter.households.v1.';
  static const String _shelterConflictsPrefix = 'rqf437.shelter_conflicts.';

  static bool isResponderRequestType(String requestType) =>
      responderRequestTypes.contains(requestType);

  // RQF-385: case cache groups and Last Sync storage.
  static const String caseGroupAssigned = 'assigned';
  static const String caseGroupNearby = 'nearby';
  static const String caseGroupKey = '_rqf_group';
  static const String caseCachedAtKey = '_rqf_cached_at';
  static const String _lastSyncPrefix = 'rqf385.last_sync.';

  final ResponderCaseCache _caseCache = ResponderCaseCache();

  static Database? _database;
  static Future<Database>? _opening;

  // Serializes writes in this LocalDatabase instance. This is not a
  // cross-tab/browser-process transaction or lock.
  Future<void> _webWriteTail = Future<void>.value();

  Future<Database> get database async {
    if (kIsWeb) {
      throw UnsupportedError(
        'SQLite database is unavailable on web. '
        'Use the LocalDatabase queue methods instead.',
      );
    }

    if (_database != null) return _database!;

    final opening = _opening ??= _initDatabase();

    try {
      final db = await opening;
      _database ??= db;
      return _database!;
    } catch (_) {
      if (identical(_opening, opening)) {
        _opening = null;
      }
      rethrow;
    }
  }

  @visibleForTesting
  Future<void> setTestDatabase(Database db) async {
    _database = db;
    await createTables(db);
  }

  @visibleForTesting
  Future<void> closeForTesting() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'resqflood.db');

    return openDatabase(
      path,
      version: schemaVersion,
      onCreate: (db, version) async {
        await createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE $tableOfflineQueue ADD COLUMN client_id TEXT',
          );
          await db.execute(
            'ALTER TABLE $tableOfflineQueue '
            'ADD COLUMN retry_count INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE $tableOfflineQueue ADD COLUMN next_retry_at TEXT',
          );
          await db.execute(
            'ALTER TABLE $tableOfflineQueue ADD COLUMN last_error TEXT',
          );

          final existing = await db.query(tableOfflineQueue);

          for (final row in existing) {
            final rowId = row['id'] as int;
            await db.update(
              tableOfflineQueue,
              {'client_id': generateFixedId()},
              where: 'id = ?',
              whereArgs: [rowId],
            );
          }

          await db.execute(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_offline_queue_client_id '
            'ON $tableOfflineQueue (client_id)',
          );

          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_offline_queue_status_created '
            'ON $tableOfflineQueue (status, created_at ASC, id ASC)',
          );
        }
      },
    );
  }

  Future<void> createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableOfflineQueue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id TEXT NOT NULL UNIQUE,
        request_type TEXT NOT NULL,
        payload TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_offline_queue_status_created '
      'ON $tableOfflineQueue (status, created_at ASC, id ASC)',
    );
  }

  static String generateFixedId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));

    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    String hex(int b) => b.toRadixString(16).padLeft(2, '0');

    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}'
        '${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }

  void _validateRequestType(String requestType) {
    // RQF-385: responder types are accepted as they are. Every other value
    // must still be a resident OfflineItemType (unchanged behaviour).
    if (isResponderRequestType(requestType)) return;
    if (requestType == requestTypeEmergencyAlert) return;
    if (requestType == requestTypeSosPhoto) return;
    if (isShelterRequestType(requestType)) return;
    OfflineItemType.fromString(requestType);
  }

  Future<T> _runWebMutation<T>(Future<T> Function() action) async {
    final previous = _webWriteTail;
    final released = Completer<void>();
    _webWriteTail = released.future;

    try {
      await previous;
      return await action();
    } finally {
      // A failed write must not prevent subsequent operations from running.
      released.complete();
    }
  }

  Future<List<OfflineItem>> _getWebItems() async {
    final preferences = await SharedPreferences.getInstance();
    final items = <OfflineItem>[];

    for (final key in preferences.getKeys()) {
      if (!key.startsWith(_webQueuePrefix)) continue;

      final raw = preferences.get(key);
      if (raw is! String) continue;

      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          items.add(OfflineItem.fromMap(decoded));
        }
      } catch (_) {
        // Ignore malformed cached entries.
      }
    }

    items.sort((a, b) {
      final comparison = a.createdAt.compareTo(b.createdAt);
      return comparison != 0 ? comparison : (a.id ?? 0).compareTo(b.id ?? 0);
    });

    return items;
  }

  Future<void> _saveWebItem(OfflineItem item) async {
    if (item.id == null) {
      throw StateError('A web queue item must have a local ID.');
    }

    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      '$_webQueuePrefix${item.id}',
      jsonEncode(item.toMap()),
    );

    if (!saved) {
      throw StateError('The web queue item could not be saved.');
    }
  }

  Future<int> getQueuedCount() async {
    final items = kIsWeb
        ? await _getWebItems()
        : await getPendingItemsInOrder();

    return items
        .where(
          (item) =>
              item.status == OfflineItemStatus.pending ||
              item.status == OfflineItemStatus.failed,
        )
        .length;
  }

  Future<int> addToQueue({
    required String requestType,
    required String payload,
    String? clientId,
    DateTime? createdAt,
  }) async {
    _validateRequestType(requestType);

    final resolvedClientId = clientId ?? generateFixedId();
    final now = createdAt ?? DateTime.now();

    if (kIsWeb) {
      return _runWebMutation<int>(() async {
        final preferences = await SharedPreferences.getInstance();
        final existingItems = await _getWebItems();

        // Match the existing insert-ignore contract used by Android callers.
        if (existingItems.any((item) => item.clientId == resolvedClientId)) {
          return 0;
        }

        var id = preferences.getInt(_webNextIdKey) ?? 1;
        if (id < 1) id = 1;

        // Do not overwrite legacy rows if the counter is missing/outdated.
        for (final existing in existingItems) {
          final existingId = existing.id;
          if (existingId != null && existingId >= id) {
            id = existingId + 1;
          }
        }
        while (preferences.containsKey('$_webQueuePrefix$id')) {
          id++;
        }

        final counterSaved = await preferences.setInt(_webNextIdKey, id + 1);
        if (!counterSaved) {
          throw StateError('The web queue counter could not be saved.');
        }

        final item = OfflineItem(
          id: id,
          clientId: resolvedClientId,
          requestType: requestType,
          payload: payload,
          createdAt: now,
        );

        await _saveWebItem(item);
        return id;
      });
    }

    final db = await database;

    return db.insert(tableOfflineQueue, {
      'client_id': resolvedClientId,
      'request_type': requestType,
      'payload': payload,
      'status': OfflineItemStatus.pending.name,
      'created_at': now.toIso8601String(),
      'retry_count': 0,
      'next_retry_at': null,
      'last_error': null,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<OfflineItem> insertOfflineItem(OfflineItem item) async {
    final id = await addToQueue(
      requestType: item.requestType,
      payload: item.payload,
      clientId: item.clientId.isEmpty ? null : item.clientId,
      createdAt: item.createdAt,
    );

    if (id == 0) {
      throw StateError('Offline item could not be inserted.');
    }

    final items = await getAllItems();
    return items.firstWhere((entry) => entry.id == id);
  }

  Future<List<OfflineItem>> getPendingItemsInOrder() async {
    if (kIsWeb) {
      final items = await _getWebItems();
      return items
          .where(
            (item) =>
                item.status == OfflineItemStatus.pending ||
                item.status == OfflineItemStatus.failed,
          )
          .toList();
    }

    final db = await database;
    final rows = await db.query(
      tableOfflineQueue,
      where: 'status IN (?, ?)',
      whereArgs: [
        OfflineItemStatus.pending.name,
        OfflineItemStatus.failed.name,
      ],
      orderBy: 'created_at ASC, id ASC',
    );

    return rows.map(OfflineItem.fromMap).toList();
  }

  Future<List<OfflineItem>> getAllItems() async {
    if (kIsWeb) return _getWebItems();

    final db = await database;
    final rows = await db.query(
      tableOfflineQueue,
      orderBy: 'created_at ASC, id ASC',
    );

    return rows.map(OfflineItem.fromMap).toList();
  }

  Future<List<OfflineItem>> getOfflineItems({
    OfflineItemType? type,
    String? status = 'pending',
  }) async {
    final items = await getAllItems();

    return items.where((item) {
      if (type != null) {
        final matchesType = type == OfflineItemType.roadReport
            ? item.requestType == 'road_report' ||
                  item.requestType == 'blocked_road'
            : item.requestType == type.value;

        if (!matchesType) return false;
      }
      if (status != null && item.status.name != status) return false;
      return true;
    }).toList();
  }

  Future<void> recoverStuckSyncingItems() async {
    if (kIsWeb) {
      await _runWebMutation<void>(() async {
        final items = await _getWebItems();

        for (final item in items) {
          if (item.id != null && item.status == OfflineItemStatus.syncing) {
            await _saveWebItem(
              item.copyWith(status: OfflineItemStatus.pending),
            );
          }
        }
      });
      return;
    }

    final db = await database;
    await db.update(
      tableOfflineQueue,
      {'status': OfflineItemStatus.pending.name},
      where: 'status = ?',
      whereArgs: [OfflineItemStatus.syncing.name],
    );
  }

  Future<void> markSyncing(int id) async {
    await _updateItem(
      id,
      (item) => item.copyWith(status: OfflineItemStatus.syncing),
    );
  }

  Future<void> markSynced(int id) async {
    await _updateItem(
      id,
      (item) => item.copyWith(
        status: OfflineItemStatus.synced,
        clearNextRetryAt: true,
        clearLastError: true,
      ),
    );
  }

  Future<void> markFailed({
    required int id,
    required int retryCount,
    required DateTime nextRetryAt,
    required String errorMessage,
  }) async {
    await _updateItem(
      id,
      (item) => item.copyWith(
        status: OfflineItemStatus.failed,
        retryCount: retryCount,
        nextRetryAt: nextRetryAt,
        lastError: errorMessage,
      ),
    );
  }

  Future<void> _updateItem(
    int id,
    OfflineItem Function(OfflineItem) update,
  ) async {
    if (kIsWeb) {
      await _runWebMutation<void>(() async {
        final items = await _getWebItems();

        for (final item in items) {
          if (item.id == id) {
            await _saveWebItem(update(item));
            return;
          }
        }
      });
      return;
    }

    final db = await database;
    final rows = await db.query(
      tableOfflineQueue,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (rows.isEmpty) return;

    final updated = update(OfflineItem.fromMap(rows.first));

    await db.update(
      tableOfflineQueue,
      updated.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteOfflineItem(int id) async {
    if (kIsWeb) {
      return _runWebMutation<int>(() async {
        final preferences = await SharedPreferences.getInstance();
        final key = '$_webQueuePrefix$id';
        final raw = preferences.get(key);

        if (raw == null) return 0;
        if (raw is! String) {
          throw StateError('The web queue item is unreadable.');
        }

        final item = OfflineItem.fromMap(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (item.status == OfflineItemStatus.syncing) return 0;

        final removed = await preferences.remove(key);
        if (!removed) {
          throw StateError('The web queue item could not be removed.');
        }
        return 1;
      });
    }

    final db = await database;
    return db.delete(
      tableOfflineQueue,
      where: 'id = ? AND status != ?',
      whereArgs: [id, OfflineItemStatus.syncing.name],
    );
  }

  Future<int> clearAllOfflineItems() async {
    if (kIsWeb) {
      return _runWebMutation<int>(() async {
        final preferences = await SharedPreferences.getInstance();
        var deleted = 0;

        for (final item in await _getWebItems()) {
          if (item.id != null && item.status != OfflineItemStatus.syncing) {
            final removed = await preferences.remove(
              '$_webQueuePrefix${item.id}',
            );
            if (!removed) {
              throw StateError('A web queue item could not be removed.');
            }
            deleted++;
          }
        }

        return deleted;
      });
    }

    final db = await database;
    return db.delete(
      tableOfflineQueue,
      where: 'status != ?',
      whereArgs: [OfflineItemStatus.syncing.name],
    );
  }
  // ---------------------------------------------------------------------
  // RQF-385: first responder case cache (assigned + nearby).
  // Uses ResponderCaseCache (SharedPreferences), so it works on Android and
  // on Chrome, and it is already cleared on logout by SessionService.
  // ---------------------------------------------------------------------

  /// Saves the responder's assigned and nearby cases. A nearby case that is
  /// also assigned is kept only in the assigned list. Returns false when the
  /// write was skipped because the account changed or is signing out.
  Future<bool> saveResponderCases({
    required String userId,
    required List<Map<String, dynamic>> assigned,
    required List<Map<String, dynamic>> nearby,
    DateTime? cachedAt,
  }) {
    final time = (cachedAt ?? DateTime.now()).toUtc().toIso8601String();
    final assignedIds = <String>{};
    final rows = <Map<String, dynamic>>[];

    for (final row in assigned) {
      final id = row['id']?.toString();
      if (id == null || id.isEmpty || !assignedIds.add(id)) continue;
      rows.add({
        ...row,
        caseGroupKey: caseGroupAssigned,
        caseCachedAtKey: time,
      });
    }

    final nearbyIds = <String>{};
    for (final row in nearby) {
      final id = row['id']?.toString();
      if (id == null ||
          id.isEmpty ||
          assignedIds.contains(id) ||
          !nearbyIds.add(id)) {
        continue;
      }
      rows.add({
        ...row,
        caseGroupKey: caseGroupNearby,
        caseCachedAtKey: time,
      });
    }

    return _caseCache.save(userId, rows);
  }

  /// Reads the cached cases of [userId]. Returns an empty snapshot when
  /// nothing is cached or the cache belongs to another account.
  Future<ResponderCasesSnapshot> readResponderCases(String userId) async {
    if (userId.trim().isEmpty) return ResponderCasesSnapshot.empty;

    final rows = await _caseCache.read(userId);
    if (rows.isEmpty) return ResponderCasesSnapshot.empty;

    final assigned = <Map<String, dynamic>>[];
    final nearby = <Map<String, dynamic>>[];
    DateTime? cachedAt;

    for (final row in rows) {
      final time = DateTime.tryParse('${row[caseCachedAtKey] ?? ''}');
      if (time != null && (cachedAt == null || time.isAfter(cachedAt))) {
        cachedAt = time;
      }

      if (row[caseGroupKey] == caseGroupAssigned) {
        assigned.add(row);
      } else if (row[caseGroupKey] == caseGroupNearby) {
        nearby.add(row);
      }
    }

    return ResponderCasesSnapshot(
      assigned: assigned,
      nearby: nearby,
      cachedAt: cachedAt,
    );
  }

  // ---------------------------------------------------------------------
  // RQF-385: Last Sync time, one value per account.
  // ---------------------------------------------------------------------

  Future<void> saveLastSyncAt(String userId, DateTime time) async {
    if (userId.trim().isEmpty) return;

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      '$_lastSyncPrefix$userId',
      time.toUtc().toIso8601String(),
    );
  }

  Future<DateTime?> readLastSyncAt(String userId) async {
    if (userId.trim().isEmpty) return null;

    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString('$_lastSyncPrefix$userId');
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------
  // RQF-437: households of the manager's shelter, for offline lookup.
  // Browser storage on Chrome and SharedPreferences on Android, like the
  // RQF-385 case cache.
  // ---------------------------------------------------------------------

  /// Replaces the saved households of [userId] with [rows] from the server.
  Future<bool> saveShelterHouseholds({
    required String userId,
    required List<Map<String, dynamic>> rows,
    DateTime? cachedAt,
  }) => _writeShelterHouseholds(
    userId,
    (_) => {
      'cached_at': (cachedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'rows': {
        for (final row in rows)
          ?Household.parseCode(row['household_code'] as String?): row,
      },
    },
  );

  /// Adds or updates one household, for example after an online scan.
  Future<bool> rememberShelterHousehold(
    String userId,
    Household household, {
    required bool checkedIn,
  }) => _writeShelterHouseholds(userId, (saved) {
    final rows = Map<String, dynamic>.from(saved['rows'] as Map? ?? const {});
    rows[household.code] = {
      'household_code': household.code,
      'full_name': household.residentName,
      'people_count': household.peopleCount,
      'elderly': household.elderly,
      'adults': household.adults,
      'children': household.children,
      'infants': household.infants,
      'disabled': household.disabled,
      'medical_notes': household.medicalNotes,
      'mobility_notes': household.mobilityNotes,
      'already_checked_in': checkedIn,
    };
    return {...saved, 'rows': rows};
  });

  Future<bool> _writeShelterHouseholds(
    String userId,
    Map<String, dynamic> Function(Map<String, dynamic> saved) change,
  ) {
    if (userId.trim().isEmpty) return Future.value(false);
    final generation = SessionWork.generation;

    // One write at a time, and none after the manager signs out.
    return _runWebMutation(
      () => SessionWork.write(generation, () async {
        final preferences = await SharedPreferences.getInstance();
        final key = '$_shelterHouseholdsPrefix$userId';
        final saved = _decodeMap(preferences.getString(key));
        await preferences.setString(key, jsonEncode(change(saved)));
      }, userId: userId),
    );
  }

  Future<ShelterHouseholdsSnapshot> readShelterHouseholds(String userId) async {
    if (userId.trim().isEmpty) return ShelterHouseholdsSnapshot.empty;

    final preferences = await SharedPreferences.getInstance();
    final saved = _decodeMap(
      preferences.getString('$_shelterHouseholdsPrefix$userId'),
    );
    final households = <String, Household>{};

    for (final row in (saved['rows'] as Map? ?? const {}).values) {
      try {
        final household = Household.fromJson(
          Map<String, dynamic>.from(row as Map),
        );
        households[household.code] = household;
      } catch (_) {
        // Skip a damaged row and keep the others.
      }
    }

    return ShelterHouseholdsSnapshot(
      households: households,
      cachedAt: DateTime.tryParse('${saved['cached_at'] ?? ''}'),
    );
  }

  static Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  // ---------------------------------------------------------------------
  // RQF-437: queued shelter items that the server refused.
  // ---------------------------------------------------------------------

  Future<void> saveShelterConflicts(
    String userId,
    List<Map<String, dynamic>> conflicts,
  ) async {
    if (userId.trim().isEmpty) return;

    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      '$_shelterConflictsPrefix$userId',
      jsonEncode(conflicts),
    );
    if (!saved) throw StateError('The check-in conflict could not be saved.');
  }

  Future<List<Map<String, dynamic>>> readShelterConflicts(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString('$_shelterConflictsPrefix$userId');
    if (raw == null) return [];

    try {
      return (jsonDecode(raw) as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
