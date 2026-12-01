import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/offline_item.dart';
import 'connectivity_service.dart';
import 'offline_queue_service.dart';
import 'sos_submission_transport.dart';

typedef SyncItemHandler = Future<void> Function(OfflineItem item);

class SyncService with WidgetsBindingObserver {
  SyncService._({
    ConnectivityService? connectivityService,
    OfflineQueueService? queueService,
    SyncItemHandler? itemHandler,
    String? Function()? currentUserId,
    this._listenToAuthChanges = true,
  }) : _connectivityService = connectivityService ?? ConnectivityService(),
       _queueService = queueService ?? OfflineQueueService.instance,
       _currentUserId = currentUserId ?? _defaultCurrentUserId {
    _itemHandler = itemHandler ?? _defaultSyncItemHandler;
  }

  static final SyncService instance = SyncService._();

  static String? _defaultCurrentUserId() =>
      Supabase.instance.client.auth.currentUser?.id;

  factory SyncService.forTesting({
    required ConnectivityService connectivityService,
    required OfflineQueueService queueService,
    required SyncItemHandler itemHandler,
    String? Function()? currentUserId,
  }) {
    return SyncService._(
      connectivityService: connectivityService,
      queueService: queueService,
      itemHandler: itemHandler,
      currentUserId: currentUserId,
      listenToAuthChanges: false,
    );
  }

  final ConnectivityService _connectivityService;
  final OfflineQueueService _queueService;
  final String? Function() _currentUserId;
  final bool _listenToAuthChanges;
  late final SyncItemHandler _itemHandler;
  StreamSubscription<bool>? _connectionSub;
  StreamSubscription<AuthState>? _authSub;
  Timer? _retryTimer;

  bool _isStarted = false;
  bool _isSyncing = false;
  bool _isOnline = false;

  Future<void>? _activeSyncFuture;
  bool _syncRequestedWhileRunning = false;

  final StreamController<bool> _syncingStateController =
      StreamController<bool>.broadcast();

  Stream<bool> get isSyncingStream => _syncingStateController.stream;
  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;

  /// Exponential retry delay: 2s, 4s, 8s, 16s, capped at 30s.
  static Duration computeRetryDelay(int retryCount) {
    final exponent = retryCount.clamp(1, 5) - 1;
    final seconds = (2 * (1 << exponent)).clamp(2, 30);
    return Duration(seconds: seconds);
  }

  Future<void> start() async {
    if (_isStarted) return;
    _isStarted = true;

    WidgetsBinding.instance.addObserver(this);

    try {
      await _queueService.recoverStuckItems();

      if (_listenToAuthChanges) {
        _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((
          authState,
        ) {
          final shouldSync =
              authState.session != null &&
              (authState.event == AuthChangeEvent.initialSession ||
                  authState.event == AuthChangeEvent.signedIn);

          if (shouldSync) {
            unawaited(syncPendingItems());
          }
        });
      }

      _queueService.onItemQueued = () async {
        if (await _connectivityService.checkConnection()) {
          await syncPendingItems();
        }
      };

      _connectionSub = _connectivityService.connectionStream.listen((
        connected,
      ) {
        _isOnline = connected;
        if (connected) {
          _retryTimer?.cancel();
          unawaited(syncPendingItems());
        }
      });
    } catch (_) {
      // Permit a later start attempt if initialization failed.
      _isStarted = false;
      WidgetsBinding.instance.removeObserver(this);
      rethrow;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncPendingItems());
    }
  }

  /// Processes pending items in strict FIFO order.
  ///
  /// Concurrent callers wait for the active worker and request one
  /// coalesced follow-up pass. This ensures items queued after the active
  /// worker took its snapshot are not left waiting.
  Future<void> syncPendingItems({DateTime? nowOverride}) async {
    final active = _activeSyncFuture;

    if (active != null) {
      _syncRequestedWhileRunning = true;
      await active;
      return;
    }

    final run = _runSyncRequests(nowOverride: nowOverride);
    _activeSyncFuture = run;

    try {
      await run;
    } finally {
      if (identical(_activeSyncFuture, run)) {
        _activeSyncFuture = null;
      }
    }
  }

  Future<void> _runSyncRequests({DateTime? nowOverride}) async {
    _isSyncing = true;
    _emitSyncing(true);

    try {
      var passNowOverride = nowOverride;

      do {
        _syncRequestedWhileRunning = false;

        await _syncPendingItemsOnce(nowOverride: passNowOverride);

        // Only the first pass uses a test time override. Any follow-up pass
        // uses the actual current time so retry backoff remains authoritative.
        passNowOverride = null;
      } while (_syncRequestedWhileRunning);
    } finally {
      _isSyncing = false;
      _emitSyncing(false);
    }
  }

  bool _isForeignAccountSos(OfflineItem item) {
    if (item.requestType != 'sos') return false;

    final data = item.decodedPayload;
    if (data['version'] != 2) return false;

    final actor = data['actor_id'];

    // Malformed identities must still reach the handler's validation.
    if (actor is! String || actor.isEmpty) return false;

    return actor != _currentUserId();
  }

  Future<void> _syncPendingItemsOnce({DateTime? nowOverride}) async {
    final connected = await _connectivityService.checkConnection();
    _isOnline = connected;
    if (!connected) return;

    final items = await _queueService.getPendingItemsInOrder();
    final now = nowOverride ?? DateTime.now();

    for (final item in items) {
      final itemId = item.id;
      if (itemId == null) continue;

      // Park other accounts' SOS entries without changing their state.
      // Do this BEFORE backoff, so their retry times cannot block this user.
      if (_isForeignAccountSos(item)) continue;

      if (!item.isReadyToSync(now)) {
        final retryAt = item.nextRetryAt;
        if (retryAt != null) {
          _scheduleRetryTimer(retryAt);
        }
        // Preserve FIFO among entries eligible for the current account.
        break;
      }

      if (!await _connectivityService.checkConnection()) {
        _isOnline = false;
        break;
      }

      // An account switch may have happened during the connectivity check.
      if (_isForeignAccountSos(item)) continue;

      await _queueService.markSyncing(itemId);

      try {
        await _itemHandler(item);
        await _queueService.markSynced(itemId);
      } catch (error) {
        final nextAttempt = item.retryCount + 1;
        final nextRetryAt = DateTime.now().add(computeRetryDelay(nextAttempt));

        await _queueService.markFailed(
          id: itemId,
          retryCount: nextAttempt,
          nextRetryAt: nextRetryAt,
          errorMessage: error.toString(),
        );

        _scheduleRetryTimer(nextRetryAt);
        break;
      }
    }
  }

  void _scheduleRetryTimer(DateTime nextRetryAt) {
    _retryTimer?.cancel();

    final delay = nextRetryAt.difference(DateTime.now());
    final effectiveDelay = delay.isNegative
        ? const Duration(milliseconds: 50)
        : delay;

    _retryTimer = Timer(effectiveDelay, () {
      unawaited(syncPendingItems());
    });
  }

  void _emitSyncing(bool value) {
    if (!_syncingStateController.isClosed) {
      _syncingStateController.add(value);
    }
  }

  Future<void> _defaultSyncItemHandler(OfflineItem item) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) {
      throw StateError('Cannot sync offline item while signed out.');
    }

    final data = item.decodedPayload;
    final refTag = '[ref:${item.clientId}]';

    switch (item.requestType) {
      case 'sos':
        // Version 2 SOS envelopes use the secure receipt RPC and photo
        // transport. Older SOS payloads retain the existing insert path.
        if (data['version'] == 2) {
          final actor = data['actor_id'];
          final caseId = data['case_id'];

          if (actor is! String || actor != user.id) {
            throw StateError(
              'The original resident account is required to sync this SOS.',
            );
          }

          if (caseId is! String || caseId.isEmpty || item.clientId != caseId) {
            throw StateError('SOS queue identity does not match its case ID.');
          }

          await SosSubmissionTransport.instance.transmit(data);
          return;
        }

        final existing = await client
            .from('requests')
            .select('id')
            .eq('resident_id', user.id)
            .ilike('description', '%$refTag%')
            .maybeSingle();

        if (existing != null) return;

        final rawDescription = (data['description'] as String? ?? '').trim();
        final location = (data['location'] as String? ?? '').trim();
        final medicalEmergency = data['medical_emergency'] == true;
        final emergencyType =
            (data['emergency_type'] as String? ?? 'Evacuation').trim();
        final peopleCount = (data['people_affected'] as num?)?.toInt() ?? 1;

        final combinedDescription = [
          if (rawDescription.isNotEmpty) rawDescription,
          if (location.isNotEmpty) 'Location: $location',
          refTag,
        ].join('\n');

        await client.from('requests').insert({
          'resident_id': user.id,
          'description': combinedDescription,
          'help_type': emergencyType,
          'people_count': peopleCount < 1 ? 1 : peopleCount,
          'victim_categories': medicalEmergency ? ['medical'] : <String>[],
          if (data['latitude'] is num)
            'latitude': (data['latitude'] as num).toDouble(),
          if (data['longitude'] is num)
            'longitude': (data['longitude'] as num).toDouble(),
        });
        return;

      case 'road_report':
      case 'blocked_road':
        final existingRoad = await client
            .from('blocked_roads')
            .select('id')
            .eq('reporter_id', user.id)
            .ilike('note', '%$refTag%')
            .maybeSingle();

        if (existingRoad != null) return;

        final roadName = (data['road_name'] as String? ?? 'Reported Road')
            .trim();
        final rawNote = (data['note'] as String? ?? '').trim();
        final noteWithRef = rawNote.isEmpty ? refTag : '$rawNote\n$refTag';

        await client.from('blocked_roads').insert({
          'reporter_id': user.id,
          'road_name': roadName,
          'note': noteWithRef,
          'latitude': (data['latitude'] as num?)?.toDouble() ?? 0.0,
          'longitude': (data['longitude'] as num?)?.toDouble() ?? 0.0,
          if (data['photo_path'] is String) 'photo_path': data['photo_path'],
        });
        return;

      default:
        throw UnsupportedError(
          'Unsupported offline request type: ${item.requestType}',
        );
    }
  }

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    await _connectionSub?.cancel();
    _connectionSub = null;

    await _authSub?.cancel();
    _authSub = null;

    _retryTimer?.cancel();
    _retryTimer = null;

    _queueService.onItemQueued = null;

    await _syncingStateController.close();
    _isStarted = false;
  }
}
