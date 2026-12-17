// ResQFlood | Shelter Manager | Live occupancy and arrivals
import 'package:supabase_flutter/supabase_flutter.dart';

class OccupancyService {
  OccupancyService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get client => _client ?? Supabase.instance.client;

  Future<Map<String, dynamic>> loadDashboard() async {
    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('Please sign in again.');
    }

    final manager = await client
        .from('shelter_managers')
        .select('shelter_id, organisation_id')
        .eq('id', user.id)
        .maybeSingle();

    if (manager == null ||
        manager['shelter_id'] == null ||
        manager['organisation_id'] == null) {
      throw Exception('No approved shelter assignment was found.');
    }

    final shelterId = manager['shelter_id'] as String;

    final shelter = await client
        .from('shelters')
        .select('id, name, address, capacity, status')
        .eq('id', shelterId)
        .maybeSingle();

    if (shelter == null) {
      throw Exception('Your assigned shelter could not be found.');
    }

    final needs = await client
        .from('area_needs')
        .select(
          'household_count, people_count, food_needed, water_needed, medical_needed',
        )
        .eq('shelter_id', shelterId)
        .maybeSingle();

    final arrivals = await client
        .from('arrival_logs')
        .select('arrived_at, people_count')
        .eq('shelter_id', shelterId)
        .gte(
          'arrived_at',
          DateTime.now().subtract(const Duration(hours: 24)).toUtc().toIso8601String(),
        )
        .order('arrived_at');

    final capacity = (shelter['capacity'] as num?)?.toInt() ?? 0;
    final people = (needs?['people_count'] as num?)?.toInt() ?? 0;
    final households = (needs?['household_count'] as num?)?.toInt() ?? 0;

    return {
      'shelter': shelter,
      'capacity': capacity,
      'people_count': people,
      'household_count': households,
      'free_places': capacity - people,
      'status': shelter['status'] ?? 'unknown',
      'food_needed': (needs?['food_needed'] as num?)?.toInt() ?? 0,
      'water_needed': (needs?['water_needed'] as num?)?.toInt() ?? 0,
      'medical_needed': (needs?['medical_needed'] as num?)?.toInt() ?? 0,
      'arrivals': List<Map<String, dynamic>>.from(
        arrivals.map((row) => Map<String, dynamic>.from(row)),
      ),
    };
  }
}
