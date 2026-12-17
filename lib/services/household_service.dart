import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HouseholdService {
  HouseholdService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get client => _client ?? Supabase.instance.client;

  String get _pendingKey =>
      'rqf321.shelter.pending_scans.${client.auth.currentUser?.id ?? 'unknown'}';

  Future<Map<String, dynamic>> previewResidentPass(String token) async {
    _validateToken(token);

    final result = await client.rpc(
      'preview_shelter_resident_pass',
      params: {'p_token': token},
    );

    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> confirmResidentCheckin(String token) async {
    _validateToken(token);

    final result = await client.rpc(
      'confirm_shelter_resident_checkin',
      params: {'p_token': token},
    );

    return Map<String, dynamic>.from(result as Map);
  }

  Future<void> savePendingScan(String token) async {
    _validateToken(token);

    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString(_pendingKey);

    final List<dynamic> scans = existing == null
        ? <dynamic>[]
        : (jsonDecode(existing) as List<dynamic>);

    if (!scans.any((item) => item['token'] == token)) {
      scans.add({
        'token': token,
        'captured_at': DateTime.now().toUtc().toIso8601String(),
        'status': 'pending_verification',
      });
    }

    await preferences.setString(_pendingKey, jsonEncode(scans));
  }

  Future<List<Map<String, dynamic>>> getPendingScans() async {
    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString(_pendingKey);

    if (existing == null) return [];

    try {
      final scans = jsonDecode(existing) as List<dynamic>;
      return scans
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> removePendingScan(String token) async {
    final preferences = await SharedPreferences.getInstance();
    final scans = await getPendingScans();

    scans.removeWhere((item) => item['token'] == token);

    if (scans.isEmpty) {
      await preferences.remove(_pendingKey);
    } else {
      await preferences.setString(_pendingKey, jsonEncode(scans));
    }
  }

  void _validateToken(String token) {
    if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(token)) {
      throw const FormatException('Invalid personal shelter QR token.');
    }
  }
}
 