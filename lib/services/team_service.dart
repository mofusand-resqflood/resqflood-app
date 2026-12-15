// ResQFlood | First Responder | Teams (RQF-379)
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/team.dart';

typedef JsonRow = Map<String, dynamic>;

class TeamService {
  TeamService({SupabaseClient? client}) : _overrideClient = client;

  final SupabaseClient? _overrideClient;

  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  // A mission in one of these statuses no longer counts as load.
  // `rescued` is the normal last step of a request.
  static const Set<String> _terminalRequestStatuses = {
    'resolved',
    'closed',
    'cancelled',
    'completed',
    'safe',
    'rescued',
  };

  // Mission phases that put a team On Scene or En Route.
  static const Set<String> _onSceneStatuses = {'on_scene', 'transporting'};
  static const Set<String> _enRouteStatuses = {
    'assigned',
    'acknowledged',
    'on_the_way',
    'in_progress',
  };

  /// Real-time stream of active rescue teams, enriched with live active
  /// request counts per team so coverage zone, status, and load stay current.
  ///
  /// Fetches an initial snapshot via REST `.select()` (so teams render even if
  /// `public.teams` is not yet added to `supabase_realtime`) and subscribes to
  /// Postgres Realtime change events on `teams` and `requests`.
  Stream<List<Team>> watchActiveTeams() {
    final SupabaseClient client;
    try {
      client = _client;
    } catch (_) {
      return Stream.error(StateError('Supabase is not initialised.'));
    }

    late final StreamController<List<Team>> controller;
    RealtimeChannel? channel;

    Future<void> refreshSnapshot({bool emitError = false}) async {
      try {
        final teamResponse = await client
            .from('teams')
            .select()
            .order('name', ascending: true);

        final teamRows = <JsonRow>[
          for (final row in teamResponse) Map<String, dynamic>.from(row),
        ];

        // Missions live in two tables: `requests` (resident SOS) and `cases`
        // (the Requests tab). Both count. If one cannot be read (RLS), the
        // teams stay visible with the load from the other one.
        final activityRows = <JsonRow>[];
        for (final table in const ['requests', 'cases']) {
          try {
            final response = await client
                .from(table)
                .select('assigned_team_id, status');
            activityRows.addAll([
              for (final row in response) Map<String, dynamic>.from(row),
            ]);
          } catch (_) {
            // Keep teams visible even if this table has stricter RLS.
          }
        }

        if (!controller.isClosed) {
          controller.add(
            mergeTeamsWithLoad(
              teamRows,
              activeLoadByTeamId: computeActiveLoadByTeam(activityRows),
              activePhaseByTeamId: computeActivePhaseByTeam(activityRows),
            ),
          );
        }
      } catch (error, stackTrace) {
        if (emitError && !controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      }
    }

    controller = StreamController<List<Team>>.broadcast(
      onListen: () {
        refreshSnapshot(emitError: true);

        channel = client
            .channel('public:teams_realtime_monitor')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'teams',
              callback: (_) => refreshSnapshot(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'requests',
              callback: (_) => refreshSnapshot(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'cases',
              callback: (_) => refreshSnapshot(),
            )
            .subscribe();
      },
      onCancel: () async {
        final activeChannel = channel;
        if (activeChannel != null) {
          await client.removeChannel(activeChannel);
        }
      },
    );

    return controller.stream;
  }

  /// Computes active mission counts grouped by assigned team ID. Rows can come
  /// from `requests`, `cases`, or both.
  static Map<String, int> computeActiveLoadByTeam(
    List<JsonRow> requestRows,
  ) {
    final counts = <String, int>{};
    for (final row in requestRows) {
      final teamId = (row['assigned_team_id'] ?? row['assigned_team'] ?? '')
          .toString()
          .trim();
      if (teamId.isEmpty) continue;

      final status = (row['status'] ?? '').toString().trim().toLowerCase();
      if (_terminalRequestStatuses.contains(status)) continue;

      counts[teamId] = (counts[teamId] ?? 0) + 1;
    }
    return counts;
  }

  /// The live phase of each team's missions: `on_scene` when any mission is
  /// On Scene or Transporting, otherwise `en_route` when it has an accepted
  /// mission. Teams without a running mission are not in the map.
  static Map<String, String> computeActivePhaseByTeam(
    List<JsonRow> missionRows,
  ) {
    final phases = <String, String>{};
    for (final row in missionRows) {
      final teamId = (row['assigned_team_id'] ?? row['assigned_team'] ?? '')
          .toString()
          .trim();
      if (teamId.isEmpty) continue;

      final status = (row['status'] ?? '').toString().trim().toLowerCase();
      if (_onSceneStatuses.contains(status)) {
        phases[teamId] = 'on_scene';
      } else if (_enRouteStatuses.contains(status) &&
          phases[teamId] != 'on_scene') {
        phases[teamId] = 'en_route';
      }
    }
    return phases;
  }

  /// Parses raw `teams` rows, filters to active teams, and overlays live
  /// load counts and mission phase when available. The app only ever writes
  /// `available` and `deployed` to `teams.status`, so the live phase is what
  /// tells En Route from On Scene.
  static List<Team> mergeTeamsWithLoad(
    List<JsonRow> teamRows, {
    Map<String, int> activeLoadByTeamId = const {},
    Map<String, String> activePhaseByTeamId = const {},
  }) {
    final teams = teamRows
        .map((row) {
          final base = Team.fromJson(row);
          final liveCount = activeLoadByTeamId[base.id];
          final effectiveLoad = liveCount ?? base.currentLoad;
          final livePhase = activePhaseByTeamId[base.id];
          return base.copyWith(
            currentLoad: effectiveLoad,
            status: livePhase ?? base.status,
          );
        })
        .where((team) => team.isActive)
        .toList();

    teams.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return teams;
  }
}
 