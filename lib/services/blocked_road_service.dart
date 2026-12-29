import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/blocked_road.dart';
import 'session_work.dart';

/// RQF-450: the verified blocked roads saved on this phone.
typedef CachedRoads = ({List<BlockedRoad> roads, DateTime updatedAt});

class BlockedRoadService {
  Stream<List<BlockedRoad>> getVerifiedRoads() {
    final generation = SessionWork.generation;

    return Supabase.instance.client
        .from('blocked_roads')
        .stream(primaryKey: ['id'])
        .eq('status', 'verified')
        .order('verified_at', ascending: false)
        .map((data) => data.map((json) => BlockedRoad.fromJson(json)).toList())
        .asyncMap((roads) async {
          await BlockedRoadCache.save(generation, roads);
          return roads;
        });
  }
}

/// RQF-450: keeps the verified roads for offline use.
class BlockedRoadCache {
  const BlockedRoadCache._();

  /// Keys that start with "resident_last_" are deleted at sign-out.
  static const _cacheKey = 'resident_last_blocked_roads';

  /// Keeps the list for offline use, with the time.
  static Future<void> save(int generation, List<BlockedRoad> roads) async {
    try {
      await SessionWork.write(generation, () async {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(
          _cacheKey,
          jsonEncode({
            'updated_at': DateTime.now().toUtc().toIso8601String(),
            'roads': [for (final road in roads) road.toJson()],
          }),
        );
      });
    } catch (_) {
      // Live information stays usable when it cannot be saved.
    }
  }

  /// The last saved list, or null when nothing is saved.
  static Future<CachedRoads?> read() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_cacheKey);
      if (raw == null) return null;

      final saved = jsonDecode(raw) as Map<String, dynamic>;
      return (
        roads: [
          for (final row in saved['roads'] as List)
            BlockedRoad.fromJson(Map<String, dynamic>.from(row as Map)),
        ],
        updatedAt: DateTime.parse(saved['updated_at'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}
