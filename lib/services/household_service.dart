// ResQFlood | Shelter Manager | Check-in: Household lookup (RQF-430, RQF-448)
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/household.dart';

class HouseholdShelterStatus {
  const HouseholdShelterStatus({
    required this.householdCode,
    required this.status,
    this.shelterName,
    this.checkedInAt,
    this.checkedOutAt,
  });

  final String householdCode;

  /// One of: 'checked_in', 'checked_out', 'not_checked_in', 'not_found'.
  final String status;
  final String? shelterName;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;

  bool get isCheckedIn => status == 'checked_in';
  bool get isCheckedOut => status == 'checked_out';
  bool get isFound => status == 'checked_in' || status == 'checked_out';

  factory HouseholdShelterStatus.fromJson(Map<String, dynamic> json) {
    return HouseholdShelterStatus(
      householdCode: json['household_code'] as String,
      status: json['status'] as String,
      shelterName: json['shelter_name'] as String?,
      checkedInAt: json['checked_in_at'] != null
          ? DateTime.tryParse(json['checked_in_at'] as String)
          : null,
      checkedOutAt: json['checked_out_at'] != null
          ? DateTime.tryParse(json['checked_out_at'] as String)
          : null,
    );
  }
}

class HouseholdService {
  HouseholdService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get client => _client ?? Supabase.instance.client;

  String get _pendingKey =>
      'rqf321.shelter.pending_scans.${client.auth.currentUser?.id ?? 'unknown'}';

  /// Finds a household by its anonymous code, for example `HH-8402`.
  ///
  /// The database only answers an approved manager of an active shelter.
  Future<Household> findByCode(String code) async {
    final result = await client.rpc(
      'lookup_household_by_code_v2',
      params: {'p_code': _requireCode(code)},
    );

    return Household.fromJson(Map<String, dynamic>.from(result as Map));
  }

  /// RQF-448: Privacy-safe lookup returning only shelter name and check-in
  /// status for an anonymous household ID (e.g. `HH-8402`).
  Future<HouseholdShelterStatus> lookupShelterStatus(String code) async {
    final result = await client.rpc(
      'lookup_household_shelter_status',
      params: {'p_code': _requireCode(code)},
    );

    return HouseholdShelterStatus.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  /// RQF-432: Creates a manual household and checks it into the manager's shelter.
  Future<Household> createManualHousehold({
    required int peopleCount,
    required int elderly,
    required int children,
    required int infants,
    required int disabled,
    required int foodNeeded,
    required int waterNeeded,
    required int medicalNeeded,
    required String medicalNotes,
    required String dietaryNotes,
  }) async {
    final result = await client.rpc(
      'create_manual_household_and_checkin',
      params: {
        'p_people_count': peopleCount,
        'p_elderly': elderly,
        'p_children': children,
        'p_infants': infants,
        'p_disabled': disabled,
        'p_food_needed': foodNeeded,
        'p_water_needed': waterNeeded,
        'p_medical_needed': medicalNeeded,
        'p_medical_notes': medicalNotes,
        'p_dietary_notes': dietaryNotes,
      },
    );

    return Household.fromJson(Map<String, dynamic>.from(result as Map));
  }

  /// Keeps a code on this phone when there is no connection.
  Future<void> savePendingScan(String code) async {
    final validCode = _requireCode(code);
    final codes = await getPendingScans();
    if (codes.contains(validCode)) return;

    await _writePendingScans([...codes, validCode]);
  }

  /// Codes scanned while offline. Old passes from before RQF-430 are skipped.
  Future<List<String>> getPendingScans() async {
    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString(_pendingKey);
    if (existing == null) return [];

    try {
      return (jsonDecode(existing) as List<dynamic>)
          .whereType<String>()
          .map(Household.parseCode)
          .whereType<String>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> removePendingScan(String code) async {
    final codes = await getPendingScans();
    await _writePendingScans(codes.where((item) => item != code).toList());
  }

  Future<void> _writePendingScans(List<String> codes) async {
    final preferences = await SharedPreferences.getInstance();
    if (codes.isEmpty) {
      await preferences.remove(_pendingKey);
    } else {
      await preferences.setString(_pendingKey, jsonEncode(codes));
    }
  }

  String _requireCode(String value) {
    final code = Household.parseCode(value);
    if (code == null) {
      throw const FormatException('This is not a valid household ID.');
    }
    return code;
  }
}
