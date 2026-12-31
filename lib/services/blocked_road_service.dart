import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/blocked_road.dart';
import '../models/road_status.dart';
import 'offline_queue_service.dart';
import 'session_work.dart';

/// RQF-341: the verified blocked roads saved on this phone.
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

/// RQF-341: keeps the verified roads for offline use.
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

/// RQF-341: the two one-tap answers of a resident.
enum RoadVote {
  stillFlooded('still_flooded'),
  waterReceded('water_receded');

  const RoadVote(this.code);

  final String code;
}

enum RoadVoteResult {
  counted,
  savedOffline,
  alreadyVoted,
  roadUpdated,
  refused,
}

/// RQF-341: a flooded road report close to a new report.
class NearbyFloodReport {
  const NearbyFloodReport({
    required this.id,
    required this.distanceMeters,
    this.roadName,
    this.isVerified = true,
    this.flood = const FloodRoadInfo(),
  });

  final String id;
  final double distanceMeters;

  /// Null for a report of another resident that is not verified yet.
  final String? roadName;
  final bool isVerified;
  final FloodRoadInfo flood;
}

/// RQF-341: resident votes and the 200 m duplicate check.
class RoadFeedbackService {
  RoadFeedbackService({
    String? Function()? userIdReader,
    Future<Object?> Function(String function, Map<String, dynamic> params)? rpc,
    Future<void> Function(Map<String, dynamic> payload)? offlineQueuer,
    Future<CachedRoads?> Function()? cachedRoads,
  }) : _readUserId = userIdReader ?? _currentUserId,
       _rpc = rpc ?? _callServer,
       _queue = offlineQueuer ?? OfflineQueueService.instance.queueRoadReport,
       _cachedRoads = cachedRoads ?? BlockedRoadCache.read;

  final String? Function() _readUserId;
  final Future<Object?> Function(String function, Map<String, dynamic> params)
  _rpc;
  final Future<void> Function(Map<String, dynamic> payload) _queue;
  final Future<CachedRoads?> Function() _cachedRoads;

  static const double duplicateRadiusMeters = 200;
  static const Duration _timeout = Duration(seconds: 8);

  /// Keys that start with "resident_last_" are deleted at sign-out.
  static const _votesKey = 'resident_last_road_votes';

  bool get isSignedIn => _readUserId() != null;

  String _voteKey(String roadId, DateTime? updatedAt) =>
      '${_readUserId()}|$roadId|${updatedAt?.millisecondsSinceEpoch}';

  /// Road updates that this resident already voted on from this phone.
  Future<Set<String>> _votes() async {
    final preferences = await SharedPreferences.getInstance();
    return {...?preferences.getStringList(_votesKey)};
  }

  Future<bool> hasVoted(String roadId, DateTime? updatedAt) async =>
      (await _votes()).contains(_voteKey(roadId, updatedAt));

  Future<void> _remember(String roadId, DateTime? updatedAt) async {
    final votes = (await _votes())..add(_voteKey(roadId, updatedAt));
    final preferences = await SharedPreferences.getInstance();
    // The newest 200 are enough. The server also refuses a second vote.
    await preferences.setStringList(
      _votesKey,
      votes.skip(votes.length > 200 ? votes.length - 200 : 0).toList(),
    );
  }

  /// One vote for each road update. Saved offline when there is no signal.
  Future<RoadVoteResult> vote({
    required String roadId,
    required String? roadName,
    required DateTime? updatedAt,
    required RoadVote vote,
  }) async {
    if (!isSignedIn) return RoadVoteResult.refused;
    if (await hasVoted(roadId, updatedAt)) return RoadVoteResult.alreadyVoted;

    final seenAt = updatedAt?.toUtc().toIso8601String();
    try {
      await _rpc('vote_flooded_road', {
        'p_road_id': roadId,
        'p_vote': vote.code,
        'p_seen_at': seenAt,
      }).timeout(_timeout);
    } on PostgrestException catch (error) {
      if (error.code == 'RD001') return RoadVoteResult.roadUpdated;
      if (error.code == 'RD002') {
        await _remember(roadId, updatedAt);
        return RoadVoteResult.alreadyVoted;
      }
      return RoadVoteResult.refused;
    } catch (_) {
      await _queue({
        'road_id': roadId,
        'road_name': ?roadName,
        'vote': vote.code,
        'seen_at': ?seenAt,
      });
      await _remember(roadId, updatedAt);
      return RoadVoteResult.savedOffline;
    }
    await _remember(roadId, updatedAt);
    return RoadVoteResult.counted;
  }

  /// The nearest flooded road report within 200 m that is not reopened, or
  /// null. Checks the server first and the saved list when that fails.
  Future<NearbyFloodReport?> findDuplicate(
    double latitude,
    double longitude,
  ) async {
    try {
      final rows = await _rpc('find_flooded_roads_near', {
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_radius_m': duplicateRadiusMeters.round(),
      }).timeout(_timeout);
      if (rows is List) {
        if (rows.isEmpty) return null;
        final row = Map<String, dynamic>.from(rows.first as Map);
        return NearbyFloodReport(
          id: '${row['id']}',
          distanceMeters: (row['distance_m'] as num).toDouble(),
          roadName: row['road_name'] as String?,
          isVerified: row['status'] == 'verified',
          flood: FloodRoadInfo.fromJson(row),
        );
      }
    } catch (_) {
      // Offline: use the saved list below.
    }

    final saved = await _cachedRoads();
    NearbyFloodReport? nearest;
    for (final road in saved?.roads ?? const <BlockedRoad>[]) {
      if (road.isHazard || road.flood.isReopened) continue;
      final metres = Geolocator.distanceBetween(
        latitude,
        longitude,
        road.latitude,
        road.longitude,
      );
      if (metres > duplicateRadiusMeters) continue;
      if (nearest != null && nearest.distanceMeters <= metres) continue;
      nearest = NearbyFloodReport(
        id: road.id,
        distanceMeters: metres,
        roadName: road.roadName,
        flood: road.flood,
      );
    }
    return nearest;
  }

  static String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static Future<Object?> _callServer(
    String function,
    Map<String, dynamic> params,
  ) => Supabase.instance.client.rpc(function, params: params);
}
