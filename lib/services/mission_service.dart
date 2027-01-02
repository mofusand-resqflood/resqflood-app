// ResQFlood | First Responder | Home
//
// RQF-362: Mission status updates.
// Moves the responder's current mission through
// En Route -> On Scene -> Transporting to PPS -> Completed (in order only),
// writes the new status to `requests` (which the resident tracking screen
// already watches) and adds a timestamped row to `case_updates`.
//
// RQF-447: Completed can carry a PPS drop-off. It is saved first, with the
// destination PPS, the server time and the optional anonymous household ID.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'case_service.dart';
import 'location_broadcast_service.dart';

/// The four mission steps a first responder can tap, in the only allowed
/// order.
enum MissionStep {
  enRoute,
  onScene,
  transporting,
  completed;

  /// Text on the responder's button.
  String get label => switch (this) {
    enRoute => 'En Route',
    onScene => 'On Scene',
    transporting => 'Transporting to PPS',
    completed => 'Completed',
  };

  /// Value saved in `requests.status` and `case_updates.status`.
  /// These are the values the resident tracking screen already understands
  /// (see SosRequest.statusLabel).
  String get requestStatus => switch (this) {
    enRoute => 'on_the_way',
    onScene => 'on_scene',
    transporting => 'transporting',
    completed => 'rescued',
  };

  /// The resident tracking step shown on the resident's Active Request
  /// screen for this mission step. Must match SosRequest.statusLabel.
  String get residentStepLabel => switch (this) {
    enRoute => 'Team on the way',
    onScene => 'Team at your location',
    transporting => 'Transport in progress',
    completed => 'Rescue completed',
  };

  /// Matching status for the RQF-363 team GPS broadcast.
  ResponderMissionStatus get broadcastStatus => switch (this) {
    enRoute => ResponderMissionStatus.enRoute,
    onScene => ResponderMissionStatus.onScene,
    transporting => ResponderMissionStatus.transporting,
    completed => ResponderMissionStatus.completed,
  };

  /// Request statuses this step is allowed to start from.
  /// This is what enforces the order.
  Set<String> get allowedFromStatuses => switch (this) {
    enRoute => const {'pending', 'acknowledged', 'assigned'},
    onScene => const {'on_the_way'},
    transporting => const {'on_scene'},
    completed => const {'transporting'},
  };

  /// True when this step needs a confirm dialog before it is saved.
  bool get needsConfirmation => this == completed;
}

/// Order rules shared by the service and the buttons.
class MissionStatusFlow {
  const MissionStatusFlow._();

  /// Request statuses that still count as an open mission.
  static const Set<String> openStatuses = {
    'pending',
    'acknowledged',
    'assigned',
    'on_the_way',
    'on_scene',
    'transporting',
  };

  /// The next step the responder may tap, or null when the mission is
  /// finished, cancelled, or the status is unknown.
  static MissionStep? nextStep(String? requestStatus) {
    for (final step in MissionStep.values) {
      if (step.allowedFromStatuses.contains(requestStatus)) return step;
    }
    return null;
  }

  /// The last step already reached, or null if the team has not left yet.
  static MissionStep? reachedStep(String? requestStatus) {
    for (final step in MissionStep.values.reversed) {
      if (step.requestStatus == requestStatus) return step;
    }
    return null;
  }

  /// True only when [step] is exactly the next step after [requestStatus].
  static bool canMoveTo(String? requestStatus, MissionStep step) =>
      nextStep(requestStatus) == step;
}

/// The responder's current mission, read from `requests`.
class CurrentMission {
  const CurrentMission({
    required this.requestId,
    required this.status,
    this.address,
    this.latitude,
    this.longitude,
    this.etaMinutes,
    this.updatedAt,
  });

  final String requestId;
  final String status;

  /// Text address. `requests` has no address column yet, so this is
  /// normally null and the card shows the GPS point instead.
  final String? address;
  final double? latitude;
  final double? longitude;
  final int? etaMinutes;
  final DateTime? updatedAt;

  /// Short case ID for the card, for example "#3F2A9C1D".
  /// `requests` has no case reference column, so the first 8 characters
  /// of the UUID are used.
  String get caseId {
    final compact = requestId.replaceAll('-', '').toUpperCase();
    return '#${compact.length > 8 ? compact.substring(0, 8) : compact}';
  }

  String get addressLabel {
    final text = address?.trim();
    if (text != null && text.isNotEmpty) return text;
    if (latitude != null && longitude != null) {
      return 'GPS ${latitude!.toStringAsFixed(5)}, '
          '${longitude!.toStringAsFixed(5)}';
    }
    return 'Location not available';
  }

  String get etaLabel {
    final eta = etaMinutes;
    if (eta == null) return 'Not set';
    if (eta <= 1) return 'About 1 min';
    return 'About $eta min';
  }

  CurrentMission copyWith({String? status, DateTime? updatedAt}) {
    return CurrentMission(
      requestId: requestId,
      status: status ?? this.status,
      address: address,
      latitude: latitude,
      longitude: longitude,
      etaMinutes: etaMinutes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory CurrentMission.fromRow(Map<String, dynamic> row) {
    double? toDouble(dynamic value) =>
        value is num ? value.toDouble() : double.tryParse('${value ?? ''}');

    int? toInt(dynamic value) =>
        value is int ? value : int.tryParse('${value ?? ''}');

    DateTime? toDate(dynamic value) =>
        value == null ? null : DateTime.tryParse(value.toString());

    return CurrentMission(
      requestId: row['id'].toString(),
      status: (row['status'] ?? 'pending').toString(),
      address: row['address']?.toString(),
      latitude: toDouble(row['latitude']),
      longitude: toDouble(row['longitude']),
      etaMinutes: toInt(row['last_known_eta_minutes']),
      updatedAt: toDate(row['updated_at']),
    );
  }
}

/// RQF-447: where the responder dropped the family off.
class PpsDropoff {
  const PpsDropoff({
    required this.shelterId,
    required this.shelterName,
    this.householdCode,
  });

  final String shelterId;
  final String shelterName;

  /// Anonymous household ID from the QR pass, for example `HH-8402`. Null when
  /// it was not scanned.
  final String? householdCode;

  /// Case history text when the drop-off itself could not be sent (offline).
  String get offlineNote =>
      'Dropped off at PPS: $shelterName. The PPS was not notified (no signal)';
}

/// RQF-447: what the server did with the drop-off.
class PpsDropoffResult {
  const PpsDropoffResult({
    required this.shelterName,
    required this.result,
    required this.managerNotified,
    this.householdCode,
    this.peopleCount,
    this.droppedOffAt,
  });

  final String shelterName;

  /// checked_in, already_here, at_another_pps, shelter_full, shelter_closed,
  /// details_missing or not_scanned.
  final String result;

  /// False when the PPS has no approved Shelter Manager account.
  final bool managerNotified;
  final String? householdCode;
  final int? peopleCount;
  final DateTime? droppedOffAt;

  factory PpsDropoffResult.fromJson(Map<String, dynamic> json) {
    return PpsDropoffResult(
      shelterName: json['shelter_name']?.toString() ?? 'PPS',
      result: json['result']?.toString() ?? 'not_scanned',
      managerNotified: json['manager_notified'] == true,
      householdCode: json['household_code']?.toString(),
      peopleCount: (json['people_count'] as num?)?.toInt(),
      droppedOffAt: DateTime.tryParse('${json['dropped_off_at'] ?? ''}'),
    );
  }

  /// Message for the responder after the mission is completed.
  String get message {
    final code = householdCode ?? 'The household';
    final arrival = switch (result) {
      'checked_in' => '$code is checked in ($peopleCount people).',
      'already_here' => '$code was already checked in here.',
      'at_another_pps' =>
        '$code is still checked in at another PPS, so the count was not '
            'changed.',
      'shelter_full' => '$code is not checked in: the PPS is full.',
      'shelter_closed' => '$code is not checked in: the PPS is closed.',
      'details_missing' =>
        '$code is not checked in: the household details are not complete.',
      _ => 'No household was scanned, so the PPS must check the family in.',
    };
    final notice = managerNotified
        ? 'The Shelter Manager was notified.'
        : 'This PPS has no Shelter Manager in the app. Tell the PPS yourself.';
    return 'Drop-off saved at $shelterName. $arrival $notice';
  }
}

/// RQF-447: the server refused the drop-off, for example because the household
/// ID does not exist. The mission is not completed yet.
class PpsDropoffException implements Exception {
  const PpsDropoffException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Saves the drop-off of one mission. Tests replace this with a fake.
typedef PpsDropoffRecorder =
    Future<PpsDropoffResult> Function(String missionId, PpsDropoff dropoff);

/// Result of one saved status change.
class MissionStatusUpdate {
  const MissionStatusUpdate({
    required this.requestId,
    required this.step,
    required this.previousStatus,
    required this.timestamp,
    required this.historySaved,
    this.dropoff,
  });

  final String requestId;
  final MissionStep step;
  final String previousStatus;

  /// Server time of the change (case_updates.created_at, or
  /// requests.updated_at if the history row could not be saved).
  final DateTime timestamp;

  /// False when `requests` was updated but the `case_updates` row failed.
  final bool historySaved;

  /// RQF-447: the saved PPS drop-off, or null when there was none.
  final PpsDropoffResult? dropoff;
}

/// Thrown when a step is tapped out of order, or another device already
/// changed the status.
class MissionStatusOrderException implements Exception {
  const MissionStatusOrderException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Database calls used by [MissionService]. Tests replace this with a fake.
abstract class MissionStatusBackend {
  Future<Map<String, dynamic>?> fetchCurrentMission({String? requestId});

  /// Reads the request's current status, or null if it is not visible.
  Future<String?> fetchStatus(String requestId);

  /// Updates `requests.status` only if the current status is one of
  /// [fromStatuses]. Returns the updated row (id, status, updated_at), or
  /// null when no row matched.
  Future<Map<String, dynamic>?> updateRequestStatus({
    required String requestId,
    required String toStatus,
    required Set<String> fromStatuses,
  });

  /// Inserts one `case_updates` row. Returns the row (id, created_at).
  Future<Map<String, dynamic>> insertCaseUpdate({
    required String requestId,
    required String status,
    required String note,
  });
}

/// The teams this responder belongs to or leads. Empty when there is none or
/// the list cannot be read.
Future<List<String>> fetchTeamIds(SupabaseClient db, String userId) async {
  final ids = <String>{};
  try {
    final rows = await db
        .from('team_memberships')
        .select('team_id')
        .eq('profile_id', userId);
    ids.addAll(rows.map((row) => '${row['team_id']}'));
  } catch (_) {
    // Fall back to the teams this responder leads.
  }
  try {
    final rows = await db.from('teams').select('id').eq('team_lead_id', userId);
    ids.addAll(rows.map((row) => '${row['id']}'));
  } catch (_) {
    // Fall back to the directly assigned mission.
  }
  return ids.toList();
}

/// Missions given to this responder directly or to one of their teams.
String missionFilter(String userId, List<String> teamIds) {
  final direct = 'assigned_responder_id.eq.$userId';
  return teamIds.isEmpty
      ? direct
      : '$direct,assigned_team_id.in.(${teamIds.join(',')})';
}

class SupabaseMissionStatusBackend implements MissionStatusBackend {
  SupabaseMissionStatusBackend([SupabaseClient? client]) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _missionColumns =
      'id, status, latitude, longitude, last_known_eta_minutes, updated_at';

  @override
  Future<Map<String, dynamic>?> fetchCurrentMission({
    String? requestId,
  }) async {
    final userId = _db.auth.currentUser?.id;
    if (userId == null) return null;

    if (requestId != null && requestId.isNotEmpty) {
      return _db
          .from('requests')
          .select(_missionColumns)
          .eq('id', requestId)
          .inFilter('status', MissionStatusFlow.openStatuses.toList())
          .maybeSingle();
    }

    final assignedTo = missionFilter(userId, await fetchTeamIds(_db, userId));

    return _db
        .from('requests')
        .select(_missionColumns)
        .or(assignedTo)
        .inFilter('status', MissionStatusFlow.openStatuses.toList())
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
  }

  @override
  Future<String?> fetchStatus(String requestId) async {
    final row = await _db
        .from('requests')
        .select('status')
        .eq('id', requestId)
        .maybeSingle();
    return row?['status']?.toString();
  }

  @override
  Future<Map<String, dynamic>?> updateRequestStatus({
    required String requestId,
    required String toStatus,
    required Set<String> fromStatuses,
  }) {
    return _db
        .from('requests')
        .update({'status': toStatus})
        .eq('id', requestId)
        .inFilter('status', fromStatuses.toList())
        .select('id, status, updated_at')
        .maybeSingle();
  }

  @override
  Future<Map<String, dynamic>> insertCaseUpdate({
    required String requestId,
    required String status,
    required String note,
  }) {
    // author_id and created_at use the database defaults
    // (auth.uid() and now()), so the timestamp is server time.
    return _db
        .from('case_updates')
        .insert({'request_id': requestId, 'status': status, 'note': note})
        .select('id, created_at')
        .single();
  }
}

class MissionService {
  MissionService({
    MissionStatusBackend? backend,
    PpsDropoffRecorder? recordDropoff,
  }) : _backend = backend ?? SupabaseMissionStatusBackend(),
       _recordDropoff = recordDropoff ?? recordRequestDropoff;

  final MissionStatusBackend _backend;
  final PpsDropoffRecorder _recordDropoff;

  /// RQF-447: saves the drop-off of a mission in `requests`.
  static Future<PpsDropoffResult> recordRequestDropoff(
    String requestId,
    PpsDropoff dropoff,
  ) => _confirmDropoff({'p_request_id': requestId}, dropoff);

  /// RQF-447: saves the drop-off of a mission in `cases`.
  static Future<PpsDropoffResult> recordCaseDropoff(
    String caseId,
    PpsDropoff dropoff,
  ) => _confirmDropoff({'p_case_id': caseId}, dropoff);

  /// The database saves the drop-off, the arrival and the check-in together.
  /// Sending the same mission again returns the drop-off that is saved.
  static Future<PpsDropoffResult> _confirmDropoff(
    Map<String, dynamic> mission,
    PpsDropoff dropoff,
  ) async {
    try {
      final result = await Supabase.instance.client.rpc(
        'confirm_pps_dropoff',
        params: {
          ...mission,
          'p_shelter_id': dropoff.shelterId,
          'p_household_code': dropoff.householdCode,
        },
      );
      return PpsDropoffResult.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } on PostgrestException catch (error) {
      // P0001 = a rule in the database function, with a clear message.
      if (error.code == 'P0001') throw PpsDropoffException(error.message);
      if (error.code == 'PGRST202') {
        throw const PpsDropoffException(
          'PPS drop-off is not set up on the server yet',
        );
      }
      rethrow;
    }
  }

  /// The open mission assigned to this responder or their team, or null.
  /// Pass [requestId] to load one specific mission.
  Future<CurrentMission?> fetchCurrentMission({String? requestId}) async {
    final row = await _backend.fetchCurrentMission(requestId: requestId);
    return row == null ? null : CurrentMission.fromRow(row);
  }

  /// Saves [step] for [requestId].
  ///
  /// 1. Updates `requests.status` only if the current status is the step
  ///    just before [step]. The resident sees this change and its
  ///    `updated_at` time on the Active Request screen.
  /// 2. Inserts a `case_updates` row (server timestamp) for the case history.
  ///
  /// RQF-447: with [dropoff], the PPS drop-off is saved before Completed.
  ///
  /// Throws [MissionStatusOrderException] if the step is out of order, and
  /// [PpsDropoffException] if the server refuses the drop-off.
  Future<MissionStatusUpdate> updateStatus({
    required String requestId,
    required MissionStep step,
    String? note,
    PpsDropoff? dropoff,
  }) async {
    if (requestId.trim().isEmpty) {
      throw const MissionStatusOrderException('No active mission selected.');
    }

    final current = await _backend.fetchStatus(requestId);
    if (current == null) {
      throw const MissionStatusOrderException(
        'Mission not found or not assigned to you.',
      );
    }

    if (!MissionStatusFlow.canMoveTo(current, step)) {
      final next = MissionStatusFlow.nextStep(current);
      throw MissionStatusOrderException(
        next == null
            ? 'This mission is already closed.'
            : 'Update "${next.label}" first.',
      );
    }

    // RQF-447: if this fails, the mission stays on Transporting to PPS and
    // the responder can try again.
    PpsDropoffResult? savedDropoff;
    if (dropoff != null && step == MissionStep.completed) {
      savedDropoff = await _recordDropoff(requestId, dropoff);
    }

    // The status filter makes the order rule safe even if two devices tap
    // at the same time: only one update can match.
    final updated = await _backend.updateRequestStatus(
      requestId: requestId,
      toStatus: step.requestStatus,
      fromStatuses: step.allowedFromStatuses,
    );

    if (updated == null) {
      throw const MissionStatusOrderException(
        'The mission status was changed by someone else. Refresh and try again.',
      );
    }

    final text = (note == null || note.trim().isEmpty)
        ? 'Status: ${step.label}'
        : 'Status: ${step.label}. ${note.trim()}';

    Map<String, dynamic>? history;
    for (var attempt = 0; attempt < 2 && history == null; attempt++) {
      try {
        history = await _backend.insertCaseUpdate(
          requestId: requestId,
          status: step.requestStatus,
          note: text,
        );
      } catch (_) {
        // Retry once below; the request status is already saved.
      }
    }

    final timestamp =
        DateTime.tryParse('${history?['created_at'] ?? ''}') ??
        DateTime.tryParse('${updated['updated_at'] ?? ''}') ??
        DateTime.now().toUtc();

    return MissionStatusUpdate(
      requestId: requestId,
      step: step,
      previousStatus: current,
      timestamp: timestamp,
      historySaved: history != null,
      dropoff: savedDropoff,
    );
  }

  /// RQF-389: broadcasts an ETA delay to the resident of this request.
  /// It adds a timestamped row to `case_updates` for the request, so the
  /// resident's tracking screen shows the new estimate.
  Future<void> broadcastEtaDelay({
    required String requestId,
    required int delayMinutes,
    String? reason,
  }) async {
    CaseService.ensureValidDelay(delayMinutes);

    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) throw Exception('Not signed in.');

    final profile = await db
        .from('profiles')
        .select('role, full_name')
        .eq('id', userId)
        .maybeSingle();
    final role = profile?['role']?.toString() ?? 'first_responder';
    final actorName = profile?['full_name']?.toString() ?? 'Responder';
    final message = CaseService.etaDelayMessage(delayMinutes, reason);

    // request_id (not case_id) is what the resident can read.
    // author_id and created_at use the database defaults.
    await db.from('case_updates').insert({
      'request_id': requestId,
      'note': message,
      'message': message,
      'update_type': 'eta_delay',
      'eta_delay_minutes': delayMinutes,
      'actor_name': actorName,
      'actor_role': role,
    });
  }
}
