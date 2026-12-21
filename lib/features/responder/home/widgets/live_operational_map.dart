// ResQFlood | First Responder | Home: Live operational map
//
// RQF-367: the Home tab map shows real data. Victim pins come from the
// cases table, other teams from team_locations, road closures from verified
// blocked_roads reports and PPS locations from the shelters table.
//
// There is no hazard zone table in the database yet, so no hazard zones are
// drawn. If one layer cannot load (offline, not allowed), the other layers
// still show and a short note names the missing layer.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../models/blocked_road.dart';
import '../../../../models/rescue_case.dart';
import '../../../../models/shelter.dart';
import '../../../../services/case_service.dart';
import '../../../../services/road_status_service.dart';
import '../../../../services/team_location_service.dart';
import 'mini_operational_map.dart';

/// The layers that were loaded, plus the names of the layers that failed.
class OperationalMapLoad {
  const OperationalMapLoad({required this.data, this.failedLayers = const []});

  final MiniOperationalMapData data;
  final List<String> failedLayers;
}

/// Loads every map layer. Each layer is loaded on its own, so one failure
/// does not hide the others. Tests pass fake loaders.
class OperationalMapLoader {
  OperationalMapLoader({
    Future<List<RescueCase>> Function()? casesLoader,
    Future<List<TeamLocationSnapshot>> Function()? teamsLoader,
    Future<List<BlockedRoad>> Function()? roadsLoader,
    Future<List<Shelter>> Function()? sheltersLoader,
    this.timeout = const Duration(seconds: 10),
  }) : _cases = casesLoader ?? _loadCases,
       _teams = teamsLoader ?? _loadTeams,
       _roads = roadsLoader ?? _loadRoads,
       _shelters = sheltersLoader ?? _loadShelters;

  final Future<List<RescueCase>> Function() _cases;
  final Future<List<TeamLocationSnapshot>> Function() _teams;
  final Future<List<BlockedRoad>> Function() _roads;
  final Future<List<Shelter>> Function() _shelters;

  /// How long one layer may take before it counts as failed.
  final Duration timeout;

  /// [excludeTeamId] hides the signed-in responder's own team, because the
  /// map shows OTHER teams.
  Future<OperationalMapLoad> load({String? excludeTeamId}) async {
    final failed = <String>[];

    Future<List<T>> layer<T>(
      String name,
      Future<List<T>> Function() run,
    ) async {
      try {
        return await run().timeout(timeout);
      } catch (_) {
        failed.add(name);
        return <T>[];
      }
    }

    final results = await Future.wait<Object>([
      layer<RescueCase>('cases', _cases),
      layer<TeamLocationSnapshot>('teams', _teams),
      layer<BlockedRoad>('road closures', _roads),
      layer<Shelter>('PPS locations', _shelters),
    ]);

    final teams = (results[1] as List<TeamLocationSnapshot>)
        .where((t) => excludeTeamId == null || t.teamId != excludeTeamId)
        .toList();

    return OperationalMapLoad(
      data: MiniOperationalMapData(
        cases: results[0] as List<RescueCase>,
        teams: teams,
        roadClosures: results[2] as List<BlockedRoad>,
        ppsLocations: results[3] as List<Shelter>,
      ),
      failedLayers: failed,
    );
  }

  static Future<List<RescueCase>> _loadCases() async {
    try {
      return await CaseService().getCases().first;
    } catch (_) {
      // Weak signal: show the cases saved on this phone.
      return CaseService().getCachedCases();
    }
  }

  static Future<List<TeamLocationSnapshot>> _loadTeams() =>
      TeamLocationService.instance.loadBroadcastingTeams();

  static Future<List<BlockedRoad>> _loadRoads() async {
    final roads = await RoadStatusService().loadRoads();
    return [
      for (final road in roads)
        if (road.isVerified) road.toBlockedRoad(),
    ];
  }

  static Future<List<Shelter>> _loadShelters() async {
    final rows = await Supabase.instance.client
        .from('shelters')
        .select()
        .neq('status', 'closed');
    final shelters = <Shelter>[];
    for (final row in rows) {
      final shelter = Shelter.fromJson(row);
      // A shelter with no GPS cannot be pinned.
      if (shelter.latitude != 0 || shelter.longitude != 0) {
        shelters.add(shelter);
      }
    }
    return shelters;
  }
}

/// The map card for the Home tab. Loads when it opens, then refreshes.
class LiveOperationalMap extends StatefulWidget {
  const LiveOperationalMap({
    super.key,
    this.loader,
    this.excludeTeamId,
    this.showTiles = true,
    this.refreshInterval = const Duration(seconds: 30),
    this.onRoadTap,
  });

  final OperationalMapLoader? loader;
  final String? excludeTeamId;

  /// Tests set this to false so no map tiles are downloaded.
  final bool showTiles;

  /// Null stops the automatic refresh (tests).
  final Duration? refreshInterval;
  final ValueChanged<BlockedRoad>? onRoadTap;

  @override
  State<LiveOperationalMap> createState() => _LiveOperationalMapState();
}

class _LiveOperationalMapState extends State<LiveOperationalMap> {
  late final OperationalMapLoader _loader =
      widget.loader ?? OperationalMapLoader();
  OperationalMapLoad? _result;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    final interval = widget.refreshInterval;
    if (interval != null) {
      _timer = Timer.periodic(interval, (_) => unawaited(_refresh()));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final result = await _loader.load(excludeTeamId: widget.excludeTeamId);
    if (!mounted) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Card(
        key: Key('live_map_loading'),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MiniOperationalMap(
          data: result.data,
          showTiles: widget.showTiles,
          onRoadTap: widget.onRoadTap,
        ),
        if (result.failedLayers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Could not load: ${result.failedLayers.join(', ')}. '
              'The other layers are up to date.',
              key: const Key('live_map_partial'),
            ),
          ),
      ],
    );
  }
}
