// ResQFlood | First Responder | Home: AI Dispatch Recommendation Service (RQF-364)
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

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
  });

  final DispatchCandidateCase targetCase;
  final String recommendedTeamId;
  final String recommendedTeamName;
  final int score;
  final String reason;
  final bool isRuleFallback;
  final List<String> duplicateClusterIds;
  final List<RankedDispatchTeam> rankedTeams;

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

typedef DispatchSnapshotLoader = Future<
    ({
    List<DispatchCandidateCase> cases,
    List<DispatchCandidateTeam> teams,
    })> Function();

class DispatchService {
  DispatchService({
    RemoteDispatchRecommender? remoteRecommender,
    DispatchAssignmentWriter? assignmentWriter,
    DispatchSnapshotLoader? snapshotLoader,
  })  : _remoteRecommender = remoteRecommender,
        _assignmentWriter = assignmentWriter,
        _snapshotLoader = snapshotLoader;

  final RemoteDispatchRecommender? _remoteRecommender;
  final DispatchAssignmentWriter? _assignmentWriter;
  final DispatchSnapshotLoader? _snapshotLoader;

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
    final a = math.pow(math.sin(dLat / 2), 2) +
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

  static DispatchRecommendation computeRuleBasedRecommendation({
    required DispatchCandidateCase targetCase,
    required List<DispatchCandidateTeam> teams,
    required List<DispatchCandidateCase> allCases,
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

    final top = ranked.first;
    final parts = <String>['${targetCase.priority.toUpperCase()} priority'];

    if (targetCase.waterDepthMeters != null && targetCase.waterDepthMeters! > 0) {
      parts.add('${targetCase.waterDepthMeters!.toStringAsFixed(1)}m water depth');
    }
    if (top.distanceKm != null) {
      parts.add('${top.teamName} is ${top.distanceKm!.toStringAsFixed(1)} km away');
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
      reason: 'Recommended ${top.teamName}: ${parts.join(', ')}.',
      isRuleFallback: true,
      duplicateClusterIds: duplicates,
      rankedTeams: ranked,
    );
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
          _criticalityPoints(a.priority) + _waterDepthPoints(a.waterDepthMeters) + dupA;
      final urgencyB =
          _criticalityPoints(b.priority) + _waterDepthPoints(b.waterDepthMeters) + dupB;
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
        final rankedRaw = remoteJson['ranked_teams'] as List<dynamic>? ?? const [];
        final rankedTeams = rankedRaw
            .whereType<JsonMap>()
            .map(RankedDispatchTeam.fromJson)
            .toList();

        final fallback = computeRuleBasedRecommendation(
          targetCase: targetCase,
          teams: snapshot.teams,
          allCases: snapshot.cases,
        );

        final dupIds = (remoteJson['duplicate_cluster_ids'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
            fallback.duplicateClusterIds;

        return DispatchRecommendation(
          targetCase: targetCase,
          recommendedTeamId: remoteJson['recommended_team_id'] as String,
          recommendedTeamName:
          remoteJson['recommended_team_name'] as String? ?? fallback.recommendedTeamName,
          score: (remoteJson['score'] as num?)?.round() ?? fallback.score,
          reason: (remoteJson['reason'] as String?)?.trim().isNotEmpty == true
              ? (remoteJson['reason'] as String).trim()
              : fallback.reason,
          isRuleFallback: (remoteJson['source'] as String?) != 'ai',
          duplicateClusterIds: dupIds,
          rankedTeams: rankedTeams.isNotEmpty ? rankedTeams : fallback.rankedTeams,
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
      params: {
        'p_request_id': caseId,
        'p_team_id': teamId,
      },
    );
  }

  Future<
      ({
      List<DispatchCandidateCase> cases,
      List<DispatchCandidateTeam> teams,
      })> _loadLiveSnapshot() async {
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
      final shortRef = id.length >= 6 ? 'SOS-${id.substring(0, 6).toUpperCase()}' : 'SOS-$id';
      final desc = (row['description'] as String? ?? '').trim();
      final depth =
              (row['water_depth_max_m'] as num?)?.toDouble();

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
        if (tid.isNotEmpty && lat != null && lon != null && !latestLoc.containsKey(tid)) {
          latestLoc[tid] = (lat: lat, lon: lon);
        }
      }
    } catch (_) {
      // Optional GPS coordinates; station matching still ranks teams if unavailable.
    }

    final activeRows = await client
        .from('requests')
        .select('assigned_team_id')
        .inFilter('status', ['assigned', 'on_the_way', 'on_scene', 'transporting'])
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