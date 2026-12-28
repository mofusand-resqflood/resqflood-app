// ResQFlood | Shelter Manager | Organisation Profile

import 'package:flutter/foundation.dart';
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
    this.registrationNumber = '',
    this.recognitionStatus = 'pending',
    this.recognitionExpiresAt,
    this.authorisedZones = const [],
    this.capabilities = const [],
    this.equipment = const [],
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

  // RQF-435: recognition, zones, capabilities and equipment.
  final String registrationNumber;

  /// `nadma_verified`, `active_field_pass` or `pending`.
  final String recognitionStatus;
  final DateTime? recognitionExpiresAt;
  final List<String> authorisedZones;
  final List<String> capabilities;
  final List<String> equipment;

  int get availableCapacity =>
      (capacity - currentOccupancy).clamp(0, capacity).toInt();

  double get occupancyPercentage =>
      capacity <= 0 ? 0 : currentOccupancy / capacity * 100;

  /// True when a recognition end date has passed.
  bool isRecognitionExpiredAt(DateTime now) =>
      recognitionExpiresAt != null && recognitionExpiresAt!.isBefore(now);

  bool get isRecognitionExpired => isRecognitionExpiredAt(DateTime.now());

  /// Verified or field pass only counts while it has not expired.
  bool get isNadmaVerified =>
      recognitionStatus == 'nadma_verified' && !isRecognitionExpired;

  bool get isActiveFieldPass =>
      recognitionStatus == 'active_field_pass' && !isRecognitionExpired;

  String get recognitionLabel {
    if (isRecognitionExpired) return 'Recognition Expired';
    switch (recognitionStatus) {
      case 'nadma_verified':
        return 'NADMA Verified';
      case 'active_field_pass':
        return 'Active Field Pass';
      default:
        return 'Pending Recognition';
    }
  }
}

class OrgProfileService {
  OrgProfileService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// RQF-435: reads a database list column. It can arrive as a list, or as
  /// text like `{a,b}`.
  @visibleForTesting
  static List<String> parseStringList(Object? raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String) {
      final text = raw.trim();
      if (text.isEmpty) return const [];
      final inner = text.startsWith('{') && text.endsWith('}')
          ? text.substring(1, text.length - 1)
          : text;
      return inner
          .split(',')
          .map((e) => e.replaceAll('"', '').trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  /// RQF-435: a status the app does not know is treated as pending.
  @visibleForTesting
  static String normaliseRecognitionStatus(Object? raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    return value == 'nadma_verified' || value == 'active_field_pass'
        ? value
        : 'pending';
  }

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
        .select(
          'name, code, is_active, registration_number, recognition_status, '
          'recognition_expires_at, authorised_zones, capabilities, equipment',
        )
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
      registrationNumber:
          organisation['registration_number']?.toString().trim() ?? '',
      recognitionStatus: normaliseRecognitionStatus(
        organisation['recognition_status'],
      ),
      recognitionExpiresAt: DateTime.tryParse(
        organisation['recognition_expires_at']?.toString() ?? '',
      )?.toLocal(),
      authorisedZones: parseStringList(organisation['authorised_zones']),
      capabilities: parseStringList(organisation['capabilities']),
      equipment: parseStringList(organisation['equipment']),
    );
  }
}
