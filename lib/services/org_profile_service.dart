// ResQFlood | Shelter Manager | Organisation Profile

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// RQF-449: filter options for volunteer shift status and convoy screening.
enum VolunteerShiftFilter { all, active, resting }

class OrgVolunteer {
  const OrgVolunteer({
    this.id = '',
    required this.name,
    required this.skills,
    this.isOnShift = false,
    this.shiftStartedAt,
    this.shiftEndedAt,
  });

  final String id;
  final String name;
  final List<String> skills;
  final bool isOnShift;
  final DateTime? shiftStartedAt;
  final DateTime? shiftEndedAt;

  /// Continuous active duty duration at [now], or `null` when resting / unset.
  Duration? activeShiftDurationAt(DateTime now) {
    return OrgProfileService.activeShiftDuration(
      isOnShift: isOnShift,
      shiftStartedAt: shiftStartedAt,
      now: now,
    );
  }

  /// True strictly when On Shift for more than 12 continuous hours at [now].
  bool isFatiguedAt(DateTime now) {
    return OrgProfileService.isFatigued(
      isOnShift: isOnShift,
      shiftStartedAt: shiftStartedAt,
      now: now,
    );
  }

  OrgVolunteer copyWith({
    String? id,
    String? name,
    List<String>? skills,
    bool? isOnShift,
    DateTime? shiftStartedAt,
    DateTime? shiftEndedAt,
    bool clearShiftEndedAt = false,
  }) {
    return OrgVolunteer(
      id: id ?? this.id,
      name: name ?? this.name,
      skills: skills ?? this.skills,
      isOnShift: isOnShift ?? this.isOnShift,
      shiftStartedAt: shiftStartedAt ?? this.shiftStartedAt,
      shiftEndedAt: clearShiftEndedAt
          ? null
          : (shiftEndedAt ?? this.shiftEndedAt),
    );
  }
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
    if (isRecognitionExpired) {
      return 'Recognition Expired';
    }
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

class _ManagerAssignment {
  const _ManagerAssignment({
    required this.organisationId,
    required this.shelterId,
  });

  final String organisationId;
  final String shelterId;
}

class OrgProfileService {
  OrgProfileService({SupabaseClient? client, DateTime Function()? nowProvider})
    : _client = client ?? Supabase.instance.client,
      _nowProvider = nowProvider ?? DateTime.now;

  final SupabaseClient _client;
  final DateTime Function() _nowProvider;

  /// RQF-449: Fatigue Warning triggers strictly above 12 continuous hours.
  static const Duration fatigueThreshold = Duration(hours: 12);

  static const String _volunteerColumns =
      'id, display_name, skills, is_on_shift, shift_started_at, shift_ended_at';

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
      if (text.isEmpty) {
        return const [];
      }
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

  /// RQF-449: maps a `public.volunteers` row to [OrgVolunteer].
  @visibleForTesting
  static OrgVolunteer volunteerFromRow(Map<String, dynamic> row) {
    final rawSkills = row['skills'];
    return OrgVolunteer(
      id: row['id']?.toString() ?? '',
      name: row['display_name'] as String? ?? 'Unnamed volunteer',
      skills: rawSkills is List
          ? rawSkills.map((skill) => skill.toString()).toList()
          : const <String>[],
      isOnShift: row['is_on_shift'] == true,
      shiftStartedAt: DateTime.tryParse(
        row['shift_started_at']?.toString() ?? '',
      )?.toLocal(),
      shiftEndedAt: DateTime.tryParse(row['shift_ended_at']?.toString() ?? '')
          ?.toLocal(),
    );
  }

  /// RQF-449: computes continuous active duty duration in UTC to avoid DST skew.
  /// Returns `null` when resting or missing a check-in timestamp.
  static Duration? activeShiftDuration({
    required bool isOnShift,
    required DateTime? shiftStartedAt,
    DateTime? now,
  }) {
    if (!isOnShift || shiftStartedAt == null) {
      return null;
    }
    final diff = (now ?? DateTime.now()).toUtc().difference(
      shiftStartedAt.toUtc(),
    );
    return diff.isNegative ? Duration.zero : diff;
  }

  /// RQF-449: returns `true` strictly when On Shift for more than 12 hours.
  static bool isFatigued({
    required bool isOnShift,
    required DateTime? shiftStartedAt,
    DateTime? now,
  }) {
    final duration = activeShiftDuration(
      isOnShift: isOnShift,
      shiftStartedAt: shiftStartedAt,
      now: now,
    );
    return duration != null && duration > fatigueThreshold;
  }

  /// RQF-449: formats a duration as e.g. `12h 05m` or `0h 42m`.
  static String formatShiftDuration(Duration duration) {
    final safe = duration.isNegative ? Duration.zero : duration;
    final hours = safe.inHours;
    final minutes = safe.inMinutes.remainder(60);
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  /// RQF-449: filters volunteers by Active (On Shift) vs Resting (Off Shift).
  static List<OrgVolunteer> filterByShiftStatus(
    List<OrgVolunteer> volunteers,
    VolunteerShiftFilter filter,
  ) {
    switch (filter) {
      case VolunteerShiftFilter.all:
        return List<OrgVolunteer>.of(volunteers);
      case VolunteerShiftFilter.active:
        return volunteers.where((v) => v.isOnShift).toList();
      case VolunteerShiftFilter.resting:
        return volunteers.where((v) => !v.isOnShift).toList();
    }
  }

  /// RQF-449: active volunteers who are within the 12-hour safe duty window.
  static List<OrgVolunteer> eligibleForConvoy(
    List<OrgVolunteer> volunteers, {
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    return volunteers
        .where((v) => v.isOnShift && !v.isFatiguedAt(reference))
        .toList();
  }

  Future<_ManagerAssignment> _requireManagerAssignment() async {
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

    return _ManagerAssignment(
      organisationId: manager['organisation_id'] as String,
      shelterId: manager['shelter_id'] as String,
    );
  }

  Future<OrgProfileSnapshot> getProfile() async {
    final assignment = await _requireManagerAssignment();

    final organisation = await _client
        .from('organisations')
        .select(
          'name, code, is_active, registration_number, recognition_status, '
          'recognition_expires_at, authorised_zones, capabilities, equipment',
        )
        .eq('id', assignment.organisationId)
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
        .eq('id', assignment.shelterId)
        .eq('organisation_id', assignment.organisationId)
        .maybeSingle();

    if (shelter == null) {
      throw Exception('Assigned shelter information could not be found.');
    }

    final volunteerRows = await _client
        .from('volunteers')
        .select(_volunteerColumns)
        .eq('organisation_id', assignment.organisationId)
        .eq('shelter_id', assignment.shelterId)
        .eq('is_active', true)
        .order('display_name');

    final volunteers = volunteerRows.map(volunteerFromRow).toList();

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

  /// RQF-449: records shift check-in timestamp and marks volunteer On Shift.
  Future<OrgVolunteer> checkInVolunteer(
    String volunteerId, {
    DateTime? at,
  }) async {
    if (volunteerId.trim().isEmpty) {
      throw Exception('Missing volunteer ID.');
    }
    final assignment = await _requireManagerAssignment();
    final startedAt = (at ?? _nowProvider()).toUtc();

    final row = await _client
        .from('volunteers')
        .update({
          'is_on_shift': true,
          'shift_started_at': startedAt.toIso8601String(),
          'shift_ended_at': null,
        })
        .eq('id', volunteerId)
        .eq('organisation_id', assignment.organisationId)
        .eq('shelter_id', assignment.shelterId)
        .eq('is_active', true)
        .select(_volunteerColumns)
        .maybeSingle();

    if (row == null) {
      throw Exception(
        'Could not check in volunteer. Confirm they belong to your shelter.',
      );
    }

    return volunteerFromRow(row);
  }

  /// RQF-449: records shift check-out timestamp and marks volunteer Resting.
  /// Preserves `shift_started_at` so both start and end timestamps remain logged.
  Future<OrgVolunteer> checkOutVolunteer(
    String volunteerId, {
    DateTime? at,
  }) async {
    if (volunteerId.trim().isEmpty) {
      throw Exception('Missing volunteer ID.');
    }
    final assignment = await _requireManagerAssignment();
    final endedAt = (at ?? _nowProvider()).toUtc();

    final row = await _client
        .from('volunteers')
        .update({
          'is_on_shift': false,
          'shift_ended_at': endedAt.toIso8601String(),
        })
        .eq('id', volunteerId)
        .eq('organisation_id', assignment.organisationId)
        .eq('shelter_id', assignment.shelterId)
        .eq('is_active', true)
        .select(_volunteerColumns)
        .maybeSingle();

    if (row == null) {
      throw Exception(
        'Could not check out volunteer. Confirm they belong to your shelter.',
      );
    }

    return volunteerFromRow(row);
  }
}
