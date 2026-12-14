import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/rescue_case.dart';
import '../models/team.dart';

class CaseService {
  static const _cacheKey = 'cached_rescue_cases';

  // RQF-368: Stream and Cache Cases
  Stream<List<RescueCase>> getCases() {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Stream.error(StateError('Supabase is not initialised.'));
    }

    return client
        .from('cases')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((data) {
      final cases = data.map((json) => RescueCase.fromJson(json)).toList();
      cases.sort((a, b) => a.priority.compareTo(b.priority));
      _cacheCases(cases);
      return cases;
    });
  }

  Future<void> _cacheCases(List<RescueCase> cases) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = jsonEncode(cases.map((e) => e.toJson()).toList());
    await prefs.setString(_cacheKey, jsonString);
  }

  Future<List<RescueCase>> getCachedCases() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_cacheKey);

    if (jsonString != null) {
      final List<dynamic> decoded = jsonDecode(jsonString);
      final cases = decoded.map((e) => RescueCase.fromJson(e)).toList();
      cases.sort((a, b) => a.priority.compareTo(b.priority));
      return cases;
    }

    return [];
  }

  Future<List<Team>> getAvailableTeams() async {
    final response = await Supabase.instance.client.rpc(
      'get_available_duty_teams',
    );

    return (response as List)
        .map((json) => Team.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  Future<void> assignTeam({
    required String caseId,
    required String teamId,
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('You must be logged in to assign a team.');
    }

    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();

    final role = profile?['role'];

    if (role != 'dispatcher' && role != 'team_lead') {
      throw Exception(
        'Permission denied. Only dispatchers and team leads can assign teams.',
      );
    }

    final currentCase = await client
        .from('cases')
        .select('assigned_team_id')
        .eq('id', caseId)
        .maybeSingle();

    if (currentCase == null) {
      throw Exception('Case not found.');
    }

    if (currentCase['assigned_team_id'] != null) {
      throw Exception('This case has already been assigned to a team.');
    }

    await client.from('cases').update({
      'assigned_team_id': teamId,
      'status': 'assigned',
    }).eq('id', caseId);

    await client.from('teams').update({
      'status': 'deployed',
    }).eq('id', teamId);
  }
}
