import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'session_work.dart';

/// Disposable case snapshots, not the resident SOS outbox or authorization.
/// Case-list features should use this store instead of separate raw keys.
class ResponderCaseCache {
  static const keyPrefix = 'rqf.cases.v1.';

  String _key(String userId) => '$keyPrefix$userId';

  Future<bool> save(
    String userId,
    List<Map<String, dynamic>> cases,
  ) async {
    if (userId.trim().isEmpty) {
      throw ArgumentError.value(userId, 'userId');
    }

    final generation = SessionWork.generation;
    final encoded = jsonEncode({
      'version': 1,
      'owner_id': userId,
      'cases': cases,
    });

    return SessionWork.write(
      generation,
      () async {
        final preferences = await SharedPreferences.getInstance();

        if (!await preferences.setString(_key(userId), encoded)) {
          throw StateError('Case cache could not be saved.');
        }
      },
      userId: userId,
    );
  }

  Future<List<Map<String, dynamic>>> read(String userId) async {
    final generation = SessionWork.generation;
    if (!SessionWork.allows(generation, userId: userId)) return [];

    try {
      final preferences = await SharedPreferences.getInstance();
      if (!SessionWork.allows(generation, userId: userId)) return [];

      final raw = preferences.getString(_key(userId));
      if (raw == null) return [];

      final decoded = jsonDecode(raw);

      if (decoded is! Map ||
          decoded['version'] != 1 ||
          decoded['owner_id'] != userId ||
          decoded['cases'] is! List) {
        return [];
      }

      return (decoded['cases'] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> clearAll() async {
    final preferences = await SharedPreferences.getInstance();

    final keys = preferences
        .getKeys()
        .where((key) => key.startsWith('rqf.cases.'))
        .toList();

    for (final key in keys) {
      if (!await preferences.remove(key)) {
        throw StateError('Case cache cleanup failed.');
      }
    }
  }
}
