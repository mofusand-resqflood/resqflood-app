// ResQFlood | First Responder | Teams (RQF-379)
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/team.dart';

typedef JsonRow = Map<String, dynamic>;

class TeamService {
  TeamService({SupabaseClient? client}) : _overrideClient = client;

  final SupabaseClient? _overrideClient;

  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  static const Set<String> _terminalRequestStatuses = {
    'resolved',
    'closed',
    'cancelled',
    'completed',
    'safe',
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

        Map<String, int> activeLoadByTeamId = const {};
        try {
          final reqResponse = await client
              .from('requests')
              .select('assigned_team_id, status');
          final reqRows = <JsonRow>[
            for (final row in reqResponse) Map<String, dynamic>.from(row),
          ];
          activeLoadByTeamId = computeActiveLoadByTeam(reqRows);
        } catch (_) {
          // Keep teams visible even if requests table has stricter RLS.
        }

        if (!controller.isClosed) {
          controller.add(
            mergeTeamsWithLoad(
              teamRows,
              activeLoadByTeamId: activeLoadByTeamId,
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

  /// Computes active case counts grouped by assigned team ID.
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

  /// Parses raw `teams` rows, filters to active teams, and overlays live
  /// request load counts when available.
  static List<Team> mergeTeamsWithLoad(
    List<JsonRow> teamRows, {
    Map<String, int> activeLoadByTeamId = const {},
  }) {
    final teams = teamRows
        .map((row) {
          final base = Team.fromJson(row);
          final liveCount = activeLoadByTeamId[base.id];
          final effectiveLoad = liveCount ?? base.currentLoad;
          return base.copyWith(currentLoad: effectiveLoad);
        })
        .where((team) => team.isActive)
        .toList();

    teams.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return teams;
  }
}
