// ResQFlood | First Responder | Header
// RQF-361: Send a panic alert (GPS + member details) to the on-duty members
// of my station. Alerts are queued on the phone when offline and sent on
// reconnect. The sender can cancel the alert.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/panic_alert.dart';
import 'connectivity_service.dart';

/// Result of [PanicAlertService.send].
enum PanicSendOutcome {
  /// The alert is saved in Supabase and visible to the station.
  sent,

  /// No connection. The alert is saved on the phone and will be sent on
  /// reconnect.
  queued,
}

/// Result of [PanicAlertService.cancel].
enum PanicCancelOutcome {
  /// The alert is cancelled (or was never sent).
  cancelled,

  /// No connection. The cancel is saved and will be sent on reconnect.
  queued,
}

/// The server refused the alert (for example: no station on the account,
/// account not approved, or the table/policies are missing). Retrying will
/// not help, so the UI must show the manual fallback (radio / phone call).
class PanicAlertException implements Exception {
  const PanicAlertException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The request did not reach the server. The alert stays in the queue.
class PanicAlertNetworkException implements Exception {
  const PanicAlertNetworkException([this.cause]);

  final Object? cause;

  @override
  String toString() => 'Network error: $cause';
}

/// Backend used by [PanicAlertService]. Swapped for a fake in tests.
abstract class PanicAlertRemote {
  String? get currentUserId;

  /// Inserts one row. Must treat a duplicate `client_id` as success.
  Future<void> insert(Map<String, dynamic> row);

  /// Sets the sender's own alert to `cancelled`.
  Future<void> cancel(String clientId, DateTime cancelledAt);

  /// Realtime list of panic alerts the database lets this user read
  /// (RLS: same station, approved responder, not off duty).
  Stream<List<PanicAlert>> watchStationAlerts();
}

class SupabasePanicAlertRemote implements PanicAlertRemote {
  SupabasePanicAlertRemote([SupabaseClient? client]) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  /// Null when Supabase is not initialised yet (for example in widget tests
  /// of other screens), so the shell never crashes because of this feature.
  SupabaseClient? get _dbOrNull {
    try {
      return _db;
    } catch (_) {
      return null;
    }
  }

  static const String table = 'panic_alerts';

  @override
  String? get currentUserId => _dbOrNull?.auth.currentUser?.id;

  @override
  Future<void> insert(Map<String, dynamic> row) async {
    try {
      await _db.from(table).insert(row).timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      // Unique client_id: this alert was already saved by an earlier try.
      if (error.code == '23505') return;
      throw _mapPostgrestError(error);
    } on TimeoutException catch (error) {
      throw PanicAlertNetworkException(error);
    } on AuthException catch (error) {
      throw PanicAlertException(
        'Your session has ended. Sign in again. (${error.message})',
      );
    } catch (error) {
      throw PanicAlertNetworkException(error);
    }
  }

  @override
  Future<void> cancel(String clientId, DateTime cancelledAt) async {
    try {
      await _db
          .from(table)
          .update({
            'status': PanicAlertStatus.cancelled.value,
            'cancelled_at': cancelledAt.toUtc().toIso8601String(),
          })
          .eq('client_id', clientId)
          .timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error);
    } on TimeoutException catch (error) {
      throw PanicAlertNetworkException(error);
    } on AuthException catch (error) {
      throw PanicAlertException(
        'Your session has ended. Sign in again. (${error.message})',
      );
    } catch (error) {
      throw PanicAlertNetworkException(error);
    }
  }

  @override
  Stream<List<PanicAlert>> watchStationAlerts() {
    final db = _dbOrNull;
    if (db == null) return Stream<List<PanicAlert>>.value(const []);
    return db
        .from(table)
        .stream(primaryKey: ['id'])
        .order('triggered_at', ascending: false)
        .limit(50)
        .map(
          (rows) => rows
              .map((row) => PanicAlert.fromJson(row))
              .toList(growable: false),
        );
  }

  Exception _mapPostgrestError(PostgrestException error) {
    final status = int.tryParse(error.code ?? '');
    // Gateway / server errors: the server may come back, keep the alert.
    if (status != null && status >= 500) {
      return PanicAlertNetworkException(error);
    }
    return PanicAlertException(error.message);
  }
}

/// One alert stored on the phone until it is sent (and, if cancelled,
/// until the cancel is sent).
@immutable
class QueuedPanicAlert {
  const QueuedPanicAlert({
    required this.clientId,
    required this.ownerId,
    required this.triggeredAt,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.isLastKnownLocation = false,
    this.sent = false,
    this.cancelRequested = false,
    this.cancelledAt,
  });

  final String clientId;
  final String ownerId;
  final DateTime triggeredAt;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final bool isLastKnownLocation;
  final bool sent;
  final bool cancelRequested;
  final DateTime? cancelledAt;

  bool get hasLocation => latitude != null && longitude != null;

  /// Waiting for the network (insert or cancel not yet confirmed).
  bool get isPending => sent ? cancelRequested : !cancelRequested;

  QueuedPanicAlert copyWith({
    bool? sent,
    bool? cancelRequested,
    DateTime? cancelledAt,
  }) {
    return QueuedPanicAlert(
      clientId: clientId,
      ownerId: ownerId,
      triggeredAt: triggeredAt,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      isLastKnownLocation: isLastKnownLocation,
      sent: sent ?? this.sent,
      cancelRequested: cancelRequested ?? this.cancelRequested,
      cancelledAt: cancelledAt ?? this.cancelledAt,
    );
  }

  /// Columns the app is allowed to insert. Station and member details are
  /// filled by the database trigger from the sender's profile.
  Map<String, dynamic> toInsertRow() => {
    'client_id': clientId,
    'latitude': latitude,
    'longitude': longitude,
    'accuracy_m': accuracyMeters,
    'location_is_last_known': isLastKnownLocation,
    'triggered_at': triggeredAt.toUtc().toIso8601String(),
  };

  Map<String, dynamic> toJson() => {
    'client_id': clientId,
    'owner_id': ownerId,
    'triggered_at': triggeredAt.toUtc().toIso8601String(),
    'latitude': latitude,
    'longitude': longitude,
    'accuracy_m': accuracyMeters,
    'location_is_last_known': isLastKnownLocation,
    'sent': sent,
    'cancel_requested': cancelRequested,
    'cancelled_at': cancelledAt?.toUtc().toIso8601String(),
  };

  static QueuedPanicAlert? fromJson(Object? json) {
    if (json is! Map) return null;
    final clientId = json['client_id'];
    final ownerId = json['owner_id'];
    final triggeredAt = DateTime.tryParse('${json['triggered_at']}');
    if (clientId is! String || ownerId is! String || triggeredAt == null) {
      return null;
    }
    double? toDouble(Object? v) => v is num ? v.toDouble() : null;
    final cancelledAt = json['cancelled_at'];
    return QueuedPanicAlert(
      clientId: clientId,
      ownerId: ownerId,
      triggeredAt: triggeredAt,
      latitude: toDouble(json['latitude']),
      longitude: toDouble(json['longitude']),
      accuracyMeters: toDouble(json['accuracy_m']),
      isLastKnownLocation: json['location_is_last_known'] == true,
      sent: json['sent'] == true,
      cancelRequested: json['cancel_requested'] == true,
      cancelledAt: cancelledAt is String
          ? DateTime.tryParse(cancelledAt)
          : null,
    );
  }
}

class PanicAlertService {
  PanicAlertService({
    PanicAlertRemote? remote,
    Future<bool> Function()? isOnline,
    Stream<bool>? connectionChanges,
    DateTime Function()? now,
    this.retryInterval = const Duration(seconds: 30),
  }) : _remote = remote ?? SupabasePanicAlertRemote(),
       _isOnlineOverride = isOnline,
       _connectionChangesOverride = connectionChanges,
       _now = now ?? DateTime.now;

  static PanicAlertService? _instance;

  /// Shared instance used by the panic button and the Live Alerts feed.
  static PanicAlertService get instance => _instance ??= PanicAlertService();

  /// Local queue key (SharedPreferences works on Android, iOS and web).
  static const String storageKey = 'rqf361_panic_alert_queue';

  /// A sent alert is shown as "active" on the sender's phone for this long,
  /// unless it is cancelled first.
  static const Duration activeWindow = Duration(hours: 12);

  final PanicAlertRemote _remote;
  final Future<bool> Function()? _isOnlineOverride;
  final Stream<bool>? _connectionChangesOverride;
  final DateTime Function() _now;
  final Duration retryInterval;

  ConnectivityService? _connectivity;
  StreamSubscription<bool>? _connectionSub;
  Timer? _retryTimer;
  Future<void>? _runningFlush;
  Future<void> _queueLock = Future<void>.value();
  bool _started = false;

  /// The signed-in member's latest alert that is not cancelled.
  final ValueNotifier<QueuedPanicAlert?> activeAlert =
      ValueNotifier<QueuedPanicAlert?>(null);

  /// Number of alerts / cancels still waiting for the network.
  final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);

  String? get currentUserId => _remote.currentUserId;

  ConnectivityService get _connectivityService =>
      _connectivity ??= ConnectivityService();

  Future<bool> _isOnline() async {
    final override = _isOnlineOverride;
    if (override != null) return override();
    try {
      return await _connectivityService.checkConnection();
    } catch (_) {
      // If the plugin fails, try the request anyway.
      return true;
    }
  }

  /// Starts listening for reconnects. Safe to call many times.
  Future<void> start() async {
    if (_started) {
      await _refreshNotifiers();
      return;
    }
    _started = true;

    final changes =
        _connectionChangesOverride ?? _connectivityService.connectionStream;
    _connectionSub = changes.listen((online) {
      if (online) unawaited(flush());
    }, onError: (_) {});

    await _refreshNotifiers();
    unawaited(flush());
  }

  /// Sends a panic alert. The alert is written to the phone first, so it is
  /// never lost if the app closes. Throws [PanicAlertException] if the
  /// server refuses it.
  Future<PanicSendOutcome> send({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    bool isLastKnownLocation = false,
  }) async {
    final userId = _remote.currentUserId;
    if (userId == null) {
      throw const PanicAlertException(
        'You are not signed in. Sign in again, or call your station.',
      );
    }

    final hasLocation = latitude != null && longitude != null;
    final alert = QueuedPanicAlert(
      clientId: newClientId(),
      ownerId: userId,
      triggeredAt: _now().toUtc(),
      latitude: hasLocation ? latitude : null,
      longitude: hasLocation ? longitude : null,
      accuracyMeters: hasLocation ? accuracyMeters : null,
      isLastKnownLocation: hasLocation && isLastKnownLocation,
    );

    await _withQueue((queue) => queue.add(alert));
    await _refreshNotifiers();

    if (!await _isOnline()) {
      _scheduleRetry();
      return PanicSendOutcome.queued;
    }

    try {
      await _insertAndConfirm(alert);
    } on PanicAlertNetworkException {
      _scheduleRetry();
      return PanicSendOutcome.queued;
    } on PanicAlertException {
      await _remove(alert.clientId);
      rethrow;
    }

    return PanicSendOutcome.sent;
  }

  /// Cancels the alert with [clientId]. If it was not sent yet, it is
  /// simply never sent.
  Future<PanicCancelOutcome> cancel(String clientId) async {
    final userId = _remote.currentUserId;
    if (userId == null) {
      throw const PanicAlertException('You are not signed in.');
    }
    final cancelledAt = _now().toUtc();

    final neverSent = await _withQueue((queue) {
      final index = queue.indexWhere((a) => a.clientId == clientId);
      if (index == -1) {
        // Not on this phone (for example the app was reinstalled), so it is
        // already on the server: cancel it there.
        queue.add(
          QueuedPanicAlert(
            clientId: clientId,
            ownerId: userId,
            triggeredAt: cancelledAt,
            sent: true,
            cancelRequested: true,
            cancelledAt: cancelledAt,
          ),
        );
        return false;
      }
      if (!queue[index].sent) {
        // Never reached the server: drop it. If an insert is in flight
        // right now, _insertAndConfirm sees it is gone and cancels it.
        queue.removeAt(index);
        return true;
      }
      queue[index] = queue[index].copyWith(
        cancelRequested: true,
        cancelledAt: cancelledAt,
      );
      return false;
    });
    await _refreshNotifiers();

    if (neverSent) return PanicCancelOutcome.cancelled;

    if (!await _isOnline()) {
      _scheduleRetry();
      return PanicCancelOutcome.queued;
    }

    try {
      await _remote.cancel(clientId, cancelledAt);
    } on PanicAlertNetworkException {
      _scheduleRetry();
      return PanicCancelOutcome.queued;
    } on PanicAlertException {
      // Server refused (for example the alert was already resolved).
      await _remove(clientId);
      rethrow;
    }

    await _remove(clientId);
    return PanicCancelOutcome.cancelled;
  }

  /// Sends every queued alert / cancel that belongs to the signed-in user.
  /// Called on reconnect, by the retry timer and at start.
  Future<void> flush() {
    final running = _runningFlush;
    if (running != null) return running;

    final future = _flush().whenComplete(() => _runningFlush = null);
    _runningFlush = future;
    return future;
  }

  Future<void> _flush() async {
    final userId = _remote.currentUserId;
    if (userId == null) return;
    if (!await _isOnline()) {
      await _refreshNotifiers();
      _scheduleRetry();
      return;
    }

    // Oldest first so alerts arrive in the order they were pressed.
    final snapshot = (await _load())
      ..sort((a, b) => a.triggeredAt.compareTo(b.triggeredAt));

    for (final alert in snapshot) {
      // Another member's alert waits for that member to sign in.
      if (alert.ownerId != userId) continue;

      try {
        if (!alert.sent) {
          await _insertAndConfirm(alert);
        } else if (alert.cancelRequested) {
          await _remote.cancel(
            alert.clientId,
            alert.cancelledAt ?? _now().toUtc(),
          );
          await _remove(alert.clientId);
        } else if (_now().toUtc().difference(alert.triggeredAt) >=
            activeWindow) {
          await _remove(alert.clientId); // Old sent alert: forget it.
        }
      } on PanicAlertNetworkException {
        _scheduleRetry();
        break;
      } on PanicAlertException catch (error) {
        debugPrint('RQF-361 panic alert dropped by server: $error');
        await _remove(alert.clientId);
      }
    }

    await _refreshNotifiers();
  }

  /// Inserts [alert], then marks it sent. If the member cancelled it while
  /// the insert was in flight, the cancel is sent straight away.
  Future<void> _insertAndConfirm(QueuedPanicAlert alert) async {
    await _remote.insert(alert.toInsertRow());

    final stillWanted = await _withQueue((queue) {
      final index = queue.indexWhere((a) => a.clientId == alert.clientId);
      if (index == -1) return false;
      queue[index] = queue[index].copyWith(sent: true);
      return !queue[index].cancelRequested;
    });

    if (!stillWanted) {
      final cancelledAt = _now().toUtc();
      await _withQueue((queue) {
        queue.removeWhere((a) => a.clientId == alert.clientId);
        queue.add(
          alert.copyWith(
            sent: true,
            cancelRequested: true,
            cancelledAt: cancelledAt,
          ),
        );
      });
      await _remote.cancel(alert.clientId, cancelledAt);
      await _remove(alert.clientId);
    }
    await _refreshNotifiers();
  }

  /// Realtime station feed (only alerts that are open or acknowledged and
  /// newer than [activeWindow]).
  Stream<List<PanicAlert>> watchStationAlerts() {
    return _remote.watchStationAlerts().map((alerts) {
      final cutoff = _now().toUtc().subtract(activeWindow);
      return alerts
          .where((a) => a.isActive && a.triggeredAt.isAfter(cutoff))
          .toList(growable: false);
    });
  }

  /// All locally stored alerts (for tests and debugging).
  Future<List<QueuedPanicAlert>> queuedAlerts() => _load();

  void _scheduleRetry() {
    if (_retryTimer?.isActive ?? false) return;
    _retryTimer = Timer(retryInterval, () {
      _retryTimer = null;
      if (pendingCount.value > 0) unawaited(flush());
    });
  }

  Future<void> _refreshNotifiers() async {
    final userId = _remote.currentUserId;
    final mine =
        (await _load())
            .where((a) => userId != null && a.ownerId == userId)
            .toList()
          ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

    final cutoff = _now().toUtc().subtract(activeWindow);
    QueuedPanicAlert? active;
    for (final alert in mine) {
      if (!alert.cancelRequested && alert.triggeredAt.isAfter(cutoff)) {
        active = alert;
        break;
      }
    }

    activeAlert.value = active;
    pendingCount.value = mine.where((a) => a.isPending).length;
  }

  Future<void> _remove(String clientId) async {
    await _withQueue(
      (queue) => queue.removeWhere((a) => a.clientId == clientId),
    );
    await _refreshNotifiers();
  }

  /// Runs one load-change-save step at a time, so a send and a flush
  /// running together can never overwrite each other's alerts.
  Future<T> _withQueue<T>(T Function(List<QueuedPanicAlert> queue) change) {
    final result = _queueLock.then((_) async {
      final queue = await _load();
      final value = change(queue);
      await _save(queue);
      return value;
    });
    _queueLock = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<List<QueuedPanicAlert>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return <QueuedPanicAlert>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <QueuedPanicAlert>[];
      return decoded
          .map(QueuedPanicAlert.fromJson)
          .whereType<QueuedPanicAlert>()
          .toList();
    } catch (_) {
      return <QueuedPanicAlert>[];
    }
  }

  Future<void> _save(List<QueuedPanicAlert> queue) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode(queue.map((a) => a.toJson()).toList()),
    );
  }

  /// Random UUID v4. Used as `client_id` so a retried insert never creates
  /// a second alert.
  static String newClientId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<void> dispose() async {
    _retryTimer?.cancel();
    await _connectionSub?.cancel();
    _started = false;
  }
}
