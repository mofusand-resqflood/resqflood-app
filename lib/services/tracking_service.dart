import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sos_request.dart';
import 'team_location_service.dart';
import 'tracking_request_cache.dart';

typedef ActiveRequestStreamFactory =
    Stream<List<Map<String, dynamic>>> Function(String userId);

typedef AuthUserIdStreamFactory = Stream<String?> Function();

/// RQF-315: Supabase Realtime rows from `team_locations` for one request.
typedef TeamLocationStreamFactory = Stream<List<Map<String, dynamic>>> Function(
  String requestId,
);

/// RQF-315: Team location for the live ETA map.
/// [isLive] is false when Realtime is down and [location] is the last one
/// received in this session (or null when none was received).
class TeamLocationUpdate {
  const TeamLocationUpdate({required this.location, required this.isLive});

  final TeamLocationSnapshot? location;
  final bool isLive;
}

/// RQF-315: ETA shown on the live map.
/// Server ETA (`requests.last_known_eta_minutes`) is used first.
/// If the server has no ETA, a rule-based estimate is made from the
/// straight-line distance between the team and the resident.
class LiveEta {
  const LiveEta({required this.minutes, required this.isEstimate});

  static const LiveEta unavailable = LiveEta(minutes: null, isEstimate: false);

  final int? minutes;
  final bool isEstimate;

  bool get isAvailable => minutes != null;
}

class TrackingService {
  TrackingService._()
    : _cache = TrackingRequestCache(),
      _requestStreamFactory = _createLiveRequestStream,
      _userIdStreamFactory = _authUserIdChanges,
      _reconnectDelay = const Duration(seconds: 3),
      _teamLocationStreamFactory = _createLiveTeamLocationStream;

  TrackingService.forTesting({
    required TrackingRequestCacheStore cache,
    required ActiveRequestStreamFactory requestStreamFactory,
    required AuthUserIdStreamFactory userIdStreamFactory,
    Duration reconnectDelay = const Duration(milliseconds: 10),
    TeamLocationStreamFactory? teamLocationStreamFactory,
  }) : _cache = cache,
       _requestStreamFactory = requestStreamFactory,
       _userIdStreamFactory = userIdStreamFactory,
       _reconnectDelay = reconnectDelay,
       _teamLocationStreamFactory =
           teamLocationStreamFactory ?? _silentTeamLocationStream;

  static final TrackingService instance = TrackingService._();

  final TrackingRequestCacheStore _cache;
  final ActiveRequestStreamFactory _requestStreamFactory;
  final AuthUserIdStreamFactory _userIdStreamFactory;
  final Duration _reconnectDelay;
  final TeamLocationStreamFactory _teamLocationStreamFactory;

  /// Average rescue speed used for the rule-based ETA (flooded roads/boats).
  static const double estimateSpeedKmh = 20;

  /// A team location older than this is shown as "last seen".
  static const Duration staleTeamLocationAfter = Duration(minutes: 5);

  static Stream<String?> _authUserIdChanges() {
    return Supabase.instance.client.auth.onAuthStateChange
        .map((state) => state.session?.user.id)
        .distinct();
  }

  static Stream<List<Map<String, dynamic>>> _createLiveRequestStream(
    String userId,
  ) {
    return Supabase.instance.client
        .from('requests')
        .stream(primaryKey: ['id'])
        .eq('resident_id', userId);
  }

  // RQF-315: Realtime stream of the team location linked to this request.
  // RLS only returns the row when the request is assigned to that team
  // (requests.assigned_team_id = team_locations.team_id) and the team is
  // on duty and broadcasting.
  static Stream<List<Map<String, dynamic>>> _createLiveTeamLocationStream(
    String requestId,
  ) {
    return Supabase.instance.client
        .from('team_locations')
        .stream(primaryKey: ['team_id'])
        .eq('request_id', requestId);
  }

  // Tests that do not pass a team stream never touch Supabase.
  static Stream<List<Map<String, dynamic>>> _silentTeamLocationStream(
    String requestId,
  ) {
    return Stream<List<Map<String, dynamic>>>.multi((_) {});
  }

  Future<void> _safeWrite(String userId, SosRequest request) async {
    try {
      await _cache.write(userId, request);
    } catch (_) {
      // Persistence is best-effort; live tracking remains authoritative.
    }
  }

  Future<void> _safeClear(String userId) async {
    try {
      await _cache.clear(userId);
    } catch (_) {
      // A failed cache cleanup must not hide server-confirmed completion.
    }
  }

  Stream<SosRequest?> watchActiveRequest() {
    return Stream<SosRequest?>.multi((controller) {
      StreamSubscription<String?>? authSubscription;
      StreamSubscription<SosRequest?>? requestSubscription;
      var generation = 0;
      var hasReceivedAuthEvent = false;

      Future<void> switchUser(String? userId) async {
        final currentGeneration = ++generation;

        // Keep the initial screen loading until the first server result.
        // On account switches, clear the previous resident's data immediately.
        final isFirstAuthEvent = !hasReceivedAuthEvent;
        hasReceivedAuthEvent = true;

        if (!isFirstAuthEvent || userId == null) {
          controller.add(null);
        }

        final previousSubscription = requestSubscription;
        requestSubscription = null;

        // Do not block the new account while the old stream shuts down.
        // Generation checks prevent any late events from reaching the listener.
        unawaited(previousSubscription?.cancel());

        if (generation != currentGeneration || userId == null) {
          return;
        }

        // Restore only a cache entry that belongs to this resident.
        SosRequest? initialRequest;

        try {
          final cached = await _cache.read(userId);

          if (generation != currentGeneration) return;

          if (cached != null &&
              cached.isActive &&
              cached.residentId == userId) {
            initialRequest = cached.asCached();
            controller.add(initialRequest);
          }
        } catch (_) {
          // Cache failures must not prevent live tracking.
        }

        if (generation != currentGeneration) return;

        final nextSubscription =
            _watchUser(userId, initialRequest: initialRequest).listen(
              (request) {
                if (generation == currentGeneration) {
                  controller.add(request);
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (generation == currentGeneration) {
                  controller.addError(error, stackTrace);
                }
              },
            );

        if (generation == currentGeneration) {
          requestSubscription = nextSubscription;
        } else {
          await nextSubscription.cancel();
        }
      }

      authSubscription = _userIdStreamFactory().listen(
        (userId) {
          unawaited(switchUser(userId));
        },
        onError: (Object error, StackTrace stackTrace) {
          controller.addError(error, stackTrace);
        },
      );

      controller.onCancel = () async {
        generation++;

        await authSubscription?.cancel();

        final activeRequestSubscription = requestSubscription;
        requestSubscription = null;

        if (activeRequestSubscription != null) {
          unawaited(activeRequestSubscription.cancel());
        }
      };
    });
  }

  Stream<SosRequest?> _watchUser(
    String userId, {
    SosRequest? initialRequest,
  }) async* {
    SosRequest? lastKnown = initialRequest;

    while (true) {
      var emittedCachedFallback = false;

      try {
        await for (final rows in _requestStreamFactory(userId)) {
          final activeRequests =
              rows
                  .map((row) => SosRequest.fromJson(row))
                  .where(
                    (request) =>
                        request.isActive && request.residentId == userId,
                  )
                  .toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          if (activeRequests.isEmpty) {
            lastKnown = null;
            yield null;
            await _safeClear(userId);
            continue;
          }

          final latest = activeRequests.first.withServerConfirmation();
          lastKnown = latest;

          // Deliver server-confirmed data before attempting local persistence.
          yield latest;
          await _safeWrite(userId, latest);
        }
      } catch (error, stackTrace) {
        // Preserve the last confirmed request when live updates fail.
        if (lastKnown != null && lastKnown.isActive) {
          yield lastKnown.asCached();
          emittedCachedFallback = true;
        } else {
          // Let the UI show a retry message while reconnection continues.
          yield* Stream<SosRequest?>.error(error, stackTrace);
        }
      }

      if (!emittedCachedFallback && lastKnown != null && lastKnown.isActive) {
        yield lastKnown.asCached();
      }

      await Future<void>.delayed(_reconnectDelay);
    }
  }

  /// RQF-315: Streams the rescue team location for [requestId].
  ///
  /// - Live rows come from Supabase Realtime (`team_locations`).
  /// - No broadcasting row: `location` is null (missing team location).
  /// - Realtime error or disconnect: the last location received is kept,
  ///   `isLive` becomes false, and the stream reconnects after a delay.
  Stream<TeamLocationUpdate> watchTeamLocation(String requestId) {
    return Stream<TeamLocationUpdate>.multi((controller) {
      TeamLocationSnapshot? lastKnown;
      StreamSubscription<List<Map<String, dynamic>>>? subscription;
      Timer? retryTimer;
      var cancelled = false;

      void connect() {
        if (cancelled) return;

        void dropped() {
          subscription = null;
          if (cancelled) return;

          // Offline: keep the last-known team location and retry later.
          controller.add(
            TeamLocationUpdate(location: lastKnown, isLive: false),
          );
          retryTimer = Timer(_reconnectDelay, connect);
        }

        try {
          subscription = _teamLocationStreamFactory(requestId).listen(
            (rows) {
              lastKnown = latestTeamLocation(rows, requestId: requestId);
              controller.add(
                TeamLocationUpdate(location: lastKnown, isLive: true),
              );
            },
            onError: (Object _) => dropped(),
            onDone: dropped,
            cancelOnError: true,
          );
        } catch (_) {
          dropped();
        }
      }

      connect();

      controller.onCancel = () {
        cancelled = true;
        retryTimer?.cancel();
        final active = subscription;
        subscription = null;
        if (active != null) unawaited(active.cancel());
      };
    });
  }

  /// RQF-315: Picks the newest valid broadcasting row for this request.
  static TeamLocationSnapshot? latestTeamLocation(
    List<Map<String, dynamic>> rows, {
    required String requestId,
  }) {
    final locations = rows
        .where((row) => row['request_id']?.toString() == requestId)
        .where((row) => row['is_on_duty'] != false)
        .map(TeamLocationSnapshot.fromRow)
        .whereType<TeamLocationSnapshot>()
        .toList();

    if (locations.isEmpty) return null;

    locations.sort((a, b) {
      final aTime = a.recordedAt;
      final bTime = b.recordedAt;

      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;

      return bTime.compareTo(aTime);
    });

    return locations.first;
  }

  /// RQF-315: Server ETA first, then a rule-based distance estimate.
  static LiveEta resolveEta(SosRequest request, TeamLocationSnapshot? team) {
    final serverEta = request.lastKnownEtaMinutes;

    if (serverEta != null && serverEta >= 0) {
      return LiveEta(minutes: serverEta, isEstimate: false);
    }

    final residentLat = request.latitude;
    final residentLng = request.longitude;

    if (team == null || residentLat == null || residentLng == null) {
      return LiveEta.unavailable;
    }

    final meters = const Distance().as(
      LengthUnit.Meter,
      LatLng(residentLat, residentLng),
      LatLng(team.latitude, team.longitude),
    );

    final minutes = (meters / 1000 / estimateSpeedKmh * 60).ceil();

    return LiveEta(minutes: minutes < 1 ? 1 : minutes, isEstimate: true);
  }
}
