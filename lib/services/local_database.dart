import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

class LocalDatabase {
  LocalDatabase._();

  static final LocalDatabase instance = LocalDatabase._();

  static Database? _database;
  static Future<Database>? _opening;

  static const _webQueuePrefix = 'rqf307.offline_queue.item.';
  static const _webNextIdKey = 'rqf307.offline_queue.next_id';

  Future<void> _webWrites = Future<void>.value();

  Future<T> _serializeWeb<T>(Future<T> Function() action) {
    final result = _webWrites.then((_) => action());

    _webWrites = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );

    return result;
  }

  Future<Database> get database async {
    if (kIsWeb) {
      throw UnsupportedError('SQLite is unavailable on web.');
    }

    if (_database != null) return _database!;

    _opening ??= _open();

    try {
      _database = await _opening!;
      return _database!;
    } finally {
      _opening = null;
    }
  }

  Future<Database> _open() async {
    final directory = await getDatabasesPath();

    return openDatabase(
      join(directory, 'resqflood.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE offline_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            request_type TEXT NOT NULL,
            payload TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'pending',
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
  }

  Future<int> addToQueue({
    required String requestType,
    required String payload,
  }) async {
    final values = <String, Object?>{
      'request_type': requestType,
      'payload': payload,
      'status': 'pending',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (!kIsWeb) {
      return (await database).insert('offline_queue', values);
    }

    return _serializeWeb(() async {
      final preferences = await SharedPreferences.getInstance();
      final id = preferences.getInt(_webNextIdKey) ?? 1;

      if (!await preferences.setInt(_webNextIdKey, id + 1)) {
        throw StateError('Could not allocate local queue ID.');
      }

      final saved = await preferences.setString(
        '$_webQueuePrefix$id',
        jsonEncode({'id': id, ...values}),
      );

      if (!saved) {
        throw StateError('Could not save request on this device.');
      }

      return id;
    });
  }

  Future<List<Map<String, dynamic>>> readQueued() async {
    if (!kIsWeb) {
      final rows = await (await database).query(
        'offline_queue',
        where: 'status = ?',
        whereArgs: ['pending'],
        orderBy: 'id ASC',
      );

      return rows.map((row) => Map<String, dynamic>.from(row)).toList();
    }

    final preferences = await SharedPreferences.getInstance();
    final rows = <Map<String, dynamic>>[];

    for (final key in preferences.getKeys()) {
      if (!key.startsWith(_webQueuePrefix)) continue;

      try {
        final raw = preferences.getString(key);
        if (raw == null) continue;

        final row = Map<String, dynamic>.from(jsonDecode(raw) as Map);

        if (row['status'] == 'pending') {
          rows.add(row);
        }
      } catch (_) {
        // Preserve unreadable entries; do not silently delete user data.
      }
    }

    rows.sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));

    return rows;
  }

  Future<int> getQueuedCount() async {
    if (!kIsWeb) {
      final result = await (await database).rawQuery(
        'SELECT COUNT(*) AS total FROM offline_queue WHERE status = ?',
        ['pending'],
      );

      return Sqflite.firstIntValue(result) ?? 0;
    }

    return (await readQueued()).length;
  }

  Future<void> removeQueued(int id) async {
    if (!kIsWeb) {
      await (await database).delete(
        'offline_queue',
        where: 'id = ?',
        whereArgs: [id],
      );
      return;
    }

    await _serializeWeb(() async {
      final preferences = await SharedPreferences.getInstance();

      if (!await preferences.remove('$_webQueuePrefix$id')) {
        throw StateError('Could not clear the local queue entry.');
      }
    });
  }
}
