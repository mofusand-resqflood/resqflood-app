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

  /// Requests that no station or team has yet, so no station counts them.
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

/// Retrieves station-scoped aggregate figures through the protected RPC.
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
}
