// ResQFlood | Shelter Manager | RQF-434: intake forecast and redirect
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

class OverflowSuggestion {
  const OverflowSuggestion({
    required this.id,
    required this.name,
    required this.available,
  });

  final String id;
  final String name;
  final int available;

  factory OverflowSuggestion.fromJson(Map<String, dynamic> json) =>
      OverflowSuggestion(
        id: json['id'] as String,
        name: json['name'] as String,
        available: (json['available'] as num).toInt(),
      );
}

class IntakeForecast {
  const IntakeForecast({
    required this.shelterId,
    required this.capacity,
    required this.currentOccupancy,
    required this.arrivalsPerHour,
    required this.hoursUntilFull,
    required this.source,
    required this.summary,
    required this.suggestedOverflow,
    this.redirectTo,
    this.redirectName,
  });

  final String shelterId;
  final int capacity;
  final int currentOccupancy;
  final double arrivalsPerHour;
  final double? hoursUntilFull;

  /// 'ai' or 'trend_rule'.
  final String source;
  final String summary;
  final OverflowSuggestion? suggestedOverflow;

  /// Shelter that arrivals are being sent to now, or null.
  final String? redirectTo;
  final String? redirectName;

  factory IntakeForecast.fromJson(Map<String, dynamic> json) => IntakeForecast(
    shelterId: json['shelter_id'] as String,
    capacity: (json['capacity'] as num?)?.toInt() ?? 0,
    currentOccupancy: (json['current_occupancy'] as num?)?.toInt() ?? 0,
    arrivalsPerHour: (json['arrivals_per_hour'] as num?)?.toDouble() ?? 0,
    hoursUntilFull: (json['hours_until_full'] as num?)?.toDouble(),
    source: json['source'] as String? ?? 'trend_rule',
    summary: json['summary'] as String? ?? '',
    suggestedOverflow: json['suggested_overflow'] == null
        ? null
        : OverflowSuggestion.fromJson(
            Map<String, dynamic>.from(json['suggested_overflow'] as Map),
          ),
    redirectTo: json['redirect_to'] as String?,
    redirectName: json['redirect_name'] as String?,
  );
}

class IntakeForecastService {
  IntakeForecastService({SupabaseClient? client}) : _override = client;

  final SupabaseClient? _override;

  SupabaseClient get _client => _override ?? Supabase.instance.client;

  static const windowHours = 3;

  /// The Edge Function, or the trend rule on this phone when it fails.
  Future<IntakeForecast> fetchForecast({required String shelterId}) async {
    try {
      final res = await _client.functions.invoke(
        'intake_forecast',
        body: {'shelter_id': shelterId, 'window_hours': windowHours},
      );
      return IntakeForecast.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (_) {
      final shelters = await _client
          .from('shelters')
          .select(
            'id, name, capacity, current_occupancy, status, redirect_to, '
            'latitude, longitude',
          );
      final since = DateTime.now().toUtc().subtract(
        const Duration(hours: windowHours),
      );
      final logs = await _client
          .from('arrival_logs')
          .select('people_count')
          .eq('shelter_id', shelterId)
          .gte('arrived_at', since.toIso8601String());
      return trendForecast(
        shelterId: shelterId,
        shelters: shelters,
        arrivals: logs.fold<int>(
          0,
          (sum, row) => sum + (row['people_count'] as num).toInt(),
        ),
      );
    }
  }

  /// The rule: arrivals per hour over the last [windowHours] hours.
  static IntakeForecast trendForecast({
    required String shelterId,
    required List<Map<String, dynamic>> shelters,
    required int arrivals,
  }) {
    final shelter = shelters.firstWhere((row) => row['id'] == shelterId);
    final capacity = (shelter['capacity'] as num).toInt();
    final occupancy = (shelter['current_occupancy'] as num).toInt();
    final remaining = max(capacity - occupancy, 0);
    final rate = double.parse((arrivals / windowHours).toStringAsFixed(2));
    final double? hours = remaining == 0
        ? 0
        : rate > 0
        ? double.parse((remaining / rate).toStringAsFixed(1))
        : null;
    final redirectTo = shelter['redirect_to'] as String?;

    return IntakeForecast(
      shelterId: shelterId,
      capacity: capacity,
      currentOccupancy: occupancy,
      arrivalsPerHour: rate,
      hoursUntilFull: hours,
      source: 'trend_rule',
      summary: remaining == 0
          ? 'The shelter is full.'
          : hours == null
          ? 'No arrivals in the last $windowHours hours.'
          : 'At this rate the shelter is full in about $hours hour(s).',
      suggestedOverflow: pickOverflow(shelter, shelters),
      redirectTo: redirectTo,
      redirectName:
          shelters.where((row) => row['id'] == redirectTo).firstOrNull?['name']
              as String?,
    );
  }

  /// The nearest other shelter that is open, has places and is not itself
  /// diverting arrivals.
  static OverflowSuggestion? pickOverflow(
    Map<String, dynamic> own,
    List<Map<String, dynamic>> all,
  ) {
    int free(Map<String, dynamic> row) =>
        (row['capacity'] as num).toInt() -
        (row['current_occupancy'] as num).toInt();
    double distance(Map<String, dynamic> row) {
      final north = (row['latitude'] as num) - (own['latitude'] as num);
      final east =
          ((row['longitude'] as num) - (own['longitude'] as num)) *
          cos((own['latitude'] as num) * pi / 180);
      return (north * north + east * east).toDouble();
    }

    final open =
        all
            .where(
              (row) =>
                  row['id'] != own['id'] &&
                  (row['status'] == 'open' || row['status'] == 'nearly_full') &&
                  row['redirect_to'] == null &&
                  free(row) > 0,
            )
            .toList()
          ..sort((a, b) => distance(a).compareTo(distance(b)));
    if (open.isEmpty) return null;
    return OverflowSuggestion(
      id: open.first['id'] as String,
      name: open.first['name'] as String,
      available: free(open.first),
    );
  }

  /// Diverts new arrivals of the manager's own shelter and notifies command.
  /// The database does both in one step. Throws with a short message.
  Future<void> redirectArrivals({required String toShelterId}) async {
    try {
      await _client.rpc(
        'redirect_arrivals',
        params: {'p_to_shelter': toShelterId},
      );
    } on PostgrestException catch (error) {
      throw Exception(
        error.code == 'P0001' || error.code == '42501'
            ? error.message
            : 'Could not redirect arrivals. Please try again.',
      );
    }
  }
}
