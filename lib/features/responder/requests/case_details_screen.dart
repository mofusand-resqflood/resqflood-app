// ResQFlood | First Responder | Requests: Case details
//
// RQF-370: a responder opens a case, sees its latest status (Realtime),
// accepts it when it is still free, and moves it through the mission phases.
//
//  * Accept Mission is ONE update that only matches a case with no team and
//    status "pending". If two responders tap at the same time, only one
//    update matches and the other sees "Another unit has taken this mission."
//  * It assigns the responder's own team when they lead an available team
//    (teams.team_lead_id). Otherwise it stores the responder's own id,
//    because `cases` has no separate responder column.
//  * Phase updates reuse the RQF-362 MissionStatusButtons (ordered steps,
//    confirmation, time stamps). CaseMissionBackend lets that widget read and
//    write the `cases` table instead of `requests`.
//
// RQF-389: Quick Actions card with Broadcast ETA Delay and Link Duplicate
// Case. A linked duplicate keeps its record and shows a badge.
//
// RQF-447: Completed asks for the destination PPS and an optional household QR
// scan. The drop-off is saved on this case.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
 
import '../../../models/rescue_case.dart';
import '../../../services/case_service.dart';
import '../../../services/location_broadcast_service.dart';
import '../../../services/mission_service.dart';
import '../home/widgets/mission_status_buttons.dart';
import 'widgets/assign_team_sheet.dart';
import 'widgets/case_timeline.dart';
import 'widgets/incident_info_section.dart';
import 'widgets/visual_evidence_gallery.dart';
 
/// `cases.status` keeps two older words ("in_progress" and "resolved").
/// The mission buttons use the request words. This maps between them.
class CaseStatusMap {
  const CaseStatusMap._();
 
  /// Case word -> mission word.
  static String toMission(String status) => switch (status) {
    'in_progress' => 'on_the_way',
    'resolved' => 'rescued',
    _ => status,
  };
 
  /// Mission word -> case word.
  static String fromMission(String status) => switch (status) {
    'on_the_way' => 'in_progress',
    'rescued' => 'resolved',
    _ => status,
  };
 
  /// Text for the status badge.
  static String label(String status) => switch (toMission(status)) {
    'pending' => 'PENDING',
    'acknowledged' => 'ACKNOWLEDGED',
    'assigned' => 'ASSIGNED',
    'on_the_way' => 'EN ROUTE',
    'on_scene' => 'ON SCENE',
    'transporting' => 'TRANSPORTING TO PPS',
    'rescued' => 'COMPLETED',
    final other => other.toUpperCase().replaceAll('_', ' '),
  };
}
 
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
 
/// Lets [MissionStatusButtons] and [MissionService] work on `cases`.
/// The step order is enforced by the update itself: it only matches when the
/// case still has one of the allowed old statuses.
class CaseMissionBackend implements MissionStatusBackend {
  CaseMissionBackend([SupabaseClient? client]) : _client = client;
 
  final SupabaseClient? _client;
 
  SupabaseClient get _db => _client ?? Supabase.instance.client;
 
  @override
  Future<Map<String, dynamic>?> fetchCurrentMission({
    String? requestId,
  }) async => null;
 
  @override
  Future<String?> fetchStatus(String requestId) async {
    final row = await _db
        .from('cases')
        .select('status')
        .eq('id', requestId)
        .maybeSingle();
    final status = row?['status']?.toString();
    return status == null ? null : CaseStatusMap.toMission(status);
  }
 
  @override
  Future<Map<String, dynamic>?> updateRequestStatus({
    required String requestId,
    required String toStatus,
    required Set<String> fromStatuses,
  }) {
    final from = {for (final s in fromStatuses) CaseStatusMap.fromMission(s)};
    return _db
        .from('cases')
        .update({'status': CaseStatusMap.fromMission(toStatus)})
        .eq('id', requestId)
        .inFilter('status', from.toList())
        .select('id, status')
        .maybeSingle();
  }
 
  @override
  Future<Map<String, dynamic>> insertCaseUpdate({
    required String requestId,
    required String status,
    required String note,
  }) async {
    // The timeline shows who made the change, so use the profile name and role.
    final user = _db.auth.currentUser;
    Map<String, dynamic>? profile;
    if (user != null) {
      try {
        profile = await _db
            .from('profiles')
            .select('full_name, role')
            .eq('id', user.id)
            .maybeSingle();
      } catch (_) {
        profile = null;
      }
    }
    final name = (profile?['full_name']?.toString().trim().isNotEmpty ?? false)
        ? profile!['full_name'].toString().trim()
        : (user?.phone ?? 'Responder');
    final role = profile?['role']?.toString() ?? 'first_responder';
 
    final row = await _db.from('case_updates').insert({
      'case_id': requestId,
      'message': note.isNotEmpty ? note : 'Status updated to $status',
      'update_type': 'status',
      'status': CaseStatusMap.fromMission(status),
      'actor_name': name,
      'actor_role': role,
    }).select('id, created_at').single();
 
    return row;
  }
}
 
class CaseDetailsScreen extends StatelessWidget {
  final String caseId;
 
  /// RQF-371: tests pass a fake photo loader. In the app this stays null and
  /// photos come from Supabase Storage.
  final IncidentPhotoLoader? photoLoader;
 
  const CaseDetailsScreen({
    super.key,
    required this.caseId,
    this.photoLoader,
  });
 
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
 
    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        foregroundColor: Colors.black,
        title: Text(
          'Mission Briefing',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: Supabase.instance.client
            .from('cases')
            .stream(primaryKey: ['id'])
            .eq('id', caseId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError ||
              !snapshot.hasData ||
              snapshot.data!.isEmpty) {
            return const Center(child: Text('Mission data unavailable.'));
          }
 
          final rescueCase = RescueCase.fromJson(snapshot.data!.first);
          final priorityColor = _getPriorityColor(rescueCase.priority);
          final statusColor = _getStatusColor(rescueCase.status);
 
          return SingleChildScrollView(
            child: Column(
              children: [
                // --- HEADER BANNER ---
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 24,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: priorityColor,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${rescueCase.priority} PRIORITY',
                              style: textTheme.labelLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          Text(
                            rescueCase.caseRef,
                            style: textTheme.titleMedium?.copyWith(
                              color: Colors.white70,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        rescueCase.title,
                        style: textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                        ),
                      ),
                      if (rescueCase.isLinkedDuplicate) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Linked duplicate of ${rescueCase.duplicateOfCaseId}',
                            style: textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
 
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      // --- LOCATION CARD ---
                      _buildCard(
                        title: 'LOCATION',
                        icon: Icons.my_location,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                rescueCase.latitude != null &&
                                    rescueCase.longitude != null
                                    ? '${rescueCase.latitude!.toStringAsFixed(5)}, '
                                    '${rescueCase.longitude!.toStringAsFixed(5)}'
                                    : 'GPS Not Provided',
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (rescueCase.latitude != null &&
                                rescueCase.longitude != null)
                              FilledButton.icon(
                                onPressed: () => _openMap(
                                  rescueCase.latitude!,
                                  rescueCase.longitude!,
                                ),
                                icon: const Icon(Icons.navigation, size: 18),
                                label: const Text('NAVIGATE'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.blueGrey.shade800,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
 
                      const SizedBox(height: 16),
 
                      // --- RQF-371: INCIDENT INFORMATION AND PHOTO EVIDENCE ---
                      IncidentInfoSection(
                        headcount: rescueCase.headcount,
                        vulnerableTags: rescueCase.vulnerableTags,
                        aiDepthMinMeters: rescueCase.aiDepthMinMeters,
                        aiDepthMaxMeters: rescueCase.aiDepthMaxMeters,
                        waterDepthCategory: rescueCase.waterDepthCategory,
                        description: rescueCase.description,
                      ),
                      const SizedBox(height: 16),
                      VisualEvidenceGallery(
                        photoPaths: rescueCase.photoPaths,
                        photoLoader: photoLoader,
                      ),
 
                      const SizedBox(height: 16),
 
                      // --- MISSION STATUS AND CONTROLS ---
                      _buildCard(
                        title: 'MISSION STATUS',
                        icon: Icons.radar,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              key: const Key('case_status_badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: statusColor, width: 2),
                              ),
                              child: Text(
                                CaseStatusMap.label(rescueCase.status),
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: statusColor.withValues(alpha: 0.9),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            if (rescueCase.assignedTeamId == null) ...[
                              SizedBox(
                                width: double.infinity,
                                height: 60, // Large button for gloves.
                                child: FilledButton(
                                  key: const Key('accept_mission_button'),
                                  onPressed: () =>
                                      _acceptMission(context, rescueCase),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.green.shade600,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.check_circle,
                                        size: 28,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 12),
                                      Text(
                                        'ACCEPT MISSION',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              // RQF-365: dispatchers and team leads can still
                              // choose the team themselves.
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  key: const Key('assign_team_button'),
                                  onPressed: () =>
                                      showModalBottomSheet<void>(
                                        context: context,
                                        isScrollControlled: true,
                                        builder: (_) => AssignTeamSheet(
                                          caseId: rescueCase.id,
                                          caseRef: rescueCase.caseRef,
                                        ),
                                      ),
                                  icon: const Icon(Icons.groups_outlined),
                                  label: const Text('ASSIGN A TEAM'),
                                ),
                              ),
                            ] else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'UPDATE PHASE:',
                                    style: textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  _CasePhaseControls(
                                    caseId: rescueCase.id,
                                    status: rescueCase.status,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
 
                      const SizedBox(height: 16),
 
                      // --- RQF-389: QUICK ACTIONS (ETA delay + duplicate link) ---
                      _buildCard(
                        title: 'QUICK ACTIONS',
                        icon: Icons.flash_on,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton.icon(
                              key: const Key('eta_delay_button'),
                              onPressed: () =>
                                  _openEtaDelayDialog(context, rescueCase),
                              icon: const Icon(Icons.schedule),
                              label: const Text('Broadcast ETA Delay'),
                            ),
                            const SizedBox(height: 8),
                            if (rescueCase.isLinkedDuplicate)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border:
                                  Border.all(color: Colors.amber.shade300),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.link,
                                        size: 16, color: Colors.amber.shade900),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Linked duplicate of '
                                            '${rescueCase.duplicateOfCaseId}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.amber.shade900,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              // Only dispatchers and team leads can link, so
                              // other roles do not see the button.
                              FutureBuilder<String?>(
                                future: CaseService.currentRole(),
                                builder: (context, roleSnapshot) {
                                  final role = roleSnapshot.data;
                                  if (role != 'dispatcher' &&
                                      role != 'team_lead') {
                                    return const SizedBox.shrink();
                                  }
                                  return OutlinedButton.icon(
                                    key: const Key('link_duplicate_button'),
                                    onPressed: () => _openDuplicateLinkSheet(
                                      context,
                                      rescueCase,
                                    ),
                                    icon: const Icon(Icons.link),
                                    label: const Text('Link Duplicate Case'),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),
 
                      // --- RQF-374: CASE HISTORY TIMELINE ---
                      _buildCard(
                        title: 'CASE HISTORY TIMELINE',
                        icon: Icons.history,
                        child: CaseTimeline(caseId: rescueCase.id),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
 
  Widget _buildCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Colors.blueGrey.shade700),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                  color: Colors.blueGrey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
 
  Color _getPriorityColor(String priority) {
    switch (priority) {
      case 'P1':
        return Colors.red.shade800;
      case 'P2':
        return Colors.orange.shade800;
      case 'P3':
        return Colors.blue.shade800;
      default:
        return Colors.grey.shade800;
    }
  }
 
  Color _getStatusColor(String status) {
    switch (CaseStatusMap.toMission(status)) {
      case 'rescued':
        return Colors.green;
      case 'transporting':
        return Colors.teal;
      case 'on_scene':
        return Colors.orange;
      case 'on_the_way':
        return Colors.blue;
      case 'assigned':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }
 
  Future<void> _openMap(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
 
  Future<void> _acceptMission(
      BuildContext context,
      RescueCase rescueCase,
      ) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text, Color color) {
      messenger.showSnackBar(
        SnackBar(content: Text(text), backgroundColor: color),
      );
    }
 
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) {
      say('Sign in again to accept a mission.', Colors.red);
      return;
    }
 
    try {
      // `teams` only knows its lead, so "my team" is a team I lead.
      var ledTeamIds = <String>[];
      try {
        final rows = await db
            .from('teams')
            .select('id')
            .eq('team_lead_id', userId)
            .eq('status', 'available');
        ledTeamIds = [for (final row in rows) row['id'].toString()];
      } catch (_) {
        ledTeamIds = <String>[];
      }
 
      final assignee = CaseAccept.pickAssignee(
        userId: userId,
        ledTeamIds: ledTeamIds,
      );
 
      // One update: it only matches while the case is still free, so two
      // responders tapping together cannot both win.
      final taken = await db
          .from('cases')
          .update({'assigned_team_id': assignee, 'status': 'assigned'})
          .eq('id', rescueCase.id)
          .isFilter('assigned_team_id', null)
          .eq('status', 'pending')
          .select('id')
          .maybeSingle();
 
      if (taken == null) {
        say('ABORT: Another unit has taken this mission.', Colors.red);
        return;
      }
 
      if (assignee != userId) {
        try {
          await db
              .from('teams')
              .update({'status': 'deployed'})
              .eq('id', assignee);
        } catch (_) {
          // The mission is accepted; the team badge can be fixed later.
        }
      }
 
      say('MISSION ACCEPTED. Proceed to location.', Colors.green);
    } catch (e) {
      say('Error: $e', Colors.red);
    }
  }

  // ---------------------------------------------------------------------
  // RQF-389: Broadcast ETA Delay
  // ---------------------------------------------------------------------

  Future<void> _openEtaDelayDialog(
      BuildContext context,
      RescueCase rescueCase,
      ) async {
    final messenger = ScaffoldMessenger.of(context);
    final reasonController = TextEditingController();
    int delayMinutes = 30;

    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Broadcast ETA Delay'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Notify the resident of an updated ETA.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                Text(
                  'Delay: $delayMinutes minutes',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Slider(
                  value: delayMinutes.toDouble(),
                  min: 10,
                  max: 180,
                  divisions: 17,
                  label: '$delayMinutes min',
                  onChanged: (v) => setDialogState(
                        () => delayMinutes = v.round(),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [15, 30, 60, 120].map((m) {
                    return ChoiceChip(
                      label: Text('$m min'),
                      selected: delayMinutes == m,
                      onSelected: (_) =>
                          setDialogState(() => delayMinutes = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Reason (optional)',
                    hintText: 'e.g. heavy traffic, blocked bridge',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('eta_delay_send_button'),
              onPressed: () => Navigator.pop(dialogContext, delayMinutes),
              child: const Text('Broadcast'),
            ),
          ],
        ),
      ),
    );

    if (picked == null) return;

    try {
      await CaseService().broadcastEtaDelay(
        caseId: rescueCase.id,
        delayMinutes: picked,
        reason: reasonController.text.trim(),
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text('ETA delay of $picked min broadcast to resident.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not broadcast: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ---------------------------------------------------------------------
  // RQF-389: Link Duplicate Case
  // ---------------------------------------------------------------------

  Future<void> _openDuplicateLinkSheet(
      BuildContext context,
      RescueCase current,
      ) async {
    final messenger = ScaffoldMessenger.of(context);
    final service = CaseService();

    final picked = await showModalBottomSheet<RescueCase>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DuplicateLinkSheet(
        current: current,
        service: service,
      ),
    );

    if (picked == null) return;

    try {
      await service.linkDuplicateCase(
        duplicateCaseId: current.id,
        primaryCaseId: picked.id,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${current.caseRef} linked as duplicate of ${picked.caseRef}.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not link: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

/// RQF-389: bottom sheet to pick the primary case for duplicate linking.
class _DuplicateLinkSheet extends StatelessWidget {
  const _DuplicateLinkSheet({
    required this.current,
    required this.service,
  });

  final RescueCase current;
  final CaseService service;

  String _candidateSubtitle(RescueCase c) {
    final meters = CaseService.distanceMeters(current, c);
    final distance = meters == null
        ? 'location unknown'
        : meters < 1000
            ? '${meters.round()} m away'
            : '${(meters / 1000).toStringAsFixed(1)} km away';
    return '${c.priority} · ${c.status} · $distance';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      height: 480,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Link ${current.caseRef} as duplicate of…',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pick the primary case. Neither case is deleted; a duplicate link '
                'is stored and both timelines get an update.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: StreamBuilder<List<RescueCase>>(
              stream: service.getCases(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = snapshot.data ?? const <RescueCase>[];
                final candidates = service.duplicateCandidates(all, current);
                if (candidates.isEmpty) {
                  return const Center(
                    child: Text('No other open cases to link.'),
                  );
                }
                return ListView.builder(
                  itemCount: candidates.length,
                  itemBuilder: (context, index) {
                    final c = candidates[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          '${c.caseRef} · ${c.title}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(_candidateSubtitle(c)),
                        trailing: FilledButton(
                          onPressed: () => Navigator.pop(context, c),
                          child: const Text('Link'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
 
/// The mission buttons need a broadcast service, but case updates are not
/// GPS missions, so this one sends nothing.
class _CaseBroadcast extends LocationBroadcastService {
  @override
  Future<TeamLocationPayload?> onMissionStatusUpdated(
      ResponderMissionStatus nextStatus, {
        String? requestId,
        String? teamId,
        String? stationId,
        String? responderId,
      }) async => null;
}
 
/// The RQF-362 mission buttons, pointed at a `cases` row.
/// No GPS is sent and nothing is queued offline for cases, so a missing
/// connection shows an error instead.
class _CasePhaseControls extends StatefulWidget {
  const _CasePhaseControls({required this.caseId, required this.status});
 
  final String caseId;
  final String status;
 
  @override
  State<_CasePhaseControls> createState() => _CasePhaseControlsState();
}
 
class _CasePhaseControlsState extends State<_CasePhaseControls> {
  late final LocationBroadcastService _broadcast = _CaseBroadcast();
  late final MissionService _service = MissionService(
    backend: CaseMissionBackend(),
    recordDropoff: MissionService.recordCaseDropoff, // RQF-447
  );
 
  @override
  void dispose() {
    _broadcast.dispose();
    super.dispose();
  }
 
  @override
  Widget build(BuildContext context) {
    return MissionStatusButtons(
      broadcastService: _broadcast,
      requestId: widget.caseId,
      missionService: _service,
      requestStatus: CaseStatusMap.toMission(widget.status),
      queueOffline: (requestId, step) async {
        throw StateError('Offline updates are not used for cases.');
      },
    );
  }
}