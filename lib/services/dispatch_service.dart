// ResQFlood | First Responder | Home: AI Dispatch Recommendation Service (RQF-364)
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/equipment_item.dart';
import '../models/rescue_case.dart';
import '../models/team.dart';

typedef JsonMap = Map<String, dynamic>;

class DispatchCandidateCase {
  const DispatchCandidateCase({
    required this.id,
    required this.caseRef,
    required this.title,
    required this.priority,
    required this.createdAt,
    this.waterDepthMeters,
    this.latitude,
    this.longitude,
    this.peopleCount = 1,
    this.stationId,
    this.zone,
  });

  final String id;
  final String caseRef;
  final String title;
  final String priority;
  final DateTime createdAt;
  final double? waterDepthMeters;
  final double? latitude;
  final double? longitude;
  final int peopleCount;
  final String? stationId;
  final String? zone;

  JsonMap toJson() => {
    'id': id,
    'case_ref': caseRef,
    'title': title,
    'priority': priority,
    'water_depth_m': waterDepthMeters,
    'latitude': latitude,
    'longitude': longitude,
    'people_count': peopleCount,
    'created_at': createdAt.toUtc().toIso8601String(),
    'station_id': stationId,
    'zone': zone,
  };
}

class DispatchCandidateTeam {
  const DispatchCandidateTeam({
    required this.id,
    required this.name,
    this.stationId,
    this.zone,
    this.latitude,
    this.longitude,
    this.activeCases = 0,
  });

  final String id;
  final String name;
  final String? stationId;
  final String? zone;
  final double? latitude;
  final double? longitude;
  final int activeCases;

  JsonMap toJson() => {
    'id': id,
    'name': name,
    'station_id': stationId,
    'zone': zone,
    'latitude': latitude,
    'longitude': longitude,
    'active_cases': activeCases,
  };
}

class RankedDispatchTeam {
  const RankedDispatchTeam({
    required this.teamId,
    required this.teamName,
    required this.score,
    required this.activeCases,
    this.distanceKm,
  });

  final String teamId;
  final String teamName;
  final int score;
  final double? distanceKm;
  final int activeCases;

  factory RankedDispatchTeam.fromJson(JsonMap json) {
    return RankedDispatchTeam(
      teamId: json['team_id'] as String? ?? '',
      teamName: json['team_name'] as String? ?? 'Unknown Team',
      score: (json['score'] as num?)?.round() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      activeCases: (json['active_cases'] as num?)?.toInt() ?? 0,
    );
  }
}

/// RQF-372: one inventory row (the `equipment` table) as the dispatch rules
/// need it.
class DispatchEquipment {
  const DispatchEquipment({
    required this.teamId,
    required this.category,
    required this.quantity,
    this.name = '',
    this.isAvailable = true,
  });

  final String teamId;
  final String category;
  final String name;
  final int quantity;
  final bool isAvailable;

  factory DispatchEquipment.fromEquipmentItem(EquipmentItem item) {
    return DispatchEquipment(
      teamId: item.teamId,
      category: item.category,
      name: item.name,
      quantity: item.quantity,
      isAvailable: item.isAvailable,
    );
  }

  bool get isReady => isAvailable && quantity > 0;

  JsonMap toJson() => {
    'team_id': teamId,
    'name': name,
    'category': category,
    'quantity': quantity,
    'is_available': isAvailable,
  };
}

/// RQF-372: the suggested equipment type for a case.
class EquipmentSuggestion {
  const EquipmentSuggestion({
    required this.type,
    required this.checked,
    required this.available,
    required this.quantity,
    required this.reason,
    this.teamId,
  });

  /// 'Fibre Rescue Boat' or '4WD Truck'.
  final String type;

  /// False when no inventory could be read, so stock is unknown.
  final bool checked;
  final bool available;
  final int quantity;
  final String reason;

  /// The best-ranked team that owns this equipment, if any.
  final String? teamId;

  factory EquipmentSuggestion.fromJson(JsonMap json) {
    return EquipmentSuggestion(
      type: json['equipment_type'] as String? ?? DispatchService.truckType,
      checked: json['equipment_checked'] == true,
      available: json['equipment_available'] == true,
      quantity: (json['equipment_quantity'] as num?)?.toInt() ?? 0,
      reason: (json['equipment_reason'] as String?)?.trim() ?? '',
      teamId: json['equipment_team_id'] as String?,
    );
  }
}

class DispatchRecommendation {
  const DispatchRecommendation({
    required this.targetCase,
    required this.recommendedTeamId,
    required this.recommendedTeamName,
    required this.score,
    required this.reason,
    required this.isRuleFallback,
    this.duplicateClusterIds = const [],
    this.rankedTeams = const [],
    this.equipment,
  });

  final DispatchCandidateCase targetCase;
  final String recommendedTeamId;
  final String recommendedTeamName;
  final int score;
  final String reason;
  final bool isRuleFallback;
  final List<String> duplicateClusterIds;
  final List<RankedDispatchTeam> rankedTeams;

  /// RQF-372: null for the dispatch command card, which does not ask for it.
  final EquipmentSuggestion? equipment;

  int get duplicateCount => duplicateClusterIds.length;
  bool get hasDuplicates => duplicateClusterIds.isNotEmpty;
}

typedef RemoteDispatchRecommender = Future<JsonMap?> Function(
  DispatchCandidateCase targetCase,
  List<DispatchCandidateTeam> teams,
  List<DispatchCandidateCase> allCases,
);

typedef DispatchAssignmentWriter = Future<void> Function({
  required String caseId,
  required String teamId,
  required bool isOverride,
});

typedef DispatchSnapshotLoader =
    Future<
      ({List<DispatchCandidateCase> cases, List<DispatchCandidateTeam> teams})
    >
    Function();

/// RQF-372: asks `recommend_dispatch` about one case and the unit inventory.
typedef RemoteCaseRecommender = Future<JsonMap?> Function(
  DispatchCandidateCase targetCase,
  List<DispatchCandidateTeam> teams,
  List<DispatchEquipment> equipment,
);

class DispatchService {
  DispatchService({
    RemoteDispatchRecommender? remoteRecommender,
    DispatchAssignmentWriter? assignmentWriter,
    DispatchSnapshotLoader? snapshotLoader,
    RemoteCaseRecommender? remoteCaseRecommender,
  }) : _remoteRecommender = remoteRecommender,
       _assignmentWriter = assignmentWriter,
       _snapshotLoader = snapshotLoader,
       _remoteCaseRecommender = remoteCaseRecommender;

  final RemoteDispatchRecommender? _remoteRecommender;
  final DispatchAssignmentWriter? _assignmentWriter;
  final DispatchSnapshotLoader? _snapshotLoader;
  final RemoteCaseRecommender? _remoteCaseRecommender;

  static const String boatType = 'Fibre Rescue Boat';
  static const String truckType = '4WD Truck';

  // Water this deep or deeper needs a boat. From 0.5 m a boat is also used
  // when the group is large, because many people wading is unsafe.
  static const double boatDepthMeters = 0.8;
  static const double boatDepthWithCrowdMeters = 0.5;
  static const int crowdHeadcount = 5;

  static const double duplicateRadiusMeters = 75.0;
  static const Duration duplicateTimeWindow = Duration(hours: 3);

  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusM = 6371000.0;
    double toRad(double deg) => deg * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLon = toRad(lon2 - lon1);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(toRad(lat1)) *
            math.cos(toRad(lat2)) *
            math.pow(math.sin(dLon / 2), 2);
    return 2 * earthRadiusM * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static List<String> findDuplicateCluster(
    DispatchCandidateCase target,
    List<DispatchCandidateCase> allCases,
  ) {
    if (target.latitude == null || target.longitude == null) {
      return const [];
    }

    final duplicates = <String>[];
    for (final other in allCases) {
      if (other.id == target.id) continue;
      if (other.latitude == null || other.longitude == null) continue;

      final timeDiff = target.createdAt.difference(other.createdAt).abs();
      if (timeDiff > duplicateTimeWindow) continue;

      final distanceM = haversineMeters(
        target.latitude!,
        target.longitude!,
        other.latitude!,
        other.longitude!,
      );
      if (distanceM <= duplicateRadiusMeters) {
        duplicates.add(other.id);
      }
    }
    return duplicates;
  }

  static int _criticalityPoints(String priority) {
    switch (priority.toLowerCase().trim()) {
      case 'critical':
      case 'p1':
        return 40;
      case 'high':
      case 'p2':
        return 28;
      case 'p3':
        return 18;
      default:
        return 12;
    }
  }

  static int _waterDepthPoints(double? depthMeters) {
    if (depthMeters == null || depthMeters <= 0) return 5;
    if (depthMeters >= 1.5) return 25;
    if (depthMeters >= 0.8) return 18;
    if (depthMeters >= 0.3) return 12;
    return 6;
  }

  /// 'Fibre Rescue Boat', '4WD Truck', or null for other gear.
  static String? classifyEquipment(DispatchEquipment item) {
    final category = item.category.toLowerCase().trim();
    if (category == 'boat') return boatType;
    if (category == '4wd_truck') return truckType;
    final name = item.name.toLowerCase();
    if (name.contains('boat')) return boatType;
    if (name.contains('4wd') ||
        name.contains('4x4') ||
        name.contains('truck')) {
      return truckType;
    }
    return null;
  }

  /// RQF-372 rules: depth and headcount choose the equipment type, inventory
  /// decides whether it can be used. Same rules as `recommend_dispatch`.
  static EquipmentSuggestion suggestEquipment({
    required DispatchCandidateCase targetCase,
    required List<RankedDispatchTeam> rankedTeams,
    required List<DispatchEquipment> equipment,
  }) {
    final headcount = math.max(1, targetCase.peopleCount);
    final depth = targetCase.waterDepthMeters;

    final needsBoat =
        depth != null &&
        (depth >= boatDepthMeters ||
            (depth >= boatDepthWithCrowdMeters && headcount >= crowdHeadcount));
    final preferred = needsBoat ? boatType : truckType;

    final String depthReason;
    if (depth == null) {
      depthReason = 'Water depth is unknown, so a 4WD Truck is the default.';
    } else if (depth >= boatDepthMeters) {
      depthReason =
          'Water depth ${depth.toStringAsFixed(1)}m is 0.8m or more, so a boat is needed.';
    } else if (needsBoat) {
      depthReason =
          'Water depth ${depth.toStringAsFixed(1)}m with $headcount people, so a boat is safer.';
    } else {
      depthReason =
          'Water depth ${depth.toStringAsFixed(1)}m is under 0.8m, so a 4WD Truck can reach.';
    }
    final crowdReason = headcount >= crowdHeadcount
        ? ' $headcount people may need extra trips.'
        : '';

    if (equipment.isEmpty) {
      return EquipmentSuggestion(
        type: preferred,
        checked: false,
        available: false,
        quantity: 0,
        reason: '$depthReason$crowdReason Stock was not checked.',
      );
    }

    // Only gear that belongs to a team that can be assigned counts.
    final candidateIds = {for (final team in rankedTeams) team.teamId};
    final qty = <String, int>{boatType: 0, truckType: 0};
    final owners = <String, Set<String>>{boatType: {}, truckType: {}};
    for (final item in equipment) {
      if (item.teamId.isEmpty || !candidateIds.contains(item.teamId)) continue;
      if (!item.isReady) continue;
      final type = classifyEquipment(item);
      if (type == null) continue;
      qty[type] = qty[type]! + item.quantity;
      owners[type]!.add(item.teamId);
    }

    var chosen = preferred;
    var switched = false;
    if (qty[preferred]! <= 0) {
      final alternative = preferred == boatType ? truckType : boatType;
      if (qty[alternative]! > 0) {
        chosen = alternative;
        switched = true;
      }
    }

    final chosenQty = qty[chosen]!;
    String? ownerId;
    for (final team in rankedTeams) {
      if (owners[chosen]!.contains(team.teamId)) {
        ownerId = team.teamId;
        break;
      }
    }

    final String stockReason;
    if (switched) {
      stockReason =
          '$preferred is not available, so $chosen is suggested ($chosenQty available).';
    } else if (chosenQty > 0) {
      stockReason = '$chosenQty $chosen available.';
    } else {
      stockReason = 'No $chosen is ready. Confirm stock before dispatch.';
    }

    return EquipmentSuggestion(
      type: chosen,
      checked: true,
      available: chosenQty > 0,
      quantity: chosenQty,
      teamId: ownerId,
      reason: '$depthReason $stockReason$crowdReason',
    );
  }

  /// Depth in metres for a case: the AI range first, then the category.
  static double? depthForCase(RescueCase rescueCase) {
    final measured = rescueCase.aiDepthMaxMeters ?? rescueCase.aiDepthMinMeters;
    if (measured != null) return measured;
    final category = (rescueCase.waterDepthCategory ?? '').toLowerCase().trim();
    if (category.isEmpty) return null;
    if (category.contains('roof') ||
        category.contains('chest') ||
        category.contains('deep')) {
      return 1.5;
    }
    if (category.contains('waist')) return 1.0;
    if (category.contains('knee') || category.contains('moderate')) return 0.5;
    if (category.contains('ankle') || category.contains('shallow')) return 0.2;
    return null;
  }

  static DispatchCandidateCase candidateFromRescueCase(RescueCase rescueCase) {
    return DispatchCandidateCase(
      id: rescueCase.id,
      caseRef: rescueCase.caseRef,
      title: rescueCase.title,
      priority: rescueCase.priority,
      createdAt: rescueCase.createdAt,
      waterDepthMeters: depthForCase(rescueCase),
      latitude: rescueCase.latitude,
      longitude: rescueCase.longitude,
      peopleCount: rescueCase.headcount,
    );
  }

  static List<DispatchCandidateTeam> candidateTeamsFromTeams(List<Team> teams) {
    return [
      for (final team in teams)
        DispatchCandidateTeam(
          id: team.id,
          name: team.name,
          zone: team.zoneName,
        ),
    ];
  }

  static DispatchRecommendation computeRuleBasedRecommendation({
    required DispatchCandidateCase targetCase,
    required List<DispatchCandidateTeam> teams,
    required List<DispatchCandidateCase> allCases,
    // RQF-372: null keeps the old behaviour (no equipment suggestion). A list,
    // even an empty one, adds the equipment suggestion.
    List<DispatchEquipment>? equipment,
  }) {
    if (teams.isEmpty) {
      throw StateError('No available rescue teams to recommend.');
    }

    final duplicates = findDuplicateCluster(targetCase, allCases);
    final critPts = _criticalityPoints(targetCase.priority);
    final depthPts = _waterDepthPoints(targetCase.waterDepthMeters);
    final dupPts = math.min(duplicates.length * 8, 24);

    final ranked = teams.map((team) {
      double? distanceKm;
      int distPts = 10;

      if (targetCase.latitude != null &&
          targetCase.longitude != null &&
          team.latitude != null &&
          team.longitude != null) {
        final distM = haversineMeters(
          targetCase.latitude!,
          targetCase.longitude!,
          team.latitude!,
          team.longitude!,
        );
        distanceKm = (distM / 100.0).round() / 10.0;
        if (distanceKm <= 2.0) {
          distPts = 25;
        } else if (distanceKm <= 5.0) {
          distPts = 20;
        } else if (distanceKm <= 10.0) {
          distPts = 14;
        } else if (distanceKm <= 20.0) {
          distPts = 8;
        } else {
          distPts = 3;
        }
      } else if (targetCase.stationId != null &&
          targetCase.stationId == team.stationId) {
        distPts = 18;
      }

      final active = math.max(0, team.activeCases);
      final workloadPenalty = math.min(active * 12, 36);
      final raw = critPts + depthPts + distPts + dupPts - workloadPenalty;
      final score = raw.clamp(0, 100);

      return RankedDispatchTeam(
        teamId: team.id,
        teamName: team.name,
        score: score,
        distanceKm: distanceKm,
        activeCases: active,
      );
    }).toList();

    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final distA = a.distanceKm ?? 9999.0;
      final distB = b.distanceKm ?? 9999.0;
      final byDist = distA.compareTo(distB);
      if (byDist != 0) return byDist;
      return a.activeCases.compareTo(b.activeCases);
    });

    // RQF-372: choose the equipment, then prefer the best-ranked team that
    // owns it. When no team owns it, the top-ranked team stays.
    final equipmentSuggestion = equipment == null
        ? null
        : suggestEquipment(
            targetCase: targetCase,
            rankedTeams: ranked,
            equipment: equipment,
          );
    var top = ranked.first;
    final ownerId = equipmentSuggestion?.teamId;
    if (ownerId != null) {
      for (final candidate in ranked) {
        if (candidate.teamId == ownerId) {
          top = candidate;
          break;
        }
      }
    }
    final parts = <String>['${targetCase.priority.toUpperCase()} priority'];

    if (targetCase.waterDepthMeters != null &&
        targetCase.waterDepthMeters! > 0) {
      parts.add(
        '${targetCase.waterDepthMeters!.toStringAsFixed(1)}m water depth',
      );
    }
    if (top.distanceKm != null) {
      parts.add(
        '${top.teamName} is ${top.distanceKm!.toStringAsFixed(1)} km away',
      );
    } else {
      parts.add('${top.teamName} assigned to station');
    }
    if (duplicates.isNotEmpty) {
      parts.add(
        '${duplicates.length} nearby duplicate report${duplicates.length > 1 ? 's' : ''} within 75m/3h',
      );
    }
    parts.add(
      top.activeCases == 0
          ? 'team is currently free'
          : '${top.activeCases} active mission${top.activeCases > 1 ? 's' : ''}',
    );

    return DispatchRecommendation(
      targetCase: targetCase,
      recommendedTeamId: top.teamId,
      recommendedTeamName: top.teamName,
      score: top.score,
      reason: equipmentSuggestion == null
          ? 'Recommended ${top.teamName}: ${parts.join(', ')}.'
          : 'Recommended ${top.teamName}: ${parts.join(', ')}. '
                '${equipmentSuggestion.reason}',
      isRuleFallback: true,
      duplicateClusterIds: duplicates,
      rankedTeams: ranked,
      equipment: equipmentSuggestion,
    );
  }

  /// RQF-372: suggests a team and an equipment type for one case.
  /// Tries `recommend_dispatch` first. If it fails, times out, or is an older
  /// version without the equipment fields, the rule-based answer is used.
  Future<DispatchRecommendation> recommendForCase({
    required DispatchCandidateCase targetCase,
    required List<DispatchCandidateTeam> teams,
    List<DispatchEquipment> equipment = const [],
  }) async {
    final fallback = computeRuleBasedRecommendation(
      targetCase: targetCase,
      teams: teams,
      allCases: [targetCase],
      equipment: equipment,
    );

    try {
      final remote = await _invokeCaseRecommender(targetCase, teams, equipment);
      final teamId = remote?['recommended_team_id'];
      final equipmentType = remote?['equipment_type'];
      if (remote != null &&
          teamId is String &&
          teams.any((team) => team.id == teamId) &&
          (equipmentType == boatType || equipmentType == truckType)) {
        final rankedRaw = remote['ranked_teams'] as List<dynamic>? ?? const [];
        final rankedTeams = rankedRaw
            .whereType<JsonMap>()
            .map(RankedDispatchTeam.fromJson)
            .toList();
        final reason = (remote['reason'] as String?)?.trim();

        return DispatchRecommendation(
          targetCase: targetCase,
          recommendedTeamId: teamId,
          recommendedTeamName:
              remote['recommended_team_name'] as String? ??
              teams.firstWhere((t) => t.id == teamId).name,
          score: (remote['score'] as num?)?.round() ?? fallback.score,
          reason: reason != null && reason.isNotEmpty
              ? reason
              : fallback.reason,
          isRuleFallback: (remote['source'] as String?) != 'ai',
          duplicateClusterIds: fallback.duplicateClusterIds,
          rankedTeams: rankedTeams.isNotEmpty
              ? rankedTeams
              : fallback.rankedTeams,
          equipment: EquipmentSuggestion.fromJson(remote),
        );
      }
    } catch (_) {
      // Seamless fallback to the rule-based answer below.
    }

    return fallback;
  }

  Future<JsonMap?> _invokeCaseRecommender(
    DispatchCandidateCase targetCase,
    List<DispatchCandidateTeam> teams,
    List<DispatchEquipment> equipment,
  ) async {
    if (_remoteCaseRecommender != null) {
      return _remoteCaseRecommender(targetCase, teams, equipment);
    }

    final client = Supabase.instance.client;
    final response = await client.functions
        .invoke(
          'recommend_dispatch',
          body: {
            'target_case': targetCase.toJson(),
            'teams': teams.map((t) => t.toJson()).toList(),
            'all_cases': [targetCase.toJson()],
            'equipment': equipment.map((e) => e.toJson()).toList(),
          },
        )
        .timeout(const Duration(seconds: 20));

    if (response.status != 200 || response.data is! JsonMap) {
      return null;
    }
    return response.data as JsonMap;
  }

  Future<DispatchRecommendation?> getNextRecommendation({
    List<DispatchCandidateCase>? overrideCases,
    List<DispatchCandidateTeam>? overrideTeams,
  }) async {
    final snapshot = (overrideCases != null && overrideTeams != null)
        ? (cases: overrideCases, teams: overrideTeams)
        : await _loadLiveSnapshot();

    if (snapshot.cases.isEmpty || snapshot.teams.isEmpty) {
      return null;
    }

    final sortedCases = [...snapshot.cases];
    sortedCases.sort((a, b) {
      final dupA = findDuplicateCluster(a, snapshot.cases).length * 8;
      final dupB = findDuplicateCluster(b, snapshot.cases).length * 8;
      final urgencyA =
          _criticalityPoints(a.priority) +
          _waterDepthPoints(a.waterDepthMeters) +
          dupA;
      final urgencyB =
          _criticalityPoints(b.priority) +
          _waterDepthPoints(b.waterDepthMeters) +
          dupB;
      final byUrgency = urgencyB.compareTo(urgencyA);
      if (byUrgency != 0) return byUrgency;
      return a.createdAt.compareTo(b.createdAt);
    });

    final targetCase = sortedCases.first;

    try {
      final remoteJson = await _invokeRemoteRecommender(
        targetCase,
        snapshot.teams,
        snapshot.cases,
      );
      if (remoteJson != null &&
          remoteJson['recommended_team_id'] is String &&
          (remoteJson['recommended_team_id'] as String).isNotEmpty) {
        final rankedRaw =
            remoteJson['ranked_teams'] as List<dynamic>? ?? const [];
        final rankedTeams = rankedRaw
            .whereType<JsonMap>()
            .map(RankedDispatchTeam.fromJson)
            .toList();

        final fallback = computeRuleBasedRecommendation(
          targetCase: targetCase,
          teams: snapshot.teams,
          allCases: snapshot.cases,
        );

        final dupIds =
            (remoteJson['duplicate_cluster_ids'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            fallback.duplicateClusterIds;

        return DispatchRecommendation(
          targetCase: targetCase,
          recommendedTeamId: remoteJson['recommended_team_id'] as String,
          recommendedTeamName:
              remoteJson['recommended_team_name'] as String? ??
              fallback.recommendedTeamName,
          score: (remoteJson['score'] as num?)?.round() ?? fallback.score,
          reason: (remoteJson['reason'] as String?)?.trim().isNotEmpty == true
              ? (remoteJson['reason'] as String).trim()
              : fallback.reason,
          isRuleFallback: (remoteJson['source'] as String?) != 'ai',
          duplicateClusterIds: dupIds,
          rankedTeams: rankedTeams.isNotEmpty
              ? rankedTeams
              : fallback.rankedTeams,
        );
      }
    } catch (_) {
      // Seamless fallback to deterministic rule-based scoring below.
    }

    return computeRuleBasedRecommendation(
      targetCase: targetCase,
      teams: snapshot.teams,
      allCases: snapshot.cases,
    );
  }

  Future<JsonMap?> _invokeRemoteRecommender(
    DispatchCandidateCase targetCase,
    List<DispatchCandidateTeam> teams,
    List<DispatchCandidateCase> allCases,
  ) async {
    if (_remoteRecommender != null) {
      return _remoteRecommender(targetCase, teams, allCases);
    }

    final client = Supabase.instance.client;
    // A slow AI call must not freeze the card: after 20 seconds the caller
    // falls back to the rule-based recommendation.
    final response = await client.functions
        .invoke(
          'recommend_dispatch',
          body: {
            'target_case': targetCase.toJson(),
            'teams': teams.map((t) => t.toJson()).toList(),
            'all_cases': allCases.map((c) => c.toJson()).toList(),
          },
        )
        .timeout(const Duration(seconds: 20));

    if (response.status != 200 || response.data is! JsonMap) {
      return null;
    }
    return response.data as JsonMap;
  }

  Future<void> acceptRecommendation({
    required String caseId,
    required String teamId,
  }) async {
    await _assign(caseId: caseId, teamId: teamId, isOverride: false);
  }

  Future<void> overrideRecommendation({
    required String caseId,
    required String teamId,
  }) async {
    await _assign(caseId: caseId, teamId: teamId, isOverride: true);
  }

  Future<void> _assign({
    required String caseId,
    required String teamId,
    required bool isOverride,
  }) async {
    if (_assignmentWriter != null) {
      await _assignmentWriter(
        caseId: caseId,
        teamId: teamId,
        isOverride: isOverride,
      );
      return;
    }

    final client = Supabase.instance.client;
    await client.rpc(
      'assign_request_team',
      params: {'p_request_id': caseId, 'p_team_id': teamId},
    );
  }

  Future<
    ({List<DispatchCandidateCase> cases, List<DispatchCandidateTeam> teams})
  >
  _loadLiveSnapshot() async {
    if (_snapshotLoader != null) {
      return _snapshotLoader();
    }

    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return (
        cases: const <DispatchCandidateCase>[],
        teams: const <DispatchCandidateTeam>[],
      );
    }

    final requestRows = await client
        .from('requests')
        .select(
          'id, description, priority, water_depth_max_m, latitude, longitude, people_count, created_at, station_id, status, assigned_team_id',
        )
        .inFilter('status', ['pending', 'acknowledged'])
        .isFilter('assigned_team_id', null)
        .order('created_at', ascending: true)
        .limit(50);

    final cases = (requestRows as List<dynamic>).map((raw) {
      final row = raw as JsonMap;
      final id = row['id'] as String? ?? '';
      final shortRef = id.length >= 6
          ? 'SOS-${id.substring(0, 6).toUpperCase()}'
          : 'SOS-$id';
      final desc = (row['description'] as String? ?? '').trim();
      final depth = (row['water_depth_max_m'] as num?)?.toDouble();

      return DispatchCandidateCase(
        id: id,
        caseRef: shortRef,
        title: desc.isNotEmpty ? desc : 'Flood Rescue Request',
        priority: row['priority'] as String? ?? 'normal',
        createdAt: row['created_at'] != null
            ? DateTime.parse(row['created_at'] as String)
            : DateTime.now(),
        waterDepthMeters: depth,
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        peopleCount: (row['people_count'] as num?)?.toInt() ?? 1,
        stationId: row['station_id'] as String?,
        zone: row['zone_name'] as String?,
      );
    }).toList();

    // RQF-360: only teams with at least one On Duty member can be recommended.
    final dutyRows = await client.rpc('get_available_duty_teams');
    final dutyTeamIds = (dutyRows as List<dynamic>)
        .map((raw) => (raw as JsonMap)['id'] as String?)
        .whereType<String>()
        .toList();

    final List<dynamic> teamRows = dutyTeamIds.isEmpty
        ? <dynamic>[]
        : await client
              .from('teams')
              .select('id, name, station_id, zone_name, status')
              .inFilter('id', dutyTeamIds)
              .eq('status', 'available');

    final latestLoc = <String, ({double lat, double lon})>{};
    try {
      final locationRows = await client
          .from('team_locations')
          .select('team_id, latitude, longitude, updated_at')
          .order('updated_at', ascending: false);

      for (final raw in locationRows as List<dynamic>) {
        final row = raw as JsonMap;
        final tid = row['team_id'] as String? ?? '';
        final lat = (row['latitude'] as num?)?.toDouble();
        final lon = (row['longitude'] as num?)?.toDouble();
        if (tid.isNotEmpty &&
            lat != null &&
            lon != null &&
            !latestLoc.containsKey(tid)) {
          latestLoc[tid] = (lat: lat, lon: lon);
        }
      }
    } catch (_) {
      // Optional GPS coordinates; station matching still ranks teams if unavailable.
    }

    final activeRows = await client
        .from('requests')
        .select('assigned_team_id')
        .inFilter('status', [
          'assigned',
          'on_the_way',
          'on_scene',
          'transporting',
        ])
        .not('assigned_team_id', 'is', null);

    final workload = <String, int>{};
    for (final raw in activeRows as List<dynamic>) {
      final tid = (raw as JsonMap)['assigned_team_id'] as String?;
      if (tid != null && tid.isNotEmpty) {
        workload[tid] = (workload[tid] ?? 0) + 1;
      }
    }

    final teams = teamRows.map((raw) {
      final row = raw as JsonMap;
      final id = row['id'] as String? ?? '';
      final loc = latestLoc[id];
      return DispatchCandidateTeam(
        id: id,
        name: row['name'] as String? ?? id,
        stationId: row['station_id'] as String?,
        zone: row['zone_name'] as String?,
        latitude: loc?.lat,
        longitude: loc?.lon,
        activeCases: workload[id] ?? 0,
      );
    }).toList();

    return (cases: cases, teams: teams);
  }
}
