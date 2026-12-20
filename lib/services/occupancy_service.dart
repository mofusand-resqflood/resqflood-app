// ResQFlood | Shelter Manager | Occupancy

import 'package:supabase_flutter/supabase_flutter.dart';

class HourlyArrival {
  const HourlyArrival({required this.hour, required this.peopleCount});

  final DateTime hour;
  final int peopleCount;
}

class OccupancySnapshot {
  const OccupancySnapshot({
    required this.shelterName,
    required this.capacity,
    required this.currentOccupancy,
    required this.arrivalsLast24Hours,
    required this.hourlyArrivals,
  });

  final String shelterName;
  final int capacity;
  final int currentOccupancy;
  final int arrivalsLast24Hours;
  final List<HourlyArrival> hourlyArrivals;

  double get occupancyPercentage =>
      capacity <= 0 ? 0 : currentOccupancy / capacity * 100;

  int get availableCapacity =>
      (capacity - currentOccupancy).clamp(0, capacity).toInt();
}

class OccupancyService {
  OccupancyService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<OccupancySnapshot> getSnapshot() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('Please sign in again to view shelter occupancy.');
    }

    final manager = await _client
        .from('shelter_managers')
        .select('shelter_id, organisation_id')
        .eq('id', user.id)
        .eq('is_active', true)
        .maybeSingle();

    if (manager == null ||
        manager['shelter_id'] == null ||
        manager['organisation_id'] == null) {
      throw Exception('No active shelter assignment was found.');
    }

    final shelterId = manager['shelter_id'] as String;
    final organisationId = manager['organisation_id'] as String;

    final shelter = await _client
        .from('shelters')
        .select('name, capacity, current_occupancy')
        .eq('id', shelterId)
        .eq('organisation_id', organisationId)
        .maybeSingle();

    if (shelter == null) {
      throw Exception('Shelter information could not be found.');
    }

    final now = DateTime.now();
    final start = now.subtract(const Duration(hours: 24));

    final arrivalRows = await _client
        .from('arrival_logs')
        .select('arrived_at, people_count')
        .eq('shelter_id', shelterId)
        .eq('organisation_id', organisationId)
        .gte('arrived_at', start.toUtc().toIso8601String())
        .order('arrived_at');

    final hourlyCounts = List<int>.filled(24, 0);
    var arrivalsLast24Hours = 0;

    for (final row in arrivalRows) {
      final count = (row['people_count'] as num?)?.toInt() ?? 0;
      final arrivedAt = DateTime.parse(row['arrived_at'] as String).toLocal();

      arrivalsLast24Hours += count;

      final difference = now.difference(arrivedAt).inHours;
      if (difference >= 0 && difference < 24) {
        hourlyCounts[23 - difference] += count;
      }
    }

    final currentHour = DateTime(now.year, now.month, now.day, now.hour);

    final hourlyArrivals = List.generate(24, (index) {
      return HourlyArrival(
        hour: currentHour.subtract(Duration(hours: 23 - index)),
        peopleCount: hourlyCounts[index],
      );
    });

    return OccupancySnapshot(
      shelterName: shelter['name'] as String? ?? 'My Shelter',
      capacity: (shelter['capacity'] as num?)?.toInt() ?? 0,
      currentOccupancy: (shelter['current_occupancy'] as num?)?.toInt() ?? 0,
      arrivalsLast24Hours: arrivalsLast24Hours,
      hourlyArrivals: hourlyArrivals,
    );
  }
}
