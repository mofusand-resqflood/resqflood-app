// ResQFlood | Shelter Manager | Organisation Profile

import 'package:supabase_flutter/supabase_flutter.dart';

class OrgVolunteer {
  const OrgVolunteer({required this.name, required this.skills});

  final String name;
  final List<String> skills;
}

class OrgProfileSnapshot {
  const OrgProfileSnapshot({
    required this.organisationName,
    required this.organisationCode,
    required this.organisationIsActive,
    required this.shelterName,
    required this.shelterAddress,
    required this.shelterZone,
    required this.contactPhone,
    required this.capacity,
    required this.currentOccupancy,
    required this.shelterStatus,
    required this.volunteers,
  });

  final String organisationName;
  final String organisationCode;
  final bool organisationIsActive;
  final String shelterName;
  final String shelterAddress;
  final String shelterZone;
  final String contactPhone;
  final int capacity;
  final int currentOccupancy;
  final String shelterStatus;
  final List<OrgVolunteer> volunteers;

  int get availableCapacity =>
      (capacity - currentOccupancy).clamp(0, capacity).toInt();

  double get occupancyPercentage =>
      capacity <= 0 ? 0 : currentOccupancy / capacity * 100;
}

class OrgProfileService {
  OrgProfileService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<OrgProfileSnapshot> getProfile() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception(
        'Please sign in again to view your organisation profile.',
      );
    }

    final manager = await _client
        .from('shelter_managers')
        .select('organisation_id, shelter_id')
        .eq('id', user.id)
        .eq('is_active', true)
        .maybeSingle();

    if (manager == null ||
        manager['organisation_id'] == null ||
        manager['shelter_id'] == null) {
      throw Exception('No active shelter manager assignment was found.');
    }

    final organisationId = manager['organisation_id'] as String;
    final shelterId = manager['shelter_id'] as String;

    final organisation = await _client
        .from('organisations')
        .select('name, code, is_active')
        .eq('id', organisationId)
        .maybeSingle();

    if (organisation == null) {
      throw Exception('Organisation information could not be found.');
    }

    final shelter = await _client
        .from('shelters')
        .select(
          'name, address, zone, contact_phone, capacity, '
          'current_occupancy, status',
        )
        .eq('id', shelterId)
        .eq('organisation_id', organisationId)
        .maybeSingle();

    if (shelter == null) {
      throw Exception('Assigned shelter information could not be found.');
    }

    final volunteerRows = await _client
        .from('volunteers')
        .select('display_name, skills')
        .eq('organisation_id', organisationId)
        .eq('shelter_id', shelterId)
        .eq('is_active', true)
        .order('display_name');

    final volunteers = volunteerRows.map((row) {
      final rawSkills = row['skills'];

      return OrgVolunteer(
        name: row['display_name'] as String? ?? 'Unnamed volunteer',
        skills: rawSkills is List
            ? rawSkills.map((skill) => skill.toString()).toList()
            : const <String>[],
      );
    }).toList();

    return OrgProfileSnapshot(
      organisationName:
          organisation['name'] as String? ?? 'Unnamed organisation',
      organisationCode: organisation['code'] as String? ?? '',
      organisationIsActive: organisation['is_active'] as bool? ?? false,
      shelterName: shelter['name'] as String? ?? 'Unnamed shelter',
      shelterAddress: shelter['address'] as String? ?? '',
      shelterZone: shelter['zone'] as String? ?? '',
      contactPhone: shelter['contact_phone'] as String? ?? '',
      capacity: (shelter['capacity'] as num?)?.toInt() ?? 0,
      currentOccupancy: (shelter['current_occupancy'] as num?)?.toInt() ?? 0,
      shelterStatus: shelter['status'] as String? ?? 'unknown',
      volunteers: volunteers,
    );
  }
}
