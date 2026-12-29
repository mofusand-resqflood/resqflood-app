// ResQFlood | First Responder | Requests: Accept a mission once (RQF-450)
//
// Moved here from case_details_screen.dart (RQF-370), so it can be tested.
// The rule is the same: ONE update that only matches a free case. The case ID
// with the assignee is the idempotency key. When the update matches nothing,
// the case is read again: if it is already ours, a repeated tap or a lost
// answer was the reason, and that is a success.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/submit_guard.dart';

/// Who a case is assigned to when a responder accepts it.
class CaseAccept {
  const CaseAccept._();

  /// The first team the responder leads, or the responder's own id.
  static String pickAssignee({
    required String userId,
    required List<String> ledTeamIds,
  }) {
    return ledTeamIds.isNotEmpty ? ledTeamIds.first : userId;
  }
}

enum AcceptOutcome { accepted, takenByOther }

/// Database calls of [MissionAcceptService]. Tests replace this with a fake.
class MissionAcceptBackend {
  const MissionAcceptBackend();

  SupabaseClient get _db => Supabase.instance.client;

  String? get userId => _db.auth.currentUser?.id;

  /// Teams led by [userId]. `teams` only knows its lead.
  Future<List<({String id, bool available})>> ledTeams(String userId) async {
    final rows = await _db
        .from('teams')
        .select('id, status')
        .eq('team_lead_id', userId);
    return [
      for (final row in rows)
        (id: row['id'].toString(), available: row['status'] == 'available'),
    ];
  }

  /// True when the case was free and now belongs to [assignee].
  Future<bool> claim(String caseId, String assignee) async {
    final row = await _db
        .from('cases')
        .update({'assigned_team_id': assignee, 'status': 'assigned'})
        .eq('id', caseId)
        .isFilter('assigned_team_id', null)
        .eq('status', 'pending')
        .select('id')
        .maybeSingle();
    return row != null;
  }

  Future<String?> assigneeOf(String caseId) async {
    final row = await _db
        .from('cases')
        .select('assigned_team_id')
        .eq('id', caseId)
        .maybeSingle();
    return row?['assigned_team_id']?.toString();
  }

  Future<void> markDeployed(String teamId) =>
      _db.from('teams').update({'status': 'deployed'}).eq('id', teamId);
}

class MissionAcceptService {
  MissionAcceptService({this.backend = const MissionAcceptBackend()});

  static const Duration requestTimeout = Duration(seconds: 20);

  final MissionAcceptBackend backend;
  final SubmitGuard _guard = SubmitGuard();

  /// Accepts [caseId] for the signed-in responder. Safe to call again.
  Future<AcceptOutcome> accept(String caseId) =>
      _guard.run(caseId, () => _acceptOnce(caseId).timeout(requestTimeout));

  Future<AcceptOutcome> _acceptOnce(String caseId) async {
    final userId = backend.userId;
    if (userId == null) {
      throw const AuthException('Sign in again to accept a mission.');
    }

    var teams = <({String id, bool available})>[];
    try {
      teams = await backend.ledTeams(userId);
    } catch (_) {
      // Without a team the case is assigned to the responder.
    }

    var assignee = CaseAccept.pickAssignee(
      userId: userId,
      ledTeamIds: [
        for (final team in teams)
          if (team.available) team.id,
      ],
    );

    if (!await backend.claim(caseId, assignee)) {
      final current = await backend.assigneeOf(caseId);
      final mine = {userId, for (final team in teams) team.id};
      if (current == null || !mine.contains(current)) {
        return AcceptOutcome.takenByOther;
      }
      assignee = current;
    }

    if (assignee != userId) {
      try {
        await backend.markDeployed(assignee);
      } catch (_) {
        // The mission is accepted; the team badge can be fixed later.
      }
    }
    return AcceptOutcome.accepted;
  }
}
