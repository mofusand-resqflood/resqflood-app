// ResQFlood | Shelter Manager | RQF-434: Intake forecast service
import 'package:supabase_flutter/supabase_flutter.dart';

class OverflowSuggestion {
  final String id;
  final String name;
  final int available;

  const OverflowSuggestion({
    required this.id,
    required this.name,
    required this.available,
  });

  factory OverflowSuggestion.fromJson(Map<String, dynamic> json) =>
      OverflowSuggestion(
        id: json['id'] as String,
        name: json['name'] as String,
        available: (json['available'] as num).toInt(),
      );
}

class IntakeForecast {
  final String shelterId;
  final String shelterName;
  final int capacity;
  final int currentOccupancy;
  final int remainingCapacity;
  final double arrivalsPerHour;
  final double? hoursUntilFull;
  final String source; // 'ai' or 'trend_rule'
  final String summary;
  final OverflowSuggestion? suggestedOverflow;
  final String? redirectTo;

  const IntakeForecast({
    required this.shelterId,
    required this.shelterName,
    required this.capacity,
    required this.currentOccupancy,
    required this.remainingCapacity,
    required this.arrivalsPerHour,
    required this.hoursUntilFull,
    required this.source,
    required this.summary,
    required this.suggestedOverflow,
    this.redirectTo,
  });

  factory IntakeForecast.fromJson(Map<String, dynamic> json) => IntakeForecast(
    shelterId: json['shelter_id'] as String,
    shelterName: json['shelter_name'] as String? ?? 'Shelter',
    capacity: (json['capacity'] as num?)?.toInt() ?? 0,
    currentOccupancy: (json['current_occupancy'] as num?)?.toInt() ?? 0,
    remainingCapacity: (json['remaining_capacity'] as num?)?.toInt() ?? 0,
    arrivalsPerHour: (json['arrivals_per_hour'] as num?)?.toDouble() ?? 0,
    hoursUntilFull: (json['hours_until_full'] as num?)?.toDouble(),
    source: json['source'] as String? ?? 'trend_rule',
    summary: json['summary'] as String? ?? '',
    suggestedOverflow: json['suggested_overflow'] != null
        ? OverflowSuggestion.fromJson(
      json['suggested_overflow'] as Map<String, dynamic>,
    )
        : null,
    redirectTo: json['redirect_to'] as String?,
  );
}

class IntakeForecastService {
  IntakeForecastService({SupabaseClient? client}) : _override = client;

  final SupabaseClient? _override;

  SupabaseClient get _client => _override ?? Supabase.instance.client;

  Future<IntakeForecast> fetchForecast({
    required String shelterId,
    int windowHours = 3,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'intake_forecast',
        body: {'shelter_id': shelterId, 'window_hours': windowHours},
      );
      if (res.data is Map<String, dynamic>) {
        return IntakeForecast.fromJson(res.data as Map<String, dynamic>);
      }
    } catch (_) {
      // Fall back to local trend rule below if Edge Function fails
    }

    return _fallbackTrendForecast(
      shelterId: shelterId,
      windowHours: windowHours,
    );
  }

  Future<IntakeForecast> _fallbackTrendForecast({
    required String shelterId,
    required int windowHours,
  }) async {
    final shelter = await _client
        .from('shelters')
        .select('id, name, capacity, current_occupancy, status, redirect_to')
        .eq('id', shelterId)
        .single();

    final capacity = (shelter['capacity'] as num?)?.toInt() ?? 0;
    final occupancy = (shelter['current_occupancy'] as num?)?.toInt() ?? 0;
    final remaining = (capacity - occupancy).clamp(0, capacity);

    final since = DateTime.now()
        .toUtc()
        .subtract(Duration(hours: windowHours))
        .toIso8601String();
    final logs = await _client
        .from('arrival_logs')
        .select('people_count')
        .eq('shelter_id', shelterId)
        .gte('arrived_at', since);

    final totalArrivals = (logs as List).fold<int>(
      0,
          (sum, row) =>
      sum + (((row as Map)['people_count'] as num?)?.toInt() ?? 1),
    );
    final rate = windowHours > 0 ? totalArrivals / windowHours : 0.0;
    final hours = remaining <= 0
        ? 0.0
        : (rate > 0
        ? double.parse((remaining / rate).toStringAsFixed(1))
        : null);

    final others = await _client
        .from('shelters')
        .select('id, name, capacity, current_occupancy, status')
        .neq('id', shelterId)
        .neq('status', 'full');

    OverflowSuggestion? overflow;
    int bestAvail = 0;
    for (final s in (others as List)) {
      final cap = (s['capacity'] as num?)?.toInt() ?? 0;
      final occ = (s['current_occupancy'] as num?)?.toInt() ?? 0;
      final avail = cap - occ;
      if (avail > bestAvail) {
        bestAvail = avail;
        overflow = OverflowSuggestion(
          id: s['id'] as String,
          name: s['name'] as String,
          available: avail,
        );
      }
    }

    final name = shelter['name'] as String? ?? 'Shelter';
    final summary = remaining <= 0
        ? '$name is at full capacity.'
        : rate > 0
        ? 'At ~${rate.toStringAsFixed(1)} arrivals/hr, estimated full in $hours hr(s).'
        : 'Arrival rate is currently 0/hr — shelter has available capacity.';

    return IntakeForecast(
      shelterId: shelterId,
      shelterName: name,
      capacity: capacity,
      currentOccupancy: occupancy,
      remainingCapacity: remaining,
      arrivalsPerHour: double.parse(rate.toStringAsFixed(2)),
      hoursUntilFull: hours,
      source: 'trend_rule',
      summary: summary,
      suggestedOverflow: overflow,
      redirectTo: shelter['redirect_to'] as String?,
    );
  }

  /// Sets `shelters.redirect_to` and notifies command via `announcements`.
  Future<void> redirectArrivals({
    required String fromShelterId,
    required String fromShelterName,
    required String toShelterId,
    required String toShelterName,
  }) async {
    await _client
        .from('shelters')
        .update({'redirect_to': toShelterId})
        .eq('id', fromShelterId);

    try {
      await _client.from('announcements').insert({
        'title': 'Arrival Diversion Active',
        'message':
        'Arrivals for $fromShelterName are being redirected to $toShelterName.',
      });
    } catch (_) {
      // Non-fatal if announcements schema differs; diversion is already saved
    }
  }
}