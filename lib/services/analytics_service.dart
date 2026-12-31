import 'package:supabase_flutter/supabase_flutter.dart';

/// Aggregate activity figures for the signed-in responder's station.
class StationActivitySummary {
  const StationActivitySummary({
    required this.stationId,
    required this.receivedCount,
    required this.completedCount,
    required this.unassignedCount,
    required this.pendingCount,
    required this.offlineOriginCount,
    required this.smsCount,
    required this.offlineSyncCount,
    this.unlinkedCount = 0,
  });

  final String stationId;
  final int receivedCount;
  final int completedCount;
  final int unassignedCount;
  final int pendingCount;
  final int offlineOriginCount;
  final int smsCount;
  final int offlineSyncCount;
  final int unlinkedCount;

  factory StationActivitySummary.fromJson(Map<String, dynamic> json) {
    int readCount(String key) {
      final value = json[key];
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    return StationActivitySummary(
      stationId: json['station_id']?.toString() ?? '',
      receivedCount: readCount('received_count'),
      completedCount: readCount('completed_count'),
      unassignedCount: readCount('unassigned_count'),
      pendingCount: readCount('pending_count'),
      offlineOriginCount: readCount('offline_origin_count'),
      smsCount: readCount('sms_count'),
      offlineSyncCount: readCount('offline_sync_count'),
      unlinkedCount: readCount('unlinked_count'),
    );
  }
}

/// RQF-341: active and reopened roads of one district, category, depth or
/// trend. The label is a database value, or "unknown".
typedef FloodedRoadGroup = ({String label, int active, int reopened});

/// RQF-341: verified and official flooded roads.
class FloodedRoadStats {
  const FloodedRoadStats({
    this.active = 0,
    this.reopened = 0,
    this.byDistrict = const [],
    this.byCategory = const [],
    this.byDepth = const [],
    this.byTrend = const [],
    this.floodedToReceded,
    this.recededToReopened,
    this.floodedToReopened,
  });

  final int active;
  final int reopened;
  final List<FloodedRoadGroup> byDistrict;
  final List<FloodedRoadGroup> byCategory;
  final List<FloodedRoadGroup> byDepth;
  final List<FloodedRoadGroup> byTrend;

  /// Average times. Null when no road reached that stage yet.
  final Duration? floodedToReceded;
  final Duration? recededToReopened;
  final Duration? floodedToReopened;

  bool get isEmpty => active + reopened == 0;

  factory FloodedRoadStats.fromJson(Map<String, dynamic> json) {
    int count(Object? value) => value is num ? value.toInt() : 0;
    Duration? minutes(String key) {
      final value = json[key];
      return value is num ? Duration(minutes: value.round()) : null;
    }

    List<FloodedRoadGroup> groups(String key) => [
      for (final row in json[key] as List? ?? const [])
        (
          label: '${(row as Map)['label']}',
          active: count(row['active']),
          reopened: count(row['reopened']),
        ),
    ];

    return FloodedRoadStats(
      active: count(json['active']),
      reopened: count(json['reopened']),
      byDistrict: groups('by_district'),
      byCategory: groups('by_category'),
      byDepth: groups('by_depth'),
      byTrend: groups('by_trend'),
      floodedToReceded: minutes('flooded_to_receded_minutes'),
      recededToReopened: minutes('receded_to_reopened_minutes'),
      floodedToReopened: minutes('flooded_to_reopened_minutes'),
    );
  }

  /// Readable name of a group label.
  static String labelOf(String value) => switch (value) {
    'FT' => 'Federal (FT)',
    'J' => 'State (J)',
    'ankle' => 'Ankle',
    'knee' => 'Knee',
    'waist' => 'Waist',
    'above_waist' => 'Above waist',
    'rising' => 'Rising',
    'stable' => 'Stable',
    'receding' => 'Receding',
    'unknown' => 'Not recorded',
    _ => value,
  };

  /// "45 min", "3 h 05 min", "2 d 4 h", or "no data yet".
  static String durationLabel(Duration? time) {
    if (time == null) return 'no data yet';
    if (time.inHours < 1) return '${time.inMinutes} min';
    if (time.inDays < 1) {
      final minutes = '${time.inMinutes % 60}'.padLeft(2, '0');
      return '${time.inHours} h $minutes min';
    }
    return '${time.inDays} d ${time.inHours % 24} h';
  }
}

class AreaPerformance {
  const AreaPerformance({
    required this.zone,
    required this.received,
    required this.active,
    required this.resolved,
    this.medianAckMinutes,
  });

  final String zone;
  final int received;
  final int active;
  final int resolved;
  final double? medianAckMinutes;

  factory AreaPerformance.fromJson(Map<String, dynamic> json) {
    return AreaPerformance(
      zone: json['zone']?.toString() ?? 'Unspecified zone',
      received: (json['received'] as num?)?.toInt() ?? 0,
      active: (json['active'] as num?)?.toInt() ?? 0,
      resolved: (json['resolved'] as num?)?.toInt() ?? 0,
      medianAckMinutes: (json['median_ack_minutes'] as num?)?.toDouble(),
    );
  }
}

class TeamPerformance {
  const TeamPerformance({
    required this.teamId,
    required this.teamName,
    required this.resolvedCases,
    this.medianArrivalMinutes,
    required this.currentLoad,
  });

  final String teamId;
  final String teamName;
  final int resolvedCases;
  final double? medianArrivalMinutes;
  final int currentLoad;

  factory TeamPerformance.fromJson(Map<String, dynamic> json) {
    return TeamPerformance(
      teamId: json['team_id']?.toString() ?? '',
      teamName: json['team_name']?.toString() ?? 'Unnamed team',
      resolvedCases: (json['resolved_cases'] as num?)?.toInt() ?? 0,
      medianArrivalMinutes: (json['median_arrival_minutes'] as num?)
          ?.toDouble(),
      currentLoad: (json['current_load'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Retrieves station-scoped aggregate figures through protected RPCs.
class AnalyticsService {
  AnalyticsService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// RQF-341: figures of all verified flooded roads. Null when the account is
  /// not an approved responder.
  Future<FloodedRoadStats?> getFloodedRoadStats() async {
    final dynamic response = await _client.rpc('get_flooded_road_stats');
    return response is Map
        ? FloodedRoadStats.fromJson(Map<String, dynamic>.from(response))
        : null;
  }

  Future<StationActivitySummary?> getMyStationActivitySummary() async {
    final dynamic response = await _client.rpc(
      'get_my_station_activity_summary',
    );

    if (response == null) return null;

    if (response is Map) {
      return StationActivitySummary.fromJson(
        Map<String, dynamic>.from(response),
      );
    }

    if (response is List) {
      if (response.isEmpty) return null;
      final first = response.first;
      if (first is! Map) {
        throw const FormatException(
          'The station activity response has an invalid format.',
        );
      }
      return StationActivitySummary.fromJson(Map<String, dynamic>.from(first));
    }

    throw const FormatException(
      'The station activity response has an invalid format.',
    );
  }

  Future<List<AreaPerformance>> getMyStationAreaPerformance({
    String range = 'today',
  }) async {
    _validateRange(range);

    final result = await _client.rpc(
      'get_my_station_area_performance',
      params: {'p_range': range},
    );

    return _parseRows(result, AreaPerformance.fromJson);
  }

  Future<List<TeamPerformance>> getMyStationTeamPerformance({
    String range = 'today',
  }) async {
    _validateRange(range);

    final result = await _client.rpc(
      'get_my_station_team_performance',
      params: {'p_range': range},
    );

    return _parseRows(result, TeamPerformance.fromJson);
  }

  void _validateRange(String range) {
    if (range != 'today' && range != 'this_shift') {
      throw ArgumentError.value(
        range,
        'range',
        'Expected today or this_shift.',
      );
    }
  }

  List<T> _parseRows<T>(
    dynamic result,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (result is! List) {
      throw const FormatException(
        'The analytics RPC returned an unexpected response.',
      );
    }

    return result.map((row) {
      if (row is! Map) {
        throw const FormatException(
          'The analytics RPC returned an invalid row.',
        );
      }

      return fromJson(Map<String, dynamic>.from(row));
    }).toList();
  }
}
