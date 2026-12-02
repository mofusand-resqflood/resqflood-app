import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sos_request.dart';
import '../models/live_eta.dart';
import 'connectivity_service.dart';
import 'live_eta_cache.dart';
import 'session_work.dart';
import 'tracking_request_cache.dart';

typedef ActiveRequestStreamFactory =
    Stream<List<Map<String, dynamic>>> Function(String userId);

typedef TeamLocationStreamFactory = Stream<List<Map<String, dynamic>>> Function(
  String requestId,
);

typedef AuthUserIdStreamFactory = Stream<String?> Function();

class TrackingService {
  TrackingService._()
    : _cache = TrackingRequestCache(),
      _requestStreamFactory = _createLiveRequestStream,
      _userIdStreamFactory = _authUserIdChanges,
      _reconnectDelay = const Duration(seconds: 3),
      _teamStreamFactory = _createTeamStream,
      _connectivityFactory = (() => ConnectivityService().connectionStream),
      _etaCache = LiveEtaCache(),
      _now = DateTime.now,
      _staleCheckInterval = const Duration(seconds: 15),
      _quietStreamTimeout = const Duration(seconds: 45);

  TrackingService.forTesting({
    required TrackingRequestCacheStore cache,
    required ActiveRequestStreamFactory requestStreamFactory,
    required AuthUserIdStreamFactory userIdStreamFactory,
    Duration reconnectDelay = const Duration(milliseconds: 10),
    TeamLocationStreamFactory? teamLocationStreamFactory,
    Stream<bool> Function()? connectivityStreamFactory,
    LiveEtaCacheStore? etaCache,
    DateTime Function()? now,
    Duration staleCheckInterval = const Duration(seconds: 15),
    Duration quietStreamTimeout = const Duration(seconds: 45),
  }) : _cache = cache,
       _requestStreamFactory = requestStreamFactory,
       _userIdStreamFactory = userIdStreamFactory,
       _reconnectDelay = reconnectDelay,
       _teamStreamFactory =
           teamLocationStreamFactory ??
           ((_) => const Stream<List<Map<String, dynamic>>>.empty()),
       _connectivityFactory =
           connectivityStreamFactory ?? (() => const Stream<bool>.empty()),
       _etaCache = etaCache ?? LiveEtaCache(),
       _now = now ?? DateTime.now,
       _staleCheckInterval = staleCheckInterval,
       _quietStreamTimeout = quietStreamTimeout;

  static final TrackingService instance = TrackingService._();

  final TrackingRequestCacheStore _cache;
  final ActiveRequestStreamFactory _requestStreamFactory;
  final AuthUserIdStreamFactory _userIdStreamFactory;
  final Duration _reconnectDelay;
  final TeamLocationStreamFactory _teamStreamFactory;
  final Stream<bool> Function() _connectivityFactory;
  final LiveEtaCacheStore _etaCache;
  final DateTime Function() _now;
  final Duration _staleCheckInterval;
  final Duration _quietStreamTimeout;

  static Stream<List<Map<String, dynamic>>> _createTeamStream(
    String requestId,
  ) => Supabase.instance.client
      .from('team_locations')
      .stream(primaryKey: ['team_id'])
      .eq('request_id', requestId);

  Stream<LiveEtaState> watchLiveEta() => _LiveEtaWatcher(
    requests: watchActiveRequest,
    teams: _teamStreamFactory,
    connectivity: _connectivityFactory,
    cache: _etaCache,
    now: _now,
    reconnectDelay: _reconnectDelay,
    staleCheckInterval: _staleCheckInterval,
    quietStreamTimeout: _quietStreamTimeout,
  ).stream;

  static Stream<String?> _authUserIdChanges() {
    return Stream<String?>.multi((controller) {
      final auth = Supabase.instance.client.auth;
      controller.add(auth.currentUser?.id);

      final subscription = auth.onAuthStateChange.listen(
        (state) => controller.add(state.session?.user.id),
        onError: controller.addError,
      );

      controller.onCancel = subscription.cancel;
    }).distinct();
  }

  static bool _accessDenied(Object error) =>
      error is AuthException ||
      (error is PostgrestException &&
          const {
            '42501',
            '401',
            '403',
            'PGRST301',
            'PGRST302',
            'PGRST303',
          }.contains(error.code));

  static Stream<List<Map<String, dynamic>>> _createLiveRequestStream(
    String userId,
  ) {
    return Supabase.instance.client
        .from('requests')
        .stream(primaryKey: ['id'])
        .eq('resident_id', userId);
  }

  Future<void> _safeWrite(
    String userId,
    SosRequest request,
    int generation,
  ) async {
    if (!SessionWork.allows(generation, userId: userId)) return;

    try {
      await SessionWork.write(
        generation,
        () => _cache.write(userId, request),
        userId: userId,
      );
    } catch (_) {
      // Persistence is best-effort; live tracking remains authoritative.
    }
  }

  Future<void> _safeClear(String userId, int generation) async {
    if (!SessionWork.allows(generation, userId: userId)) return;

    try {
      await SessionWork.write(
        generation,
        () => _cache.clear(userId),
        userId: userId,
      );
    } catch (_) {
      // A failed cache cleanup must not hide server-confirmed completion.
    }
  }

  Stream<SosRequest?> watchActiveRequest() {
    return Stream<SosRequest?>.multi((controller) {
      StreamSubscription<String?>? authSubscription;
      StreamSubscription<SosRequest?>? requestSubscription;
      var generation = 0;

      Future<void> switchUser(String? userId) async {
        final currentGeneration = ++generation;
        final sessionGeneration = SessionWork.generation;

        // Clear the previous resident's information immediately.
        controller.add(null);

        final previousSubscription = requestSubscription;
        requestSubscription = null;

        // Do not block the new account while the old stream shuts down.
        // Generation checks prevent late events from reaching the listener.
        unawaited(previousSubscription?.cancel());

        if (generation != currentGeneration ||
            userId == null ||
            !SessionWork.allows(sessionGeneration, userId: userId)) {
          return;
        }

        SosRequest? initialRequest;

        try {
          final cached = await _cache.read(userId);

          if (generation != currentGeneration ||
              !SessionWork.allows(sessionGeneration, userId: userId)) {
            return;
          }

          if (cached != null &&
              cached.isActive &&
              cached.residentId == userId) {
            initialRequest = cached.asCached();
            controller.add(initialRequest);
          }
        } catch (_) {
          // Cache failures must not prevent live tracking.
        }

        if (generation != currentGeneration ||
            !SessionWork.allows(sessionGeneration, userId: userId)) {
          return;
        }

        final nextSubscription =
            _watchUser(userId, initialRequest: initialRequest).listen(
              (request) {
                if (generation == currentGeneration &&
                    SessionWork.allows(sessionGeneration, userId: userId)) {
                  controller.add(request);
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (generation == currentGeneration &&
                    SessionWork.allows(sessionGeneration, userId: userId)) {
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
          unawaited(switchUser(null));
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
    final generation = SessionWork.generation;
    SosRequest? lastKnown = initialRequest;

    while (SessionWork.allows(generation, userId: userId)) {
      var emittedCachedFallback = false;

      try {
        await for (final rows in _requestStreamFactory(
          userId,
        ).timeout(_quietStreamTimeout)) {
          if (!SessionWork.allows(generation, userId: userId)) {
            return;
          }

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
            await _safeClear(userId, generation);
            continue;
          }

          final latest = activeRequests.first.withServerConfirmation(
            confirmedAt: _now(),
          );
          lastKnown = latest;

          // Emit live information before attempting local persistence.
          yield latest;
          await _safeWrite(userId, latest, generation);
        }
      } catch (error, stackTrace) {
        if (!SessionWork.allows(generation, userId: userId)) {
          return;
        }

        // Authorization revocation is not an offline fallback.
        if (_accessDenied(error)) {
          lastKnown = null;
          yield null;
          await _safeClear(userId, generation);
        } else if (lastKnown != null && lastKnown.isActive) {
          yield lastKnown.asCached();
          emittedCachedFallback = true;
        } else {
          yield* Stream<SosRequest?>.error(error, stackTrace);
        }
      }

      if (!emittedCachedFallback && lastKnown != null && lastKnown.isActive) {
        yield lastKnown.asCached();
      }

      await Future<void>.delayed(_reconnectDelay);
    }
  }
}

class _LiveEtaWatcher {
  _LiveEtaWatcher({
    required this.requests,
    required this.teams,
    required this.connectivity,
    required this.cache,
    required this.now,
    required this.reconnectDelay,
    required this.staleCheckInterval,
    required this.quietStreamTimeout,
  });

  final Stream<SosRequest?> Function() requests;
  final TeamLocationStreamFactory teams;
  final Stream<bool> Function() connectivity;
  final LiveEtaCacheStore cache;
  final DateTime Function() now;
  final Duration reconnectDelay;
  final Duration staleCheckInterval;
  final Duration quietStreamTimeout;

  late final _output = StreamController<LiveEtaState>(
    onListen: _start,
    onCancel: _close,
  );

  Stream<LiveEtaState> get stream => _output.stream;

  StreamSubscription<SosRequest?>? _requests;
  StreamSubscription<List<Map<String, dynamic>>>? _teams;
  StreamSubscription<bool>? _network;
  Timer? _retry;
  Timer? _clock;

  SosRequest? _request;
  TeamPosition? _team;
  EtaReading? _eta;

  int _revision = 0;
  int _attempt = 0;
  int _generation = 0;

  bool _closed = false;
  bool _online = true;
  bool _teamConnected = false;
  bool _etaCurrent = false;
  bool _loading = true;
  String? _error;

  bool _current(int revision) =>
      !_closed &&
      revision == _revision &&
      _request != null &&
      SessionWork.allows(_generation, userId: _request!.residentId);

  void _emit() {
    if (_closed) return;

    if (_request != null &&
        !SessionWork.allows(_generation, userId: _request!.residentId)) {
      _revision++;
      _stopTeam();
      _request = null;
      _team = null;
      _eta = null;
      _etaCurrent = false;
      _loading = false;
    }

    _output.add(
      LiveEtaState(
        now: now(),
        request: _request,
        team: _team,
        eta: _eta,
        online: _online,
        teamConnected: _teamConnected,
        etaCurrent: _etaCurrent,
        loading: _loading,
        error: _error,
      ),
    );
  }

  void _start() {
    _emit();

    _requests = requests().listen(
      _onRequest,
      onError: (Object _, StackTrace __) {
        _loading = false;
        _error = 'Unable to check your request. Retrying automatically.';
        _etaCurrent = false;
        _emit();
      },
    );

    _network = connectivity().listen(
      (connected) {
        if (_closed) return;

        _online = connected;

        if (!connected) {
          _etaCurrent = false;
          _stopTeam();
        } else {
          _startTeam();
        }

        _emit();
      },
      onError: (Object _, StackTrace __) {
        _online = false;
        _etaCurrent = false;
        _stopTeam();
        _emit();
      },
    );

    _clock = Timer.periodic(staleCheckInterval, (_) => _emit());
  }

  bool _sameAssignment(SosRequest? a, SosRequest b) =>
      a != null &&
      a.id == b.id &&
      a.residentId == b.residentId &&
      a.assignedTeamId == b.assignedTeamId &&
      a.assignedResponderId == b.assignedResponderId;

  void _onRequest(SosRequest? next) {
    if (_closed) return;

    _loading = false;
    _error = null;

    if (next == null) {
      final old = _request;
      final oldGeneration = _generation;

      _revision++;
      _stopTeam();
      _request = null;
      _team = null;
      _eta = null;
      _etaCurrent = false;

      if (old?.residentId != null) {
        unawaited(
          cache
              .clear(old!.residentId!, oldGeneration)
              .catchError((Object _) {}),
        );
      }

      _emit();
      return;
    }

    final changed = !_sameAssignment(_request, next);

    if (changed) {
      _revision++;
      _stopTeam();
      _generation = SessionWork.generation;
      _team = null;
      _eta = null;
      _etaCurrent = false;
    }

    _request = next;

    if (!_current(_revision)) {
      _emit();
      return;
    }

    if (next.isCached) {
      _etaCurrent = false;
      _stopTeam();

      final minutes = next.lastKnownEtaMinutes;

      if (_eta == null && minutes != null && minutes >= 0) {
        // Supports the minimal request cache created before RQF-315.
        _eta = EtaReading(
          minutes: minutes,
          at: next.updatedAt ?? next.lastConfirmedAt ?? next.createdAt,
        );
      }
    } else if (!next.hasAssignment) {
      _team = null;
      _eta = null;
      _etaCurrent = false;

      unawaited(
        cache.clear(next.residentId!, _generation).catchError((Object _) {}),
      );
    } else {
      _updateEta();
      _startTeam();
    }

    if (changed && next.hasAssignment) {
      unawaited(_restore(next, _revision));
    }

    _emit();
  }

  Future<void> _restore(SosRequest request, int revision) async {
    try {
      final saved = await cache.read(request);

      if (!_current(revision) || saved == null || _etaCurrent) {
        return;
      }

      if (_eta == null || saved.at.isAfter(_eta!.at)) {
        _eta = saved;
      }

      _emit();
    } catch (_) {
      // A cache failure must not prevent live tracking.
    }
  }

  void _updateEta() {
    final request = _request;

    if (request == null ||
        request.isCached ||
        !request.hasAssignment ||
        !_online) {
      return;
    }

    final server = request.lastKnownEtaMinutes;
    final serverAt = request.updatedAt ?? request.lastConfirmedAt ?? now();

    final source = server != null && server >= 0
        ? EtaReading(minutes: server, at: serverAt)
        : null;

    final age = now().difference(serverAt);

    final estimate = _teamConnected && _team != null
        ? EtaReading.estimate(request, _team!, now())
        : null;

    if (source != null &&
        age >= const Duration(minutes: -1) &&
        age <= const Duration(minutes: 2)) {
      _eta = source;
      _etaCurrent = true;
    } else if (estimate != null) {
      _eta = estimate;
      _etaCurrent = true;
    } else {
      _etaCurrent = false;

      if (source != null && (_eta == null || source.at.isAfter(_eta!.at))) {
        _eta = source;
      }
    }

    if (_etaCurrent && _eta != null) {
      unawaited(
        cache.save(request, _eta!, _generation).catchError((Object _) {}),
      );
    }
  }

  void _stopTeam() {
    _attempt++;
    _retry?.cancel();
    _retry = null;

    final previous = _teams;
    _teams = null;
    _teamConnected = false;

    unawaited(previous?.cancel());
  }

  void _startTeam() {
    final request = _request;

    if (request == null ||
        request.isCached ||
        !request.hasAssignment ||
        !_online ||
        _teams != null ||
        !_current(_revision)) {
      return;
    }

    _retry?.cancel();
    _retry = null;

    final revision = _revision;
    final attempt = ++_attempt;

    try {
      _teams = teams(request.id!)
          .timeout(quietStreamTimeout)
          .listen(
            (rows) {
              if (!_current(revision) || attempt != _attempt) {
                return;
              }

              final positions =
                  rows
                      .map(TeamPosition.fromJson)
                      .whereType<TeamPosition>()
                      .where((position) => position.belongsTo(_request!))
                      .toList()
                    ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));

              final next = positions.isEmpty ? null : positions.first;

              _teamConnected = true;

              if (next == null ||
                  _team == null ||
                  next.teamId != _team!.teamId ||
                  !next.recordedAt.isBefore(_team!.recordedAt)) {
                _team = next;
              }

              _error = null;
              _updateEta();
              _emit();
            },
            onError: (Object error, StackTrace _) {
              _teamFailed(revision, attempt, error);
            },
            onDone: () {
              _teamFailed(revision, attempt, null);
            },
            cancelOnError: true,
          );
    } catch (error) {
      _teamFailed(revision, attempt, error);
    }
  }

  void _teamFailed(int revision, int attempt, Object? error) {
    if (!_current(revision) || attempt != _attempt) return;

    _stopTeam();
    _etaCurrent = false;
    _error = 'Live team updates unavailable. Retrying automatically.';

    if (error != null && TrackingService._accessDenied(error)) {
      _team = null;
      _eta = null;

      unawaited(
        cache
            .clear(_request!.residentId!, _generation)
            .catchError((Object _) {}),
      );
    }

    _emit();

    _retry = Timer(reconnectDelay, () {
      if (_current(revision)) _startTeam();
    });
  }

  Future<void> _close() async {
    _closed = true;
    _revision++;
    _clock?.cancel();
    _retry?.cancel();

    await _requests?.cancel();
    await _network?.cancel();
    await _teams?.cancel();
  }
}
