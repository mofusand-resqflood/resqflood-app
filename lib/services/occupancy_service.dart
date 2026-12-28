// ResQFlood | Shelter Manager | Occupancy

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shelter.dart';
import '../models/urgent_need.dart';
import '../models/household.dart';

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

/// The shelter after a check-in or check-out (RQF-431).
class OccupancyChange {
  const OccupancyChange({
    required this.peopleCount,
    required this.currentOccupancy,
    required this.capacity,
    required this.status,
  });

  /// How many people came in or left.
  final int peopleCount;
  final int currentOccupancy;
  final int capacity;

  /// open, nearly_full, full or closed.
  final String status;

  factory OccupancyChange.fromJson(Map<String, dynamic> json) {
    return OccupancyChange(
      peopleCount: (json['people_count'] as num).toInt(),
      currentOccupancy: (json['current_occupancy'] as num).toInt(),
      capacity: (json['capacity'] as num).toInt(),
      status: json['status'] as String,
    );
  }
}

class OccupancyService {
  OccupancyService({SupabaseClient? client}) : _override = client;

  final SupabaseClient? _override;

  SupabaseClient get _client => _override ?? Supabase.instance.client;

  /// RQF-431: checks a household in at the manager's own shelter.
  ///
  /// The database saves the check-in, the occupancy and the status in one
  /// transaction, and refuses it when the capacity would be exceeded.
  Future<OccupancyChange> checkIn(String householdCode) =>
      _changeOccupancy('check_in_household', householdCode);

  /// RQF-431: checks a household out. Works the same way as [checkIn].
  Future<OccupancyChange> checkOut(String householdCode) =>
      _changeOccupancy('check_out_household', householdCode);

  Future<OccupancyChange> _changeOccupancy(String function, String code) async {
    final result = await _client.rpc(function, params: {'p_code': code});
    return OccupancyChange.fromJson(Map<String, dynamic>.from(result as Map));
  }

  /// RQF-431: the manager's own shelter, updated live. Null when there is none.
  Stream<Shelter?> watchMyShelter() async* {
    final user = _client.auth.currentUser;
    if (user == null) {
      yield null;
      return;
    }

    final manager = await _client
        .from('shelter_managers')
        .select('shelter_id')
        .eq('id', user.id)
        .eq('is_active', true)
        .maybeSingle();
    final shelterId = manager?['shelter_id'] as String?;
    if (shelterId == null) {
      yield null;
      return;
    }

    yield* _client
        .from('shelters')
        .stream(primaryKey: ['id'])
        .eq('id', shelterId)
        .map((rows) => rows.isEmpty ? null : Shelter.fromJson(rows.first));
  }

  /// RQF-431: sends "Broadcast Urgent Need" to Command (Live Alerts).
  Future<void> broadcastUrgentNeed({
    required UrgentNeedType type,
    int? peopleCount,
    String details = '',
  }) async {
    await _client.rpc(
      'broadcast_urgent_need',
      params: {
        'p_need_type': type.value,
        'p_people_count': peopleCount,
        'p_details': details,
      },
    );
  }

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
  /// RQF-439: aggregate vulnerability counts and notes for the manager's
  /// shelter. Prefers the `shelter_vulnerability_summary` RPC (counts + note
  /// text only). Falls back to explicit safe columns with no personal data.
  Future<VulnerabilitySummary> getVulnerabilitySummary() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) return VulnerabilitySummary.empty;

      final manager = await _client
          .from('shelter_managers')
          .select('shelter_id')
          .eq('id', user.id)
          .eq('is_active', true)
          .maybeSingle();

      final shelterId = manager?['shelter_id']?.toString();
      if (shelterId == null || shelterId.isEmpty) {
        return VulnerabilitySummary.empty;
      }

      try {
        final res = await _client.rpc(
          'shelter_vulnerability_summary',
          params: {'p_shelter_id': shelterId},
        );
        final map = res is Map
            ? Map<String, dynamic>.from(res)
            : const <String, dynamic>{};
        return VulnerabilitySummary.fromJson(map);
      } catch (_) {
        const safeColumns = [
          'num_elderly',
          'num_children',
          'num_infants',
          'num_disabled',
          'medical_notes',
          'dietary_notes',
          'status',
        ];
        final rows = await _client
            .from('households')
            .select(safeColumns.join(', '))
            .eq('shelter_id', shelterId);
        final list = rows
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        return VulnerabilitySummary.aggregate(list);
      }
    } catch (_) {
      return VulnerabilitySummary.empty;
    }
  }
}
