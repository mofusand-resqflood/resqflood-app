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
    bool listenToAuthChanges = true,
  }) : _connectivityService =
           connectivityService ?? ConnectivityService(),
       _queueService =
           queueService ?? OfflineQueueService.instance,
       _currentUserId = currentUserId ?? _defaultCurrentUserId,
       _listenToAuthChanges = listenToAuthChanges {
    _itemHandler = itemHandler ?? _defaultSyncItemHandler;
  }

  static final instance = SyncService._();

  static String? _defaultCurrentUserId() =>
      Supabase.instance.client.auth.currentUser?.id;

  factory SyncService.forTesting({
    required ConnectivityService connectivityService,
    required OfflineQueueService queueService,
    required SyncItemHandler itemHandler,
    String? Function()? currentUserId,
  }) => SyncService._(
    connectivityService: connectivityService,
    queueService: queueService,
    itemHandler: itemHandler,
    currentUserId: currentUserId,
    listenToAuthChanges: false,
  );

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
  bool _pausedForLogout = false;
  String? _authorizedResident;
  int _authorizationGeneration = 0;

  Future<void>? _activeSyncFuture;
  bool _syncRequestedWhileRunning = false;

  final _syncingStateController =
      StreamController<bool>.broadcast();

  Stream<bool> get isSyncingStream =>
      _syncingStateController.stream;

  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;

  bool get _maySync =>
      !_pausedForLogout &&
      (!_listenToAuthChanges ||
          (_authorizedResident != null &&
              _authorizedResident == _currentUserId()));

  static Duration computeRetryDelay(int retryCount) {
    final exponent = retryCount.clamp(1, 5).toInt() - 1;

    return Duration(
      seconds: (2 * (1 << exponent)).clamp(2, 30).toInt(),
    );
  }

  void authorizeResident(String userId) {
    if (_currentUserId() != userId) return;

    _authorizationGeneration++;
    _authorizedResident = userId;
    _pausedForLogout = false;

    unawaited(
      syncPendingItems().catchError((Object _) {}),
    );
  }

  Future<void> pauseForLogout() async {
    _pausedForLogout = true;
    _authorizationGeneration++;
    _authorizedResident = null;
    _retryTimer?.cancel();
    _syncRequestedWhileRunning = false;

    await _activeSyncFuture;
  }

  Future<void> _syncIfAuthorized() async {
    try {
      if (_listenToAuthChanges) {
        if (_pausedForLogout) return;

        final userId = _currentUserId();
        if (userId == null) return;

        final generation = _authorizationGeneration;
        final dynamic account =
            await Supabase.instance.client.rpc('my_account_status');

        if (_pausedForLogout ||
            generation != _authorizationGeneration ||
            _currentUserId() != userId) {
          return;
        }

        _authorizedResident = account is Map &&
                account['id'] == userId &&
                account['role'] == 'resident'
            ? userId
            : null;
      }

      await syncPendingItems();
    } catch (_) {
      // Keep the outbox saved on authorization/network failure.
    }
  }

  Future<void> start() async {
    if (_isStarted) return;

    _isStarted = true;
    WidgetsBinding.instance.addObserver(this);

    try {
      await _queueService.recoverStuckItems();

      if (_listenToAuthChanges) {
        _authSub =
            Supabase.instance.client.auth.onAuthStateChange.listen(
          (state) {
            if (state.session?.user.id != _authorizedResident) {
              _authorizationGeneration++;
              _authorizedResident = null;
              _retryTimer?.cancel();
            }
          },
          onError: (Object _, StackTrace __) {},
        );
      }

      _queueService.onItemQueued = () async {
        if (await _connectivityService.checkConnection()) {
          await _syncIfAuthorized();
        }
      };

      _connectionSub =
          _connectivityService.connectionStream.listen((connected) {
        _isOnline = connected;

        if (connected) {
          _retryTimer?.cancel();
          unawaited(_syncIfAuthorized());
        }
      });
    } catch (_) {
      _isStarted = false;
      WidgetsBinding.instance.removeObserver(this);
      rethrow;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncIfAuthorized());
    }
  }

  Future<void> syncPendingItems({
    DateTime? nowOverride,
  }) async {
    if (!_maySync) return;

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

  Future<void> _runSyncRequests({
    DateTime? nowOverride,
  }) async {
    _isSyncing = true;
    _emitSyncing(true);

    try {
      var passNow = nowOverride;

      do {
        _syncRequestedWhileRunning = false;
        await _syncPendingItemsOnce(nowOverride: passNow);
        passNow = null;
      } while (_maySync && _syncRequestedWhileRunning);
    } finally {
      _isSyncing = false;
      _emitSyncing(false);
    }
  }

  bool _parkForAccount(OfflineItem item) {
    // Existing handler/FIFO tests can use synthetic unowned entries.
    // Production never assigns an unowned legacy item to the next login.
    final version2Sos = item.requestType == 'sos' &&
        item.decodedPayload['version'] == 2;

    if (!_listenToAuthChanges && !version2Sos) return false;

    final owner = OfflineQueueService.ownerIdOf(item);
    if (owner == null) return _listenToAuthChanges;

    return owner != _currentUserId();
  }

  Future<void> _syncPendingItemsOnce({
    DateTime? nowOverride,
  }) async {
    final connected = await _connectivityService.checkConnection();
    _isOnline = connected;

    if (!connected || !_maySync) return;

    final items = await _queueService.getPendingItemsInOrder();
    final now = nowOverride ?? DateTime.now();

    for (final item in items) {
      if (!_maySync) break;

      final id = item.id;
      if (id == null || _parkForAccount(item)) continue;

      if (!item.isReadyToSync(now)) {
        if (item.nextRetryAt != null) {
          _scheduleRetryTimer(item.nextRetryAt!);
        }
        break;
      }

      if (!await _connectivityService.checkConnection()) {
        _isOnline = false;
        break;
      }

      if (!_maySync) break;
      if (_parkForAccount(item)) continue;

      await _queueService.markSyncing(id);

      try {
        if (!_maySync) {
          await _queueService.recoverStuckItems();
          break;
        }

        await _itemHandler(item);
        await _queueService.markSynced(id);
      } catch (error) {
        final attempt = item.retryCount + 1;
        final retryAt =
            DateTime.now().add(computeRetryDelay(attempt));

        await _queueService.markFailed(
          id: id,
          retryCount: attempt,
          nextRetryAt: retryAt,
          errorMessage: error.toString(),
        );

        _scheduleRetryTimer(retryAt);
        break;
      }
    }
  }

  void _scheduleRetryTimer(DateTime retryAt) {
    _retryTimer?.cancel();
    if (_pausedForLogout) return;

    final delay = retryAt.difference(DateTime.now());

    _retryTimer = Timer(
      delay.isNegative
          ? const Duration(milliseconds: 50)
          : delay,
      () => unawaited(_syncIfAuthorized()),
    );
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
      throw StateError(
        'Cannot sync offline item while signed out.',
      );
    }

    final data = item.decodedPayload;
    final ref = '[ref:${item.clientId}]';

    switch (item.requestType) {
      case 'sos':
        if (data['version'] == 2) {
          final actor = data['actor_id'];
          final caseId = data['case_id'];

          if (actor is! String || actor != user.id) {
            throw StateError(
              'The original resident account is required to sync this SOS.',
            );
          }

          if (caseId is! String ||
              caseId.isEmpty ||
              item.clientId != caseId) {
            throw StateError(
              'SOS queue identity does not match its case ID.',
            );
          }

          await SosSubmissionTransport.instance.transmit(data);
          return;
        }

        final existing = await client
            .from('requests')
            .select('id')
            .eq('resident_id', user.id)
            .ilike('description', '%$ref%')
            .maybeSingle();

        if (existing != null) return;

        final description =
            (data['description'] as String? ?? '').trim();
        final location =
            (data['location'] as String? ?? '').trim();
        final people =
            (data['people_affected'] as num?)?.toInt() ?? 1;

        await client.from('requests').insert({
          'resident_id': user.id,
          'description': [
            if (description.isNotEmpty) description,
            if (location.isNotEmpty) 'Location: $location',
            ref,
          ].join('\n'),
          'help_type':
              (data['emergency_type'] as String? ?? 'Evacuation')
                  .trim(),
          'people_count': people < 1 ? 1 : people,
          'victim_categories': data['medical_emergency'] == true
              ? ['medical']
              : <String>[],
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
            .ilike('note', '%$ref%')
            .maybeSingle();

        if (existingRoad != null) return;

        final note = (data['note'] as String? ?? '').trim();

        await client.from('blocked_roads').insert({
          'reporter_id': user.id,
          'road_name':
              (data['road_name'] as String? ?? 'Reported Road')
                  .trim(),
          'note': note.isEmpty ? ref : '$note\n$ref',
          'latitude':
              (data['latitude'] as num?)?.toDouble() ?? 0.0,
          'longitude':
              (data['longitude'] as num?)?.toDouble() ?? 0.0,
          if (data['photo_path'] is String)
            'photo_path': data['photo_path'],
        });
        return;

      case 'update':
        // RQF-318: quick update saved while offline.
        final requestId = (data['request_id'] as String? ?? '').trim();
        final updateNote = (data['note'] as String? ?? '').trim();

        if (requestId.isEmpty || updateNote.isEmpty) {
          throw StateError(
            'Queued update is missing its request ID or note.',
          );
        }

        final existingUpdate = await client
            .from('case_updates')
            .select('id')
            .eq('request_id', requestId)
            .eq('author_id', user.id)
            .ilike('note', '%$ref%')
            .limit(1)
            .maybeSingle();

        if (existingUpdate != null) return;

        try {
          await client.from('case_updates').insert({
            'request_id': requestId,
            'status': null,
            'note': updateNote.contains(ref)
                ? updateNote
                : '$updateNote\n$ref',
          });
        } on PostgrestException catch (error) {
          // 42501 = row-level security refused the insert, which means the
          // request is no longer active (rescued, closed or cancelled).
          // Retrying can never succeed, so drop this update instead of
          // blocking every item queued after it.
          if (error.code == '42501') return;
          rethrow;
        }
        return;

      default:
        throw UnsupportedError(
          'Unsupported offline request type: ${item.requestType}',
        );
    }
  }

  Future<void> dispose() async {
    _pausedForLogout = true;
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