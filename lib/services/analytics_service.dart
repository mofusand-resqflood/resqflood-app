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
