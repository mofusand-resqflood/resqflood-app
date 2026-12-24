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

  /// RQF-389: link `duplicateCaseId` as a duplicate of `primaryCaseId`.
  /// Only dispatchers or team leads can do this.
  /// Does NOT delete either record.
  Future<void> linkDuplicateCase({
    required String duplicateCaseId,
    required String primaryCaseId,
  }) async {
    if (duplicateCaseId == primaryCaseId) {
      throw Exception('A case cannot be a duplicate of itself.');
    }

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not signed in.');

    final profile = await client
        .from('profiles')
        .select('role, full_name')
        .eq('id', userId)
        .maybeSingle();
    final role = profile?['role']?.toString() ?? '';
    final actorName =
        profile?['full_name']?.toString() ?? 'Responder';

    if (role != 'dispatcher' && role != 'team_lead') {
      throw Exception(
        'Only dispatchers or team leads can link duplicate cases.',
      );
    }

    // Update the duplicate case with the reference.
    await client.from('cases').update({
      'duplicate_of_case_id': primaryCaseId,
      'is_duplicate': true,
    }).eq('id', duplicateCaseId);

    // Log a case update on the duplicate.
    await client.from('case_updates').insert({
      'case_id': duplicateCaseId,
      'message': 'Linked as duplicate of primary case $primaryCaseId',
      'update_type': 'duplicate_link',
      'actor_name': actorName,
      'actor_role': role,
    });

    // Log a case update on the primary.
    await client.from('case_updates').insert({
      'case_id': primaryCaseId,
      'message': 'Duplicate case $duplicateCaseId linked',
      'update_type': 'duplicate_link',
      'actor_name': actorName,
      'actor_role': role,
    });
  }

  /// RQF-389: broadcast ETA delay to residents.
  Future<void> broadcastEtaDelay({
    required String caseId,
    required int delayMinutes,
    String? reason,
  }) async {
    if (delayMinutes <= 0) {
      throw Exception('Delay must be at least 1 minute.');
    }

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not signed in.');

    final profile = await client
        .from('profiles')
        .select('role, full_name')
        .eq('id', userId)
        .maybeSingle();
    final role = profile?['role']?.toString() ?? 'first_responder';
    final actorName =
        profile?['full_name']?.toString() ?? 'Responder';

    final trimmed = reason?.trim() ?? '';
    final message = trimmed.isNotEmpty
        ? 'ETA delayed by $delayMinutes min — $trimmed'
        : 'ETA delayed by $delayMinutes min';

    await client.from('case_updates').insert({
      'case_id': caseId,
      'message': message,
      'update_type': 'eta_delay',
      'eta_delay_minutes': delayMinutes,
      'actor_name': actorName,
      'actor_role': role,
    });
  }

  /// RQF-389: candidate cases for duplicate linking (open + not yet linked
  /// + not the same case). Prioritises same priority / nearby coords.
  List<RescueCase> duplicateCandidates(
      List<RescueCase> all,
      RescueCase current,
      ) {
    final list = all
        .where((c) =>
    c.id != current.id &&
        c.status != 'resolved' &&
        c.duplicateOfCaseId == null)
        .toList();

    double? distance(RescueCase c) {
      final lat1 = current.latitude;
      final lng1 = current.longitude;
      final lat2 = c.latitude;
      final lng2 = c.longitude;
      if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
        return null;
      }
      final dLat = lat1 - lat2;
      final dLng = lng1 - lng2;
      return dLat * dLat + dLng * dLng;
    }

    list.sort((a, b) {
      final da = distance(a) ?? double.infinity;
      final db = distance(b) ?? double.infinity;
      return da.compareTo(db);
    });
    return list;
  }
}