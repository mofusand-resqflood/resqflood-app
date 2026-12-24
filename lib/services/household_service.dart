// ResQFlood | Shelter Manager | Check-in: Household lookup (RQF-430)
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/household.dart';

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
      'lookup_household_by_code',
      params: {'p_code': _requireCode(code)},
    );

    return Household.fromJson(Map<String, dynamic>.from(result as Map));
  }

  /// Checks the household in at the manager's own shelter.
  Future<void> confirmCheckin(String code) async {
    final result = await client.rpc(
      'confirm_household_checkin',
      params: {'p_code': _requireCode(code)},
    );

    if ((result as Map)['success'] != true) {
      throw Exception('The server did not confirm the check-in.');
    }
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
