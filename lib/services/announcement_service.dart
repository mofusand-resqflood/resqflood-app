
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/announcement.dart';

class AnnouncementService {
  static const _cacheKey = 'cached_latest_announcement';

  /// Streams the latest 3 announcements from Supabase.
  Stream<List<Announcement>> getLatestAnnouncements() {
    return Supabase.instance.client
        .from('announcements')
        .stream(primaryKey: ['id'])
        .order('published_at', ascending: false)
        .limit(3)
        .asyncMap((data) async {
          final announcements = data
              .map((json) => Announcement.fromJson(json))
              .toList();

          // Cache the latest announcement for offline use.
          // Cache failure must not interrupt live announcements.
          if (announcements.isNotEmpty) {
            try {
              await _cacheLatestAnnouncement(announcements.first);
            } catch (error) {
              debugPrint('Announcement cache write failed: $error');
            }
          }

          return announcements;
        });
  }

  /// Saves the latest announcement to local storage.
  Future<void> _cacheLatestAnnouncement(
    Announcement announcement,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = jsonEncode(announcement.toJson());

    final saved = await prefs.setString(_cacheKey, jsonString);

    if (!saved) {
      throw Exception('Failed to save announcement cache.');
    }
  }

  /// Retrieves the cached announcement for offline use.
  Future<Announcement?> getCachedAnnouncement() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_cacheKey);

      if (jsonString == null || jsonString.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(jsonString);

      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      return Announcement.fromJson(decoded);
    } catch (error) {
      debugPrint('Announcement cache read failed: $error');
      return null;
    }
  }
}
