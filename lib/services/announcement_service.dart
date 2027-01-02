import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/announcement.dart';
import 'session_work.dart';

class AnnouncementService {
  static const _cacheKey = 'cached_latest_announcement';

  Stream<List<Announcement>> getLatestAnnouncements() {
    final generation = SessionWork.generation;

    return Supabase.instance.client
        .from('announcements')
        .stream(primaryKey: ['id'])
        .order('published_at', ascending: false)
        .limit(20)
        .map((rows) => rows.where(isVisible).take(3).toList())
        .asyncMap((data) async {
          if (!SessionWork.allows(generation)) {
            return <Announcement>[];
          }

          final announcements = data
              .map((json) => Announcement.fromJson(json))
              .toList();

          if (announcements.isNotEmpty) {
            try {
              await _cacheLatestAnnouncement(
                announcements.first,
                generation,
              );
            } catch (error) {
              debugPrint('Announcement cache write failed: $error');
            }
          }

          return SessionWork.allows(generation)
              ? announcements
              : <Announcement>[];
        });
  }

  /// Only published announcements that have not expired.
  static bool isVisible(Map<String, dynamic> row, [DateTime? at]) {
    final now = at ?? DateTime.now();
    final published = DateTime.tryParse('${row['published_at'] ?? ''}');
    final expires = DateTime.tryParse('${row['expires_at'] ?? ''}');
    return row['is_published'] != false &&
        (published == null || !published.isAfter(now)) &&
        (expires == null || expires.isAfter(now));
  }

  Future<void> _cacheLatestAnnouncement(
    Announcement announcement,
    int generation,
  ) async {
    await SessionWork.write(generation, () async {
      final prefs = await SharedPreferences.getInstance();

      if (!await prefs.setString(
        _cacheKey,
        jsonEncode(announcement.toJson()),
      )) {
        throw StateError('Failed to save announcement cache.');
      }
    });
  }

  Future<Announcement?> getCachedAnnouncement() async {
    try {
      final generation = SessionWork.generation;
      final prefs = await SharedPreferences.getInstance();

      if (!SessionWork.allows(generation)) return null;

      final jsonString = prefs.getString(_cacheKey);
      if (jsonString == null || jsonString.isEmpty) return null;

      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) return null;

      return Announcement.fromJson(decoded);
    } catch (error) {
      debugPrint('Announcement cache read failed: $error');
      return null;
    }
  }
}
