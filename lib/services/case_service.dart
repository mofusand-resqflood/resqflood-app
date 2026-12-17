import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/rescue_case.dart';
import '../models/team.dart';

class CaseService {
  static const _cacheKey = 'cached_rescue_cases';

  /// RQF-368: Critical (P1) first, then High (P2), Medium (P3), Low (P4).
  /// Cases with the same priority show the newest first. Returns a new list.
  static List<RescueCase> sortByPriority(List<RescueCase> cases) {
    final sorted = List<RescueCase>.of(cases);
    sorted.sort((a, b) {
      final byPriority = a.priority.compareTo(b.priority);
      if (byPriority != 0) return byPriority;
      return b.createdAt.compareTo(a.createdAt);
    });
    return sorted;
  }

  // --- RQF-368: Stream and Cache Cases ---
  // Returns an error stream (not a crash) when Supabase is not started,
  // for example in widget tests. RequestsScreen then shows cached cases.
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
      final cases = sortByPriority(
        data.map((json) => RescueCase.fromJson(json)).toList(),
      );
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
      return sortByPriority(
        decoded.map((e) => RescueCase.fromJson(e)).toList(),
      );
    }
    return [];
  }

  // --- RQF-365: Assign Team Logic ---
  Future<List<Team>> getAvailableTeams() async {
    final response = await Supabase.instance.client
        .from('teams')
        .select()
        .eq('status', 'available');

    return response.map((json) => Team.fromJson(json)).toList();
  }

  /// RQF-365: only dispatchers and team leads may assign a team.
  static void ensureCanAssign(Object? role) {
    if (role != 'dispatcher' && role != 'team_lead') {
      throw Exception("Permission denied. Only dispatchers and team leads can assign teams.");
    }
  }

  /// RQF-365: a case that already has a team cannot be assigned again.
  static void ensureNotAssigned(Map<String, dynamic>? currentCase) {
    if (currentCase == null) throw Exception("Case not found.");
    if (currentCase['assigned_team_id'] != null) {
      throw Exception("This case has already been assigned to a team.");
    }
  }

  Future<void> assignTeam({required String caseId, required String teamId}) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;

    if (userId == null) throw Exception("You must be logged in to assign a team.");

    // A. Check user role (Only dispatchers and team leads)
    final profile = await client.from('profiles').select('role').eq('id', userId).maybeSingle();
    final role = profile?['role'];

    ensureCanAssign(role);

    // B. Block double assignment
    final currentCase = await client.from('cases').select('assigned_team_id').eq('id', caseId).maybeSingle();
    ensureNotAssigned(currentCase);

    // C. Update the case. The update only matches while the case is still
    // free, so two dispatchers tapping together cannot both win.
    final taken = await client
        .from('cases')
        .update({'assigned_team_id': teamId, 'status': 'assigned'})
        .eq('id', caseId)
        .isFilter('assigned_team_id', null)
        .select('id')
        .maybeSingle();
    if (taken == null) {
      throw Exception("This case has already been assigned to a team.");
    }

    // D. Update the team status
    await client.from('teams').update({'status': 'deployed'}).eq('id', teamId);
  }
}