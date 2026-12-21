import 'package:supabase_flutter/supabase_flutter.dart';

class TeamLocationSnapshot {
  const TeamLocationSnapshot({
    required this.teamId,
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.missionStatus,
  });

  final String teamId;
  final double latitude;
  final double longitude;
  final DateTime? recordedAt;
  final String? missionStatus;

  static double? _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static TeamLocationSnapshot? fromRow(Map<String, dynamic> row) {
    if (row['is_broadcasting'] != true) return null;

    final latitude = _parseDouble(row['latitude']);
    final longitude = _parseDouble(row['longitude']);

    if (latitude == null ||
        longitude == null ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return null;
    }

    return TeamLocationSnapshot(
      teamId: row['team_id']?.toString() ?? 'Unknown team',
      latitude: latitude,
      longitude: longitude,
      recordedAt: DateTime.tryParse(row['recorded_at']?.toString() ?? ''),
      missionStatus: row['mission_status']?.toString(),
    );
  }
}

class TeamLocationService {
  TeamLocationService._();

  static final TeamLocationService instance = TeamLocationService._();

  /// RQF-367: the latest position of every team that is broadcasting, for the
  /// Home operational map. The database only returns the teams this
  /// responder is allowed to see.
  Future<List<TeamLocationSnapshot>> loadBroadcastingTeams() async {
    final rows = await Supabase.instance.client
        .from('team_locations')
        .select()
        .eq('is_broadcasting', true);

    return rows
        .map(TeamLocationSnapshot.fromRow)
        .whereType<TeamLocationSnapshot>()
        .toList();
  }

  Stream<TeamLocationSnapshot?> watchResponderLocation(String requestId) {
    return Supabase.instance.client
        .from('team_locations')
        .stream(primaryKey: ['team_id'])
        .eq('request_id', requestId)
        .map(_latestBroadcast);
  }

  TeamLocationSnapshot? _latestBroadcast(List<Map<String, dynamic>> rows) {
    final locations = rows
        .map(TeamLocationSnapshot.fromRow)
        .whereType<TeamLocationSnapshot>()
        .toList();

    if (locations.isEmpty) return null;

    locations.sort((a, b) {
      final aTime = a.recordedAt;
      final bTime = b.recordedAt;

      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;

      return bTime.compareTo(aTime);
    });

    return locations.first;
  }
}
