// ResQFlood | Shelter Manager | Occupancy

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_error.dart';
import '../core/submit_guard.dart';
import '../models/shelter.dart';
import '../models/urgent_need.dart';
import '../models/household.dart';
import 'session_work.dart';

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
    this.updatedAt,
    this.isCached = false,
  });

  final String shelterName;
  final int capacity;
  final int currentOccupancy;
  final int arrivalsLast24Hours;
  final List<HourlyArrival> hourlyArrivals;

  /// RQF-450: when this phone got the numbers from the server.
  final DateTime? updatedAt;

  /// RQF-450: true for the copy saved on this phone.
  final bool isCached;

  Map<String, dynamic> toJson() => {
    'shelter_name': shelterName,
    'capacity': capacity,
    'current_occupancy': currentOccupancy,
    'arrivals_24h': arrivalsLast24Hours,
    'hourly': [
      for (final arrival in hourlyArrivals)
        {
          'hour': arrival.hour.toUtc().toIso8601String(),
          'people_count': arrival.peopleCount,
        },
    ],
    'updated_at': updatedAt?.toUtc().toIso8601String(),
  };

  factory OccupancySnapshot.fromCache(Map<String, dynamic> json) =>
      OccupancySnapshot(
        shelterName: json['shelter_name'] as String,
        capacity: (json['capacity'] as num).toInt(),
        currentOccupancy: (json['current_occupancy'] as num).toInt(),
        arrivalsLast24Hours: (json['arrivals_24h'] as num).toInt(),
        hourlyArrivals: [
          for (final row in json['hourly'] as List)
            HourlyArrival(
              hour: DateTime.parse(row['hour'] as String).toLocal(),
              peopleCount: (row['people_count'] as num).toInt(),
            ),
        ],
        updatedAt: DateTime.tryParse('${json['updated_at']}'),
        isCached: true,
      );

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

  /// RQF-450: with a weak signal a request can hang. Then it is stopped.
  static const Duration requestTimeout = Duration(seconds: 12);

  // RQF-450: one tap is one check-in, also when the answer is lost.
  final SubmitGuard _guard = SubmitGuard();
  final IdempotencyKeys _keys = IdempotencyKeys();

  /// RQF-431: checks a household in at the manager's own shelter.
  ///
  /// The database saves the check-in, the occupancy and the status in one
  /// transaction, and refuses it when the capacity would be exceeded.
  Future<OccupancyChange> checkIn(String householdCode) =>
      _changeOccupancy('check_in_household', householdCode);

  /// RQF-431: checks a household out. Works the same way as [checkIn].
  Future<OccupancyChange> checkOut(String householdCode) =>
      _changeOccupancy('check_out_household', householdCode);

  Future<OccupancyChange> _changeOccupancy(String function, String code) {
    final action = '$function:$code';
    return _guard.run(action, () async {
      final result = await _client
          .rpc(
            function,
            params: {
              'p_code': code,
              'p_idempotency_key': _keys.keyFor(action),
            },
          )
          .timeout(requestTimeout);
      // Saved, so the next check-in or check-out of this household is new.
      _keys.finish('check_in_household:$code');
      _keys.finish('check_out_household:$code');
      return OccupancyChange.fromJson(Map<String, dynamic>.from(result as Map));
    });
  }

  /// RQF-450: the key of a check-in or check-out that got no answer. The
  /// offline queue sends it again with this key, so it is never saved twice.
  String takeIdempotencyKey(String householdCode, {required bool checkIn}) =>
      _keys.take(
        '${checkIn ? 'check_in' : 'check_out'}_household:$householdCode',
      );

  // -----------------------------------------------------------------------
  // RQF-450: the last known occupancy, saved for each manager. The keys start
  // with "rqf.shelter.", so they are deleted at sign-out.
  // -----------------------------------------------------------------------

  static String _shelterKey(String userId) => 'rqf.shelter.occupancy.$userId';
  static String _snapshotKey(String userId) => 'rqf.shelter.snapshot.$userId';

  Future<void> _save(
    int generation,
    String userId,
    String key,
    Map<String, dynamic> value,
  ) async {
    try {
      await SessionWork.write(generation, () async {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(key, jsonEncode(value));
      }, userId: userId);
    } catch (_) {
      // Live information stays usable when it cannot be saved.
    }
  }

  Future<Map<String, dynamic>?> _read(String Function(String) keyOf) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return null;
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(keyOf(userId));
      return raw == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  /// The manager's shelter as last seen on this phone, or null.
  Future<({Shelter shelter, DateTime updatedAt})?> lastKnownShelter() async {
    final saved = await _read(_shelterKey);
    final updatedAt = DateTime.tryParse('${saved?['updated_at']}');
    if (saved == null || updatedAt == null) return null;
    return (shelter: Shelter.fromJson(saved), updatedAt: updatedAt);
  }

  /// RQF-431: the manager's own shelter, updated live. Null when there is none.
  Stream<Shelter?> watchMyShelter() async* {
    final generation = SessionWork.generation;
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
        .map((rows) {
          if (rows.isEmpty) return null;
          final shelter = Shelter.fromJson(rows.first);
          _save(generation, user.id, _shelterKey(user.id), {
            ...shelter.toJson(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
          return shelter;
        });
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

  /// RQF-450: without a signal this is the last saved copy, marked with
  /// [OccupancySnapshot.isCached] and its time.
  Future<OccupancySnapshot> getSnapshot() async {
    final generation = SessionWork.generation;
    try {
      final snapshot = await _loadSnapshot().timeout(requestTimeout);
      final userId = _client.auth.currentUser?.id;
      if (userId != null) {
        await _save(
          generation,
          userId,
          _snapshotKey(userId),
          snapshot.toJson(),
        );
      }
      return snapshot;
    } catch (error) {
      final kind = AppError.from(error).kind;
      if (kind != AppErrorKind.offline && kind != AppErrorKind.timeout) {
        rethrow;
      }
      final saved = await _read(_snapshotKey);
      if (saved == null) rethrow;
      return OccupancySnapshot.fromCache(saved);
    }
  }

  Future<OccupancySnapshot> _loadSnapshot() async {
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
      updatedAt: now,
    );
  }

  /// RQF-439: counts and notes for the manager's own shelter. The database
  /// function does the counting, so no household row reaches the phone.
  /// Throws when it cannot be read, so zeros are never shown by mistake.
  Future<VulnerabilitySummary> getVulnerabilitySummary() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw Exception('Please sign in again.');
    }

    final manager = await _client
        .from('shelter_managers')
        .select('shelter_id')
        .eq('id', user.id)
        .eq('is_active', true)
        .maybeSingle();
    final shelterId = manager?['shelter_id'] as String?;
    if (shelterId == null) {
      throw Exception('No shelter is assigned to this account.');
    }

    final result = await _client.rpc(
      'shelter_vulnerability_summary',
      params: {'p_shelter_id': shelterId},
    );
    return VulnerabilitySummary.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }
}
