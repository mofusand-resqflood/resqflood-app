import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/road_status.dart';
import 'offline_queue_service.dart';

class RoadStatusService {
  // 1. Verify a resident report
  Future<void> verifyRoad(String roadId) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) throw Exception('User not logged in.');

    await Supabase.instance.client.from('blocked_roads').update({
      'status': 'verified',
      'verified_by': userId,
      'verified_at': DateTime.now().toIso8601String(),
    }).eq('id', roadId);
  }

  // 2. Report a new road (with offline fallback)
  Future<void> reportRoad({
    required String roadName,
    required String note,
    required String status,
    required String waterLevel,
    required String obstacle,
    required double lat,
    required double lng,
    String? photoUrl,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) throw Exception('User not logged in.');

    final payload = {
      'reporter_id': userId,
      'road_name': roadName,
      'note': note,
      'status': 'pending', // New reports from responders need dispatcher verification
      'water_level': waterLevel,
      'obstacle': obstacle,
      'latitude': lat,
      'longitude': lng,
      'photo_url': photoUrl,
    };

    try {
      await Supabase.instance.client.from('blocked_roads').insert(payload);
    } catch (e) {
      print("Saving road report to offline queue: $e");
      await OfflineQueueService.instance.queueRoadReport(payload);
      rethrow;
    }
  }

  // 3. Stream all roads for the map
  Stream<List<RoadStatus>> watchRoads() {
    return Supabase.instance.client
        .from('blocked_roads')
        .stream(primaryKey: ['id'])
        .map((data) => data.map((json) => RoadStatus.fromJson(json)).toList());
  }
}