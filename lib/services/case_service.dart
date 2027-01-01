import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/aid_pledge.dart';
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
      throw Exception(
        'Permission denied. Only dispatchers and team leads can assign teams.',
      );
    }
  }

  /// RQF-365: a case that already has a team cannot be assigned again.
  static void ensureNotAssigned(Map<String, dynamic>? currentCase) {
    if (currentCase == null) throw Exception('Case not found.');
    if (currentCase['assigned_team_id'] != null) {
      throw Exception('This case has already been assigned to a team.');
    }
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

    // A. Check user role (Only dispatchers and team leads)
    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();
    final role = profile?['role'];

    ensureCanAssign(role);

    // B. Block double assignment
    final currentCase = await client
        .from('cases')
        .select('assigned_team_id')
        .eq('id', caseId)
        .maybeSingle();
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
      throw Exception('This case has already been assigned to a team.');
    }

    // D. Update the team status
    await client.from('teams').update({'status': 'deployed'}).eq('id', teamId);
  }

  /// RQF-389: the longest ETA delay a responder can broadcast.
  static const int maxEtaDelayMinutes = 720;

  /// RQF-389: the text saved in the case update for an ETA delay.
  static String etaDelayMessage(int delayMinutes, String? reason) {
    final trimmed = reason?.trim() ?? '';
    return trimmed.isNotEmpty
        ? 'ETA delayed by $delayMinutes min — $trimmed'
        : 'ETA delayed by $delayMinutes min';
  }

  /// RQF-389: checks the delay before anything is saved.
  static void ensureValidDelay(int delayMinutes) {
    if (delayMinutes < 1 || delayMinutes > maxEtaDelayMinutes) {
      throw Exception(
        'Delay must be between 1 and $maxEtaDelayMinutes minutes.',
      );
    }
  }

  /// RQF-389: only dispatchers and team leads may link duplicate cases.
  static void ensureCanLinkDuplicate(Object? role) {
    if (role != 'dispatcher' && role != 'team_lead') {
      throw Exception(
        'Only dispatchers or team leads can link duplicate cases.',
      );
    }
  }

  static String? _roleUserId;
  static Future<String?>? _roleLookup;

  /// RQF-389: the signed-in user's role, or null when it cannot be read
  /// (not signed in, offline). It is read once per user.
  static Future<String?> currentRole() {
    final String? userId;
    try {
      userId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return Future<String?>.value(null);
    }
    if (userId == null) return Future<String?>.value(null);

    if (_roleUserId != userId || _roleLookup == null) {
      _roleUserId = userId;
      _roleLookup = Supabase.instance.client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle()
          .then<String?>((row) => row?['role']?.toString())
          .catchError((Object _) {
            // Try again next time (for example after the network returns).
            _roleLookup = null;
            return null;
          });
    }
    return _roleLookup!;
  }

  /// RQF-389: one case cannot be linked twice, and a link cannot make a
  /// chain (a duplicate of a duplicate) or point a case at itself.
  static void ensureCanLink({
    required Map<String, dynamic>? duplicate,
    required Map<String, dynamic>? primary,
    required bool duplicateHasDuplicates,
  }) {
    if (duplicate == null || primary == null) {
      throw Exception('Case not found.');
    }
    if (duplicate['duplicate_of_case_id'] != null) {
      throw Exception('This case is already linked as a duplicate.');
    }
    if (primary['duplicate_of_case_id'] != null) {
      throw Exception(
        'The chosen primary case is itself a duplicate. Pick the main case.',
      );
    }
    if (duplicateHasDuplicates) {
      throw Exception(
        'Other cases are linked to this case. Link those to the primary '
        'case instead.',
      );
    }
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
    final actorName = profile?['full_name']?.toString() ?? 'Responder';

    ensureCanLinkDuplicate(role);

    final duplicate = await client
        .from('cases')
        .select('id, duplicate_of_case_id')
        .eq('id', duplicateCaseId)
        .maybeSingle();
    final primary = await client
        .from('cases')
        .select('id, duplicate_of_case_id')
        .eq('id', primaryCaseId)
        .maybeSingle();
    final linkedToDuplicate = await client
        .from('cases')
        .select('id')
        .eq('duplicate_of_case_id', duplicateCaseId)
        .limit(1);
    ensureCanLink(
      duplicate: duplicate,
      primary: primary,
      duplicateHasDuplicates: linkedToDuplicate.isNotEmpty,
    );

    // The update only matches while the case is still not linked, so two
    // dispatchers tapping together cannot both link it.
    final linked = await client
        .from('cases')
        .update({'duplicate_of_case_id': primaryCaseId, 'is_duplicate': true})
        .eq('id', duplicateCaseId)
        .isFilter('duplicate_of_case_id', null)
        .select('id')
        .maybeSingle();
    if (linked == null) {
      throw Exception('Could not link this case. It may already be linked.');
    }

    // One insert for both timelines, so both get the update or neither does.
    await client.from('case_updates').insert([
      {
        'case_id': duplicateCaseId,
        'message': 'Linked as duplicate of primary case $primaryCaseId',
        'update_type': 'duplicate_link',
        'actor_name': actorName,
        'actor_role': role,
      },
      {
        'case_id': primaryCaseId,
        'message': 'Duplicate case $duplicateCaseId linked',
        'update_type': 'duplicate_link',
        'actor_name': actorName,
        'actor_role': role,
      },
    ]);
  }

  /// RQF-389: broadcast an ETA delay on a case in the `cases` list.
  /// This writes a timestamped row to that case's history.
  /// To notify a resident, use [MissionService.broadcastEtaDelay] on the
  /// resident's request.
  Future<void> broadcastEtaDelay({
    required String caseId,
    required int delayMinutes,
    String? reason,
  }) async {
    ensureValidDelay(delayMinutes);

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not signed in.');

    final profile = await client
        .from('profiles')
        .select('role, full_name')
        .eq('id', userId)
        .maybeSingle();
    final role = profile?['role']?.toString() ?? 'first_responder';
    final actorName = profile?['full_name']?.toString() ?? 'Responder';

    await client.from('case_updates').insert({
      'case_id': caseId,
      'message': etaDelayMessage(delayMinutes, reason),
      'update_type': 'eta_delay',
      'eta_delay_minutes': delayMinutes,
      'actor_name': actorName,
      'actor_role': role,
    });
  }

  /// RQF-389: distance in metres between two cases, or null when one has no
  /// location.
  static double? distanceMeters(RescueCase a, RescueCase b) {
    final lat1 = a.latitude;
    final lng1 = a.longitude;
    final lat2 = b.latitude;
    final lng2 = b.longitude;
    if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
      return null;
    }
    const earthRadius = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * earthRadius * math.asin(math.sqrt(h.toDouble()));
  }

  /// RQF-389: candidate cases for duplicate linking: open, not already
  /// linked as a duplicate, and not the same case. Nearest first. Cases
  /// without a location come last.
  List<RescueCase> duplicateCandidates(
    List<RescueCase> all,
    RescueCase current,
  ) {
    final list = all
        .where(
          (c) =>
              c.id != current.id &&
              c.status != 'resolved' &&
              !c.isLinkedDuplicate,
        )
        .toList();

    list.sort((a, b) {
      final da = distanceMeters(current, a) ?? double.infinity;
      final db = distanceMeters(current, b) ?? double.infinity;
      return da.compareTo(db);
    });
    return list;
  }

  // --- RQF-443: Incoming Aid Pledge Review ---

  /// RQF-443: only dispatchers and team leads may approve or reject pledges.
  static void ensureCanReviewPledge(Object? role) {
    if (role != 'dispatcher' && role != 'team_lead') {
      throw Exception(
        'Permission denied. Only dispatchers and team leads can review aid pledges.',
      );
    }
  }

  /// RQF-443: rejection requires a non-empty reason.
  static void ensureValidRejectionReason(String reason) {
    if (reason.trim().isEmpty) {
      throw Exception('Please provide a reason for rejecting this pledge.');
    }
  }

  /// RQF-443: live stream of all Offered (`pledged`) aid pledges.
  /// Returns an error stream when Supabase is not started (e.g. widget tests).
  Stream<List<AidPledge>> watchOfferedPledges() {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Stream.error(StateError('Supabase is not initialised.'));
    }
    return client
        .from('aid_pledges')
        .stream(primaryKey: ['id'])
        .eq('status', AidPledge.toDbStatus(AidPledge.statusOffered))
        .order('created_at', ascending: true)
        .map((rows) => rows.map(AidPledge.fromJson).toList());
  }

  /// RQF-443: approve an Offered pledge (DB: `pledged` -> `in_transit`).
  /// Enforced by both this check and `aid_pledges` RLS.
  Future<void> approvePledge(String pledgeId) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('You must be signed in to approve a pledge.');
    }

    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();
    ensureCanReviewPledge(profile?['role']);

    final updated = await client
        .from('aid_pledges')
        .update({
          'status': AidPledge.toDbStatus(AidPledge.statusAccepted),
          'rejection_reason': null,
          'reviewed_by': userId,
          'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', pledgeId)
        .eq('status', AidPledge.toDbStatus(AidPledge.statusOffered))
        .select('id')
        .maybeSingle();

    if (updated == null) {
      throw Exception(
        'Could not approve pledge. It may have already been reviewed.',
      );
    }
  }

  /// RQF-443: reject an Offered pledge (DB: `pledged` -> `rejected`) with a
  /// mandatory reason. Enforced by both this check and `aid_pledges` RLS.
  Future<void> rejectPledge({
    required String pledgeId,
    required String reason,
  }) async {
    ensureValidRejectionReason(reason);

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('You must be signed in to reject a pledge.');
    }

    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', userId)
        .maybeSingle();
    ensureCanReviewPledge(profile?['role']);

    final updated = await client
        .from('aid_pledges')
        .update({
          'status': AidPledge.toDbStatus(AidPledge.statusRejected),
          'rejection_reason': reason.trim(),
          'reviewed_by': userId,
          'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', pledgeId)
        .eq('status', AidPledge.toDbStatus(AidPledge.statusOffered))
        .select('id')
        .maybeSingle();

    if (updated == null) {
      throw Exception(
        'Could not reject pledge. It may have already been reviewed.',
      );
    }
  }
}
