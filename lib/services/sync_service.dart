import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/offline_item.dart';
import '../models/road_status.dart';
import 'connectivity_service.dart';
import 'live_alerts_service.dart';
import 'local_database.dart';
import '../core/responder_roles.dart';
import 'mission_service.dart';
import 'offline_queue_service.dart';
import 'panic_alert_service.dart';
import 'sos_submission_transport.dart';

typedef SyncItemHandler = Future<void> Function(OfflineItem item);

/// RQF-385: the account type whose offline items this service may send.
/// RQF-437: shelterManager added.
enum SyncAccountRole { resident, responder, shelterManager }

/// RQF-437: calls one database function. Tests pass a fake one.
typedef SyncRpc =
    Future<dynamic> Function(String function, Map<String, dynamic> params);

class SyncService with WidgetsBindingObserver {
  SyncService._({
    ConnectivityService? connectivityService,
    OfflineQueueService? queueService,
    SyncItemHandler? itemHandler,
    String? Function()? currentUserId,
    bool listenToAuthChanges = true,
    Future<void> Function()? panicAlertFlusher,
    Future<bool> Function()? caseCacheRefresher,
    LocalDatabase? localDatabase,
    SyncRpc? shelterRpc,
  }) : _connectivityService =
           connectivityService ?? ConnectivityService(),
       _queueService =
           queueService ?? OfflineQueueService.instance,
       _currentUserId = currentUserId ?? _defaultCurrentUserId,
       _listenToAuthChanges = listenToAuthChanges,
       _panicAlertFlusherOverride = panicAlertFlusher,
       _caseCacheRefresherOverride = caseCacheRefresher,
       _shelterRpc = shelterRpc ?? _defaultShelterRpc,
       _db = localDatabase ?? LocalDatabase.instance {
    _itemHandler = itemHandler ?? _defaultSyncItemHandler;
  }

  static final instance = SyncService._();

  static String? _defaultCurrentUserId() =>
      Supabase.instance.client.auth.currentUser?.id;

  static Future<dynamic> _defaultShelterRpc(
    String function,
    Map<String, dynamic> params,
  ) => Supabase.instance.client.rpc(function, params: params);

  factory SyncService.forTesting({
    required ConnectivityService connectivityService,
    required OfflineQueueService queueService,
    SyncItemHandler? itemHandler,
    String? Function()? currentUserId,
    Future<void> Function()? panicAlertFlusher,
    Future<bool> Function()? caseCacheRefresher,
    LocalDatabase? localDatabase,
    SyncRpc? shelterRpc,
  }) => SyncService._(
    connectivityService: connectivityService,
    queueService: queueService,
    itemHandler: itemHandler,
    currentUserId: currentUserId,
    listenToAuthChanges: false,
    panicAlertFlusher: panicAlertFlusher,
    caseCacheRefresher: caseCacheRefresher,
    localDatabase: localDatabase,
    shelterRpc: shelterRpc,
  );

  final ConnectivityService _connectivityService;
  final OfflineQueueService _queueService;
  final String? Function() _currentUserId;
  final bool _listenToAuthChanges;
  final Future<void> Function()? _panicAlertFlusherOverride;
  final Future<bool> Function()? _caseCacheRefresherOverride;
  final SyncRpc _shelterRpc;
  final LocalDatabase _db;
  late final SyncItemHandler _itemHandler;

  StreamSubscription<bool>? _connectionSub;
  StreamSubscription<AuthState>? _authSub;
  Timer? _retryTimer;
  Timer? _caseCacheTimer;

  bool _isStarted = false;
  bool _isSyncing = false;
  bool _isOnline = false;
  bool _pausedForLogout = false;
  String? _authorizedResident;
  SyncAccountRole? _authorizedRole;
  int _authorizationGeneration = 0;

  // RQF-385: Last Sync and case cache state.
  DateTime? _lastCaseCacheRefresh;
  static const Duration caseCacheMinInterval = Duration(seconds: 60);
  static const Duration caseCacheRefreshInterval = Duration(minutes: 3);
  static const Duration responderAuthRetryDelay = Duration(seconds: 30);

  /// Nearby cases are kept within this distance when the phone knows its
  /// location. Without a location the newest cases are kept.
  static const double nearbyRadiusKm = 15;
  static const int nearbyCaseLimit = 30;

  /// Time of the last pass that reached the server and left nothing unsent
  /// for this account. Shown as "Last Sync" by the responder header.
  final ValueNotifier<DateTime?> lastSyncAt = ValueNotifier<DateTime?>(null);

  /// The last queued item the server no longer accepted (for example a
  /// status that was already passed). Null when there is none.
  final ValueNotifier<String?> lastConflict = ValueNotifier<String?>(null);

  /// RQF-437: queued shelter items the server refused, for example because
  /// the shelter became full. They stay here, also after a restart, until
  /// the manager tries again or removes them.
  final ValueNotifier<List<ShelterSyncConflict>> shelterConflicts =
      ValueNotifier<List<ShelterSyncConflict>>(const []);

  Future<void> _conflictWrites = Future<void>.value();

  /// With a weak signal a request can hang. After this time it is retried.
  static const Duration shelterRequestTimeout = Duration(seconds: 20);

  final MissionService _missionService = MissionService();

  Future<void>? _activeSyncFuture;
  bool _syncRequestedWhileRunning = false;

  final _syncingStateController =
      StreamController<bool>.broadcast();

  Stream<bool> get isSyncingStream =>
      _syncingStateController.stream;

  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;

  /// The role that is currently allowed to sync, or null.
  SyncAccountRole? get authorizedRole => _authorizedRole;

  bool get _isResponder => _authorizedRole == SyncAccountRole.responder;

  // RQF-437
  bool get _isShelterManager =>
      _authorizedRole == SyncAccountRole.shelterManager;

  /// Never throws (for example in tests without Supabase).
  String? _safeUserId() {
    try {
      return _currentUserId();
    } catch (_) {
      return null;
    }
  }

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
    _authorizedRole = SyncAccountRole.resident;
    _pausedForLogout = false;
    _caseCacheTimer?.cancel();
    unawaited(_loadLastSync(userId));

    unawaited(
      syncPendingItems().catchError((Object _) {}),
    );
  }

  /// RQF-385: lets an active, approved first responder sync their queued
  /// status updates and road reports, flushes queued panic alerts and keeps
  /// the assigned / nearby case cache fresh.
  void authorizeResponder(String userId) {
    if (_safeUserId() != userId) return;

    _authorizationGeneration++;
    _authorizedResident = userId;
    _authorizedRole = SyncAccountRole.responder;
    _pausedForLogout = false;
    _lastCaseCacheRefresh = null;
    unawaited(_loadLastSync(userId));
    _startCaseCacheTimer();

    unawaited(
      syncPendingItems().catchError((Object _) {}),
    );
  }

  /// RQF-437: lets an approved shelter manager sync their queued check-ins,
  /// check-outs and manual households, and saves the shelter's households on
  /// the phone for offline lookup.
  void authorizeShelterManager(String userId) {
    if (_safeUserId() != userId) return;

    _authorizationGeneration++;
    _authorizedResident = userId;
    _authorizedRole = SyncAccountRole.shelterManager;
    _pausedForLogout = false;
    _lastCaseCacheRefresh = null;
    unawaited(_loadLastSync(userId));
    unawaited(
      _changeShelterConflicts(
        userId,
        (saved) => saved,
      ).catchError((Object _) {}),
    );
    _startCaseCacheTimer();

    unawaited(
      syncPendingItems().catchError((Object _) {}),
    );
  }

  Future<void> pauseForLogout() async {
    _pausedForLogout = true;
    _authorizationGeneration++;
    _authorizedResident = null;
    _authorizedRole = null;
    _retryTimer?.cancel();
    _caseCacheTimer?.cancel();
    _lastCaseCacheRefresh = null;
    _syncRequestedWhileRunning = false;
    lastSyncAt.value = null;
    lastConflict.value = null;
    shelterConflicts.value = const [];

    await _activeSyncFuture;
  }

  Future<void> _loadLastSync(String userId) async {
    final saved = await _db.readLastSyncAt(userId);
    if (_authorizedResident == userId && saved != null) {
      final current = lastSyncAt.value;
      if (current == null || saved.isAfter(current)) {
        lastSyncAt.value = saved;
      }
    }
  }

  Future<void> _recordLastSync() async {
    final now = DateTime.now().toUtc();
    lastSyncAt.value = now;

    final userId = _safeUserId();
    if (userId == null || (_listenToAuthChanges && userId != _authorizedResident)) {
      return;
    }

    try {
      await _db.saveLastSyncAt(userId, now);
    } catch (_) {
      // The value on screen is still correct for this session.
    }
  }

  void _startCaseCacheTimer() {
    _caseCacheTimer?.cancel();
    _caseCacheTimer = Timer.periodic(caseCacheRefreshInterval, (_) {
      if ((_isResponder || _isShelterManager) && !_pausedForLogout) {
        unawaited(_syncIfAuthorized());
      }
    });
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

        final isAccount = account is Map && account['id'] == userId;
        final role = isAccount ? account['role'] : null;

        if (role == 'resident') {
          _authorizedResident = userId;
          _authorizedRole = SyncAccountRole.resident;
        } else if (isResponderRole(role) &&
            account['is_active'] == true) {
          // RQF-385: only active (admin approved) responders may sync.
          _authorizedResident = userId;
          _authorizedRole = SyncAccountRole.responder;
        } else if (role == 'shelter_manager' &&
            account['is_active'] == true &&
            account['approval_status'] == 'approved') {
          // RQF-437: only active, admin approved managers may sync.
          _authorizedResident = userId;
          _authorizedRole = SyncAccountRole.shelterManager;
        } else if (role == 'shelter_manager' &&
            account['is_active'] == true) {
          // Waiting for approval: only their own resident items are sent.
          _authorizedResident = userId;
          _authorizedRole = SyncAccountRole.resident;
        } else {
          _authorizedResident = null;
          _authorizedRole = null;
        }
      }

      await syncPendingItems();
    } catch (_) {
      // Keep the outbox saved on authorization/network failure.
      // RQF-385: with weak signal, try again soon for responders.
      // RQF-437: and for shelter managers.
      if ((_isResponder || _isShelterManager) && !_pausedForLogout) {
        _scheduleRetryTimer(DateTime.now().add(responderAuthRetryDelay));
      }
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
              _authorizedRole = null;
              _retryTimer?.cancel();
              _caseCacheTimer?.cancel();
            }
          },
          onError: (Object _, StackTrace _) {},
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
      var clean = false;

      // RQF-385: panic alerts go first. They are the most urgent item and
      // keep their own RQF-361 queue (oldest first).
      if (_isResponder) await _flushPanicAlerts();

      do {
        _syncRequestedWhileRunning = false;
        clean = await _syncPendingItemsOnce(nowOverride: passNow);
        passNow = null;
      } while (_maySync && _syncRequestedWhileRunning);

      // RQF-385: refresh the assigned / nearby case cache after the queue,
      // so the cache already shows the statuses that were just sent.
      var cacheOk = true;
      if (_isResponder && _isOnline && _maySync) {
        cacheOk = await _refreshCaseCacheIfDue();
      }
      // RQF-437: the same for the shelter's households.
      if (_isShelterManager && _isOnline && _maySync) {
        cacheOk = await _refreshShelterHouseholdsIfDue();
      }

      if (clean && cacheOk && _maySync) await _recordLastSync();
    } finally {
      _isSyncing = false;
      _emitSyncing(false);
    }
  }

  /// RQF-437: the role that may send a queued item.
  static SyncAccountRole roleForRequestType(String requestType) {
    if (LocalDatabase.isResponderRequestType(requestType)) {
      return SyncAccountRole.responder;
    }
    if (LocalDatabase.isShelterRequestType(requestType)) {
      return SyncAccountRole.shelterManager;
    }
    return SyncAccountRole.resident;
  }

  /// RQF-341: residents and responders both save road reports offline, so
  /// both may send them. The owner check below keeps accounts apart.
  static bool roleMaySend(String requestType, SyncAccountRole? role) {
    if (role == SyncAccountRole.responder &&
        (requestType == 'road_report' || requestType == 'blocked_road')) {
      return true;
    }
    return roleForRequestType(requestType) == role;
  }

  bool _parkForAccount(OfflineItem item) {
    // RQF-385: responder items wait while a resident is signed in, and
    // resident items wait while a responder is signed in.
    // RQF-437: shelter items wait for a shelter manager.
    if (_listenToAuthChanges &&
        !roleMaySend(item.requestType, _authorizedRole)) {
      return true;
    }

    // Existing handler/FIFO tests can use synthetic unowned entries.
    // Production never assigns an unowned legacy item to the next login.
    final version2Sos = item.requestType == 'sos' &&
        item.decodedPayload['version'] == 2;

    if (!_listenToAuthChanges && !version2Sos) return false;

    final owner = OfflineQueueService.ownerIdOf(item);
    if (owner == null) return _listenToAuthChanges;

    return owner != _currentUserId();
  }

  /// Returns true when the pass reached the end of the queue with nothing
  /// left unsent for this account (used for Last Sync).
  Future<bool> _syncPendingItemsOnce({
    DateTime? nowOverride,
  }) async {
    final connected = await _connectivityService.checkConnection();
    _isOnline = connected;

    if (!connected || !_maySync) return false;

    final pending = await _queueService.getPendingItemsInOrder();
    // A rescue request (SOS) always goes first.
    final items = [
      ...pending.where((item) => item.requestType == 'sos'),
      ...pending.where((item) => item.requestType != 'sos'),
    ];
    final now = nowOverride ?? DateTime.now();

    // A failed item only holds back later items that depend on its order.
    final blocked = <String>{};
    DateTime? nextRetry;
    var clean = true;

    void hold(OfflineItem item, DateTime? retryAt) {
      clean = false;
      final group = _orderGroup(item);
      if (group != null) blocked.add(group);
      if (retryAt != null &&
          (nextRetry == null || retryAt.isBefore(nextRetry!))) {
        nextRetry = retryAt;
        _scheduleRetryTimer(retryAt);
      }
    }

    for (final item in items) {
      if (!_maySync) return false;

      final id = item.id;
      if (id == null || _parkForAccount(item)) continue;
      if (blocked.contains(_orderGroup(item))) continue;

      if (!item.isReadyToSync(now)) {
        hold(item, item.nextRetryAt);
        continue;
      }

      if (!await _connectivityService.checkConnection()) {
        _isOnline = false;
        return false;
      }

      if (!_maySync) return false;
      if (_parkForAccount(item)) continue;

      await _queueService.markSyncing(id);

      try {
        if (!_maySync) {
          await _queueService.recoverStuckItems();
          return false;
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

        hold(item, retryAt);
      }
    }

    return clean;
  }

  /// Items in the same group must be sent in the order they were saved.
  /// Null means the item depends on no other item.
  static String? _orderGroup(OfflineItem item) {
    if (item.requestType == 'sos') return null;
    if (LocalDatabase.isShelterRequestType(item.requestType)) return 'shelter';
    return item.requestType;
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
    if (LocalDatabase.isShelterRequestType(item.requestType)) {
      // RQF-437: check-in, check-out or manual household saved offline.
      await _sendQueuedShelterItem(item);
      return;
    }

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
      case LocalDatabase.requestTypeSosPhoto:
        await SosSubmissionTransport.instance.uploadPhoto(data);
        return;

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
          'source': 'offline_sync',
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
        // RQF-388: a hazard update saved offline changes an existing pin.
        final hazardRoadId = (data['road_id'] as String? ?? '').trim();
        // RQF-341: a resident vote or a responder flood update.
        if (hazardRoadId.isNotEmpty && data['vote'] is String) {
          await _sendQueuedRoadVote(client, hazardRoadId, data);
          return;
        }
        if (hazardRoadId.isNotEmpty && data['flood_update'] == true) {
          await _sendQueuedFloodUpdate(client, hazardRoadId, data);
          return;
        }
        if (hazardRoadId.isNotEmpty) {
          await client
              .from('blocked_roads')
              .update({
                if (data['hazard_type'] is String)
                  'hazard_type': data['hazard_type'],
                if (data['severity'] is String) 'severity': data['severity'],
                if (data['infrastructure_tag'] is String)
                  'infrastructure_tag': data['infrastructure_tag'],
                'note': (data['note'] as String? ?? '').trim(),
              })
              .eq('id', hazardRoadId);
          return;
        }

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
          // RQF-341: the flood fields that were filled in.
          for (final column in FloodRoadInfo.editableColumns)
            column: ?data[column],
          // RQF-388: keep the hazard tags of a hazard pin saved offline.
          if (data['hazard_type'] is String) ...{
            'hazard_type': data['hazard_type'],
            'severity': data['severity'] ?? 'medium',
            if (data['infrastructure_tag'] is String)
              'infrastructure_tag': data['infrastructure_tag'],
            'status': 'verified',
            'verified_by': user.id,
            'verified_at': DateTime.now().toUtc().toIso8601String(),
          },
        });
        return;

      case LocalDatabase.requestTypeMissionStatus:
        // RQF-385: first responder mission status saved while offline.
        await _sendQueuedMissionStatus(item, data);
        return;

      case LocalDatabase.requestTypeResponderRoadReport:
        // RQF-385: first responder road report saved while offline.
        await _sendQueuedRoadReport(client, user.id, ref, data);
        return;

      case LocalDatabase.requestTypeTacticalAlert:
        // RQF-446: one-tap tactical alert saved while offline.
        try {
          await TacticalAlertSender.insertRow(data);
        } on TacticalAlertException catch (error) {
          // The server will never accept it. Drop it so it does not block
          // the items queued after it. The mission card shows this message.
          _reportConflict('${TacticalAlertSender.refusedPrefix} $error');
        }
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

      case LocalDatabase.requestTypeEmergencyAlert:
        // RQF-339: safe check-in or low-battery alert saved while offline.
        // The phone is online again: open the SMS app with the saved
        // message. The resident presses Send there (the app never sends an
        // SMS by itself).
        await EmergencyAlert.deliver(item);
        return;

      default:
        throw UnsupportedError(
          'Unsupported offline request type: ${item.requestType}',
        );
    }
  }

  // -----------------------------------------------------------------------
  // RQF-385: first responder helpers
  // -----------------------------------------------------------------------

  /// Sends a queued mission status with the RQF-362 order rule.
  ///
  /// Conflict rule (status can only move forward):
  /// * the server status is the step just before -> the update is saved;
  /// * the server is already at this step or later (another device, or an
  ///   earlier try that reached the server) -> the item is dropped and the
  ///   server keeps its newer status;
  /// * the case is closed, cancelled or no longer assigned -> dropped.
  /// Network errors are thrown so the normal retry with backoff runs.
  Future<void> _sendQueuedMissionStatus(
    OfflineItem item,
    Map<String, dynamic> data,
  ) async {
    final requestId = (data['request_id'] as String? ?? '').trim();
    final toStatus = (data['to_status'] as String? ?? '').trim();

    MissionStep? step;
    for (final value in MissionStep.values) {
      if (value.requestStatus == toStatus) step = value;
    }

    if (requestId.isEmpty || step == null) {
      _reportConflict('A queued status update was invalid and was removed.');
      return;
    }

    final tappedAt = DateTime.tryParse('${data['tapped_at'] ?? ''}');
    final extra = (data['note'] as String? ?? '').trim();
    final note = [
      if (tappedAt != null)
        'Sent after reconnect (tapped ${_shortTime(tappedAt)})',
      if (extra.isNotEmpty) extra,
    ].join('. ');

    try {
      await _missionService.updateStatus(
        requestId: requestId,
        step: step,
        note: note.isEmpty ? null : note,
      );
    } on MissionStatusOrderException {
      // MissionService already read the server status and refused the move.
      _reportConflict(
        '"${step.label}" was not sent: the case already has a newer or '
        'final status, or is no longer assigned to you.',
      );
    }
  }

  /// RQF-341: sends a vote saved offline. A second vote, or a vote on a road
  /// that was updated in the meantime, can never succeed, so it is dropped.
  Future<void> _sendQueuedRoadVote(
    SupabaseClient client,
    String roadId,
    Map<String, dynamic> data,
  ) async {
    try {
      await client.rpc(
        'vote_flooded_road',
        params: {
          'p_road_id': roadId,
          'p_vote': data['vote'],
          'p_seen_at': data['seen_at'],
        },
      );
    } on PostgrestException catch (error) {
      if (const {
        'RD001',
        'RD002',
        'P0002',
        '42501',
      }.contains(error.code)) {
        return;
      }
      rethrow;
    }
  }

  /// RQF-341: sends a flood status saved offline, unless the road got a newer
  /// update after the responder saved this one.
  Future<void> _sendQueuedFloodUpdate(
    SupabaseClient client,
    String roadId,
    Map<String, dynamic> data,
  ) async {
    final savedAt = data['flood_updated_at'];
    final rows = await client
        .from('blocked_roads')
        .update({
          for (final column in FloodRoadInfo.editableColumns)
            if (data.containsKey(column)) column: data[column],
          for (final column in const [
            'status',
            'verified_by',
            'verified_at',
            'flood_updated_at',
          ])
            column: ?data[column],
        })
        .eq('id', roadId)
        .lte('flood_updated_at', savedAt as Object)
        .select('id');

    if (rows.isEmpty) {
      _reportConflict(
        'The flood status of "${data['road_name'] ?? 'a road'}" was not sent: '
        'the road already has a newer update.',
      );
    }
  }

  Future<void> _sendQueuedRoadReport(
    SupabaseClient client,
    String userId,
    String ref,
    Map<String, dynamic> data,
  ) async {
    final roadName = (data['road_name'] as String? ?? '').trim();
    final status = (data['status'] as String? ?? '').trim();

    if (roadName.isEmpty ||
        !ResponderStatusRule.roadStatuses.contains(status)) {
      _reportConflict('A queued road report was invalid and was removed.');
      return;
    }

    try {
      // The fixed reference makes a retried insert safe: it is never saved
      // twice.
      final existing = await client
          .from('road_status')
          .select('id')
          .eq('created_by', userId)
          .ilike('note', '%$ref%')
          .limit(1)
          .maybeSingle();

      if (existing != null) return;

      var stationId = (data['station_id'] as String? ?? '').trim();
      final zone = (data['zone'] as String?)?.trim();

      if (stationId.isEmpty) {
        stationId = await _responderStationId(client, userId);
      }

      if (stationId.isEmpty) {
        _reportConflict(
          'Road report "$roadName" was not sent: your account has no station.',
        );
        return;
      }

      final note = (data['note'] as String? ?? '').trim();
      final latitude = data['latitude'];
      final longitude = data['longitude'];
      final hasLocation = latitude is num && longitude is num;

      await client.from('road_status').insert({
        'station_id': stationId,
        if (zone != null && zone.isNotEmpty) 'zone': zone,
        'road_name': roadName,
        'status': status,
        'note': note.isEmpty ? ref : '$note\n$ref',
        if (hasLocation) 'latitude': latitude.toDouble(),
        if (hasLocation) 'longitude': longitude.toDouble(),
      });
    } on PostgrestException catch (error) {
      // These errors can never succeed on retry, so the report is dropped
      // instead of blocking every item queued after it:
      // 42501 = row-level security refused (outside the responder's station)
      // 42P01 / 42703 / PGRSTxxx = table or column missing in this project
      // 22xxx / 23xxx = invalid data.
      final code = error.code ?? '';
      if (code == '42501' ||
          code == '42P01' ||
          code == '42703' ||
          code.startsWith('PGRST') ||
          code.startsWith('22') ||
          code.startsWith('23')) {
        _reportConflict(
          'Road report "$roadName" was refused by the server ($code).',
        );
        return;
      }
      rethrow;
    }
  }

  /// The responder's station: `members.station_id` when that table exists,
  /// otherwise `profiles.station_id`. Empty when neither has one.
  Future<String> _responderStationId(
    SupabaseClient client,
    String userId,
  ) async {
    for (final table in const ['members', 'profiles']) {
      try {
        final row = await client
            .from(table)
            .select('station_id')
            .eq('id', userId)
            .maybeSingle();
        final value = row?['station_id']?.toString().trim() ?? '';
        if (value.isNotEmpty) return value;
      } on PostgrestException {
        // Table or column not in this project: try the next one.
      }
    }
    return '';
  }

  void _reportConflict(String message) {
    debugPrint('RQF-385 sync: $message');
    lastConflict.value = message;
  }

  static String _shortTime(DateTime time) {
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _flushPanicAlerts() async {
    try {
      final override = _panicAlertFlusherOverride;
      if (override != null) {
        await override();
      } else if (_listenToAuthChanges) {
        await PanicAlertService.instance.flush();
      }
    } catch (_) {
      // PanicAlertService keeps the alert and retries on its own.
    }
  }

  Future<bool> _refreshCaseCacheIfDue() async {
    final last = _lastCaseCacheRefresh;
    if (last != null &&
        DateTime.now().difference(last) < caseCacheMinInterval) {
      return true;
    }
    return refreshResponderCaseCache();
  }

  /// Downloads the responder's assigned and nearby open cases and saves
  /// them on the phone. Returns false when it could not finish.
  Future<bool> refreshResponderCaseCache() async {
    final override = _caseCacheRefresherOverride;
    if (override != null) {
      final ok = await override();
      if (ok) _lastCaseCacheRefresh = DateTime.now();
      return ok;
    }

    if (!_listenToAuthChanges || !_isResponder) return true;

    final userId = _safeUserId();
    if (userId == null || userId != _authorizedResident) return false;

    try {
      final client = Supabase.instance.client;

      // Same lookup as MissionService.
      final assignedTo = missionFilter(
        userId,
        await fetchTeamIds(client, userId),
      );

      final open = MissionStatusFlow.openStatuses.toList();

      final assignedRows = await client
          .from('requests')
          .select()
          .or(assignedTo)
          .inFilter('status', open)
          .order('updated_at', ascending: false)
          .limit(50);

      // RLS only returns cases this responder may see (their station).
      final openRows = await client
          .from('requests')
          .select()
          .inFilter('status', const ['pending', 'acknowledged', 'assigned'])
          .order('created_at', ascending: false)
          .limit(100);

      final assigned = <Map<String, dynamic>>[];
      for (final row in assignedRows) {
        final copy = _cacheRow(row);
        // Show the queued status if this phone moved the case forward.
        final status = copy['status']?.toString() ?? 'pending';
        copy['status'] = await _queueService.effectiveMissionStatus(
          copy['id'].toString(),
          status,
        );
        assigned.add(copy);
      }

      final nearby = _sortNearby(
        openRows.map(_cacheRow).toList(),
        await _lastKnownPosition(),
      );

      if (userId != _authorizedResident || !_isResponder) return false;

      await _db.saveResponderCases(
        userId: userId,
        assigned: assigned,
        nearby: nearby,
      );
      _lastCaseCacheRefresh = DateTime.now();
      return true;
    } catch (error) {
      debugPrint('RQF-385 case cache refresh failed: $error');
      return false;
    }
  }

  // -----------------------------------------------------------------------
  // RQF-437: shelter manager helpers
  // -----------------------------------------------------------------------

  Future<dynamic> _callShelter(
    String function, [
    Map<String, dynamic> params = const {},
  ]) => _shelterRpc(function, params).timeout(shelterRequestTimeout);

  /// Sends a queued check-in, check-out or manual household.
  ///
  /// Capacity conflict rule: the database checks the capacity again when the
  /// item arrives. When it refuses the item, the item leaves the queue, so
  /// the next households are not blocked, and it is shown to the manager as
  /// a conflict. Network errors are thrown, so the item keeps its place in
  /// the queue and is retried.
  Future<void> _sendQueuedShelterItem(OfflineItem item) async {
    final data = item.decodedPayload;
    final code = data['household_code'] as String?;

    // The list on the phone must be downloaded again after this item.
    _lastCaseCacheRefresh = null;

    try {
      switch (item.requestType) {
        case LocalDatabase.requestTypeShelterCheckIn:
          await _callShelter('check_in_household', {'p_code': code});
        case LocalDatabase.requestTypeShelterCheckOut:
          await _callShelter('check_out_household', {'p_code': code});
        case LocalDatabase.requestTypeShelterManualHousehold:
          await _callShelter('check_in_manual_household', {
            'p_id': data['household_id'],
            'p_people_count': data['people_count'],
            'p_elderly': data['elderly'],
            'p_children': data['children'],
            'p_infants': data['infants'],
            'p_disabled': data['disabled'],
            'p_medical_notes': data['medical_notes'],
            'p_dietary_notes': data['dietary_notes'],
          });
      }
    } on PostgrestException catch (error) {
      if (!_isShelterRefusal(error)) rethrow;

      if (code != null &&
          await _shelterMoveAlreadyDone(item, code, error.message)) {
        await clearShelterConflicts(code);
        return;
      }
      await _addShelterConflict(
        ShelterSyncConflict(
          clientId: item.clientId,
          requestType: item.requestType,
          payload: data,
          reason: error.message,
        ),
      );
      return;
    }

    if (code != null) await clearShelterConflicts(code);
  }

  /// True when the database answered "no", so a retry cannot succeed.
  /// P0001 = a rule in the check-in functions (full, closed, not found...),
  /// 42501 = no permission, PGRST202 = the function does not exist,
  /// 22xxx and 23xxx = invalid data.
  static bool _isShelterRefusal(PostgrestException error) {
    final code = error.code ?? '';
    return code == 'P0001' ||
        code == '42501' ||
        code == 'PGRST202' ||
        code.startsWith('22') ||
        code.startsWith('23');
  }

  /// With a weak signal the first try can be saved while its answer is lost.
  /// The second try is then refused, but there is no conflict.
  Future<bool> _shelterMoveAlreadyDone(
    OfflineItem item,
    String code,
    String reason,
  ) async {
    if (item.requestType == LocalDatabase.requestTypeShelterCheckOut) {
      return reason.contains('is not checked in');
    }

    try {
      final rows = await _downloadShelterHouseholds();
      return rows.any(
        (row) => row['household_code'] == code && row['inside_here'] == true,
      );
    } on PostgrestException catch (error) {
      if (!_isShelterRefusal(error)) rethrow;
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> _downloadShelterHouseholds() async {
    final result = await _callShelter('list_shelter_households');
    return (result as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<bool> _refreshShelterHouseholdsIfDue() async {
    final last = _lastCaseCacheRefresh;
    if (last != null &&
        DateTime.now().difference(last) < caseCacheMinInterval) {
      return true;
    }

    final userId = _safeUserId();
    if (userId == null) return false;

    try {
      final saved = await _db.saveShelterHouseholds(
        userId: userId,
        rows: await _downloadShelterHouseholds(),
      );
      if (saved) _lastCaseCacheRefresh = DateTime.now();
      return saved;
    } catch (error) {
      debugPrint('RQF-437 household cache refresh failed: $error');
      return false;
    }
  }

  /// Changes the saved conflicts, one change at a time. They are saved
  /// before they are shown, so a refused check-in is never lost.
  Future<void> _changeShelterConflicts(
    String? userId,
    List<ShelterSyncConflict> Function(List<ShelterSyncConflict> saved) change,
  ) {
    if (userId == null) return Future<void>.value();

    final run = _conflictWrites.then((_) async {
      final saved = (await _db.readShelterConflicts(
        userId,
      )).map(ShelterSyncConflict.fromJson).toList();
      final next = change(saved);
      if (!listEquals(saved, next)) {
        await _db.saveShelterConflicts(
          userId,
          next.map((conflict) => conflict.toJson()).toList(),
        );
      }
      if (_safeUserId() == userId && !_pausedForLogout) {
        shelterConflicts.value = next;
      }
    });
    _conflictWrites = run.catchError((Object _) {});
    return run;
  }

  /// A household has at most one conflict: the newest one.
  Future<void> _addShelterConflict(ShelterSyncConflict conflict) =>
      _changeShelterConflicts(
        _safeUserId(),
        (saved) => [
          for (final other in saved)
            if (other.clientId != conflict.clientId &&
                (conflict.code == null || other.code != conflict.code))
              other,
          conflict,
        ],
      );

  /// Removes the conflicts of a household that is now checked in or out.
  Future<void> clearShelterConflicts(String code) => _changeShelterConflicts(
    _safeUserId(),
    (saved) => saved.where((conflict) => conflict.code != code).toList(),
  );

  Future<void> dismissShelterConflict(ShelterSyncConflict conflict) =>
      _changeShelterConflicts(
        _safeUserId(),
        (saved) => saved
            .where((other) => other.clientId != conflict.clientId)
            .toList(),
      );

  /// Sends a refused item again, for example after places became free.
  Future<void> retryShelterConflict(ShelterSyncConflict conflict) async {
    final userId = _safeUserId();
    if (userId == null) return;

    // The conflict goes first: the new try may add a new one at once.
    await dismissShelterConflict(conflict);
    try {
      await _queueService.requeueShelterConflict(userId, conflict);
    } catch (_) {
      await _addShelterConflict(conflict);
      rethrow;
    }
  }

  /// Only the columns the responder screens need are kept on the phone.
  static const List<String> _cachedCaseColumns = [
    'id',
    'status',
    'description',
    'help_type',
    'people_count',
    'victim_categories',
    'latitude',
    'longitude',
    'priority',
    'assigned_responder_id',
    'assigned_team_id',
    'last_known_eta_minutes',
    'water_depth_category',
    'station_id',
    'zone',
    'created_at',
    'updated_at',
  ];

  static Map<String, dynamic> _cacheRow(Map<String, dynamic> row) => {
    for (final column in _cachedCaseColumns)
      if (row.containsKey(column)) column: row[column],
  };

  static List<Map<String, dynamic>> _sortNearby(
    List<Map<String, dynamic>> rows,
    ({double latitude, double longitude})? position,
  ) {
    if (position == null) return rows.take(nearbyCaseLimit).toList();

    final withDistance = <Map<String, dynamic>>[];
    for (final row in rows) {
      final lat = row['latitude'];
      final lng = row['longitude'];
      if (lat is! num || lng is! num) continue;

      final km = distanceKm(
        position.latitude,
        position.longitude,
        lat.toDouble(),
        lng.toDouble(),
      );
      if (km <= nearbyRadiusKm) {
        withDistance.add({...row, '_rqf_distance_km': km});
      }
    }

    withDistance.sort(
      (a, b) => (a['_rqf_distance_km'] as double).compareTo(
        b['_rqf_distance_km'] as double,
      ),
    );
    return withDistance.take(nearbyCaseLimit).toList();
  }

  /// Straight-line distance in km (haversine).
  static double distanceKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthKm = 6371.0;
    double rad(double deg) => deg * math.pi / 180;

    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return earthKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  /// Last known phone position without asking for permission or waiting
  /// for GPS. Null on web or when unknown (nearby = newest cases).
  static Future<({double latitude, double longitude})?>
  _lastKnownPosition() async {
    if (kIsWeb) return null;

    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      final position = await Geolocator.getLastKnownPosition().timeout(
        const Duration(seconds: 3),
      );
      if (position == null) return null;
      return (latitude: position.latitude, longitude: position.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Cached cases of the signed-in responder (works offline).
  Future<ResponderCasesSnapshot> cachedResponderCases() async {
    final userId = _safeUserId();
    if (userId == null) return ResponderCasesSnapshot.empty;

    try {
      return await _db.readResponderCases(userId);
    } catch (_) {
      return ResponderCasesSnapshot.empty;
    }
  }

  /// The cached mission row for the Current Mission card when the phone is
  /// offline: [requestId] if given, otherwise the newest assigned open
  /// case. Its status includes updates still waiting in the queue.
  /// Never throws; returns null when nothing is cached.
  Future<Map<String, dynamic>?> cachedMissionRow({String? requestId}) async {
    try {
      final snapshot = await cachedResponderCases();

      Map<String, dynamic>? row;
      for (final candidate in snapshot.assigned) {
        final id = candidate['id']?.toString();
        if (requestId != null && requestId.isNotEmpty) {
          if (id == requestId) {
            row = candidate;
            break;
          }
        } else if (MissionStatusFlow.openStatuses.contains(
          candidate['status'],
        )) {
          row = candidate;
          break;
        }
      }

      if (row == null) return null;

      final copy = Map<String, dynamic>.from(row);
      copy['status'] = await _queueService.effectiveMissionStatus(
        copy['id'].toString(),
        copy['status']?.toString() ?? 'pending',
      );
      return copy;
    } catch (_) {
      return null;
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

    _caseCacheTimer?.cancel();
    _caseCacheTimer = null;

    _queueService.onItemQueued = null;
    await _syncingStateController.close();
    _isStarted = false;
  }
}
