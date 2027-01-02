// ResQFlood | First Responder | Home
// RQF-366: Live Alerts. Joins three Supabase Realtime sources into one list:
//  * public.case_updates  (resident quick updates)
//  * public.blocked_roads (verified road closures + RQF-388 hazards)
//  * public.panic_alerts  (station panic alerts)
// RQF-388: also merges offline-queued road/hazard reports from
// OfflineQueueService so responders see them while offline.
// RQF-431: also merges public.urgent_needs (flagged by shelter managers).
// RQF-446: also merges public.tactical_alerts, and TacticalAlertSender (end
// of this file) sends them.

import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/live_alert.dart';
import '../models/offline_item.dart';
import '../models/panic_alert.dart';
import 'connectivity_service.dart';
import 'local_database.dart';
import 'location_service.dart';
import 'offline_queue_service.dart';
import 'panic_alert_service.dart';

typedef LiveRowStream = Stream<List<Map<String, dynamic>>>;

class LiveAlertsService {
  LiveAlertsService({
    LiveRowStream? caseUpdates,
    LiveRowStream? roadReports,
    LiveRowStream? urgentNeeds,
    LiveRowStream? tacticalAlerts,
    Stream<List<PanicAlert>>? panicAlerts,
    Stream<List<OfflineItem>>? queuedItems,
    DateTime Function()? now,
    this.maxAge = const Duration(hours: 24),
    this.maxItems = 30,
  }) : _caseUpdates = caseUpdates ?? _supabaseRows('case_updates'),
        _roadReports = roadReports ?? _supabaseRows('blocked_roads'),
        _urgentNeeds = urgentNeeds ?? _supabaseRows('urgent_needs'),
        _tacticalAlerts = tacticalAlerts ?? _supabaseRows('tactical_alerts'),
        _panicAlerts =
            panicAlerts ?? PanicAlertService.instance.watchStationAlerts(),
        _queuedItems = queuedItems ?? _offlineQueueStream(),
        _now = now ?? DateTime.now;

  final Duration maxAge;
  final int maxItems;

  final LiveRowStream _caseUpdates;
  final LiveRowStream _roadReports;
  final LiveRowStream _urgentNeeds;
  final LiveRowStream _tacticalAlerts;
  final Stream<List<PanicAlert>> _panicAlerts;
  final Stream<List<OfflineItem>> _queuedItems;
  final DateTime Function() _now;

  static LiveRowStream _supabaseRows(String table) {
    try {
      return Supabase.instance.client
          .from(table)
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .limit(50);
    } catch (_) {
      return Stream<List<Map<String, dynamic>>>.value(
        const <Map<String, dynamic>>[],
      );
    }
  }

  static Stream<List<OfflineItem>> _offlineQueueStream() {
    try {
      return OfflineQueueService.instance.itemsStream;
    } catch (_) {
      return Stream<List<OfflineItem>>.value(const <OfflineItem>[]);
    }
  }

  static const String _updates = 'updates';
  static const String _roads = 'roads';
  static const String _panics = 'panics';

  Stream<List<LiveAlert>> watch() {
    late StreamController<List<LiveAlert>> controller;
    final subscriptions = <StreamSubscription<dynamic>>[];
    final reported = <String>{};
    final failed = <String>{};
    var updates = <LiveAlert>[];
    var roads = <LiveAlert>[];
    var panics = <LiveAlert>[];
    var queued = <LiveAlert>[];
    var needs = <LiveAlert>[];
    var tactical = <LiveAlert>[];

    void emit() {
      if (reported.length < 3 || controller.isClosed) return;
      final cutoff = _now().toUtc().subtract(maxAge);
      final others = <LiveAlert>[
        ...updates.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
        ...roads.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
        ...needs.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
        ...tactical.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
      ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final room = maxItems > panics.length ? maxItems - panics.length : 0;
      final merged = <LiveAlert>[
        ...panics,
        ...queued,
        ...others.take(room),
      ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      controller.add(List<LiveAlert>.unmodifiable(merged));
    }

    void onFailure(String source, Object error, StackTrace stack) {
      reported.add(source);
      failed.add(source);
      if (failed.length == 3) {
        if (!controller.isClosed) controller.addError(error, stack);
      } else {
        emit();
      }
    }

    controller = StreamController<List<LiveAlert>>(
      onListen: () {
        subscriptions.add(
          _caseUpdates.listen(
                (rows) {
              failed.remove(_updates);
              reported.add(_updates);
              updates = rows
                  .map(LiveAlert.fromCaseUpdate)
                  .whereType<LiveAlert>()
                  .toList();
              emit();
            },
            onError: (Object error, StackTrace stack) {
              updates = <LiveAlert>[];
              onFailure(_updates, error, stack);
            },
          ),
        );
        subscriptions.add(
          _roadReports.listen(
                (rows) {
              failed.remove(_roads);
              reported.add(_roads);
              roads = rows
                  .map(LiveAlert.fromBlockedRoad)
                  .whereType<LiveAlert>()
                  .toList();
              emit();
            },
            onError: (Object error, StackTrace stack) {
              roads = <LiveAlert>[];
              onFailure(_roads, error, stack);
            },
          ),
        );
        subscriptions.add(
          _panicAlerts.listen(
                (alerts) {
              failed.remove(_panics);
              reported.add(_panics);
              panics = alerts.map(LiveAlert.fromPanic).toList();
              emit();
            },
            onError: (Object error, StackTrace stack) {
              panics = <LiveAlert>[];
              onFailure(_panics, error, stack);
            },
          ),
        );

        // RQF-431: urgent needs from shelters.
        subscriptions.add(
          _urgentNeeds.listen(
                (rows) {
              needs = rows
                  .map(LiveAlert.fromUrgentNeed)
                  .whereType<LiveAlert>()
                  .toList();
              emit();
            },
            onError: (_) {
              needs = <LiveAlert>[];
              emit();
            },
          ),
        );

        // RQF-446: one-tap tactical alerts from my station.
        subscriptions.add(
          _tacticalAlerts.listen(
                (rows) {
              tactical = rows
                  .map(LiveAlert.fromTacticalAlert)
                  .whereType<LiveAlert>()
                  .toList();
              emit();
            },
            onError: (_) {
              tactical = <LiveAlert>[];
              emit();
            },
          ),
        );

        // RQF-388: include offline-queued road/hazard reports.
        subscriptions.add(
          _queuedItems.listen(
                (items) {
              final local = <LiveAlert>[];
              for (final item in items) {
                if (!item.requestType.toLowerCase().contains('road')) {
                  continue;
                }
                final payload = item.decodedPayload;
                final hazardType = payload['hazard_type']?.toString();
                final isHazard =
                    hazardType != null && hazardType.trim().isNotEmpty;
                final severity =
                (payload['severity'] ?? 'medium').toString().toUpperCase();
                final roadName =
                (payload['road_name'] ?? 'Queued report').toString();
                final note = (payload['note'] ?? '').toString().trim();

                local.add(
                  LiveAlert(
                    id: 'offline_road_${item.id}',
                    type: LiveAlertType.roadClosure,
                    title: isHazard
                        ? 'OFFLINE HAZARD: ${hazardType.replaceAll('_', ' ').toUpperCase()}'
                        : 'OFFLINE Road Report',
                    message: isHazard
                        ? '$roadName · Severity: $severity${note.isNotEmpty ? ' · $note' : ''}'
                        : '$roadName (waiting to sync)',
                    timestamp: item.createdAt,
                    hazardType: isHazard ? hazardType.trim() : null,
                    severity: isHazard ? severity : null,
                  ),
                );
              }
              queued = local;
              emit();
            },
            onError: (_) {
              queued = <LiveAlert>[];
              emit();
            },
          ),
        );
      },
      onCancel: () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
        subscriptions.clear();
      },
    );

    return controller.stream;
  }
}

// ---------------------------------------------------------------------------
// RQF-446: sends a one-tap tactical alert to the station Live Alerts feed.
// ---------------------------------------------------------------------------

/// What happened to a tapped alert.
class TacticalSendResult {
  const TacticalSendResult({required this.queued, required this.hasLocation});

  /// True when there was no signal: the alert is saved on the phone and
  /// SyncService sends it on reconnect.
  final bool queued;
  final bool hasLocation;
}

/// The server refused the alert (for example: no station on the account).
/// Retrying will not help, so the responder must use the radio.
class TacticalAlertException implements Exception {
  const TacticalAlertException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TacticalAlertSender {
  TacticalAlertSender({
    Future<void> Function(Map<String, dynamic> row)? insert,
    Future<void> Function(Map<String, dynamic> row)? queue,
    Future<bool> Function()? isOnline,
    Future<ResidentLocation?> Function()? readLocation,
    DateTime Function()? now,
  }) : _insert = insert ?? insertRow,
       _queue = queue ?? OfflineQueueService.instance.queueTacticalAlert,
       _isOnline = isOnline ?? ConnectivityService().checkConnection,
       _readLocation = readLocation ?? _readGps,
       _now = now ?? DateTime.now;

  /// Starts the SyncService message when a queued alert was refused.
  static const String refusedPrefix = 'Tactical alert not sent:';

  final Future<void> Function(Map<String, dynamic> row) _insert;
  final Future<void> Function(Map<String, dynamic> row) _queue;
  final Future<bool> Function() _isOnline;
  final Future<ResidentLocation?> Function() _readLocation;
  final DateTime Function() _now;

  /// Sends [preset] with the GPS point. The database adds the team ID,
  /// station and name of the signed-in responder. With no signal the alert
  /// is queued. Throws [TacticalAlertException] when the server refuses it.
  Future<TacticalSendResult> send(TacticalAlertPreset preset) async {
    final tappedAt = _now().toUtc();

    ResidentLocation? location;
    try {
      location = await _readLocation();
    } catch (_) {
      // An alert without GPS is better than no alert.
    }

    final row = <String, dynamic>{
      'client_id': LocalDatabase.generateFixedId(),
      'alert_type': preset.value,
      'latitude': location?.latitude,
      'longitude': location?.longitude,
      'location_is_last_known': location?.isLastKnown ?? false,
      'tapped_at': tappedAt.toIso8601String(),
    };

    var sent = false;
    try {
      if (await _isOnline()) {
        await _insert(row);
        sent = true;
      }
    } on TacticalAlertException {
      rethrow;
    } catch (_) {
      // Weak signal: queue it below.
    }
    if (!sent) await _queue(row);

    return TacticalSendResult(queued: !sent, hasLocation: location != null);
  }

  /// Inserts one alert. Also used by SyncService for queued alerts.
  /// Throws [TacticalAlertException] when a retry can never succeed, and
  /// any other error when the alert should be tried again.
  static Future<void> insertRow(Map<String, dynamic> row) async {
    try {
      await Supabase.instance.client
          .from('tactical_alerts')
          .insert({
            for (final column in const [
              'client_id',
              'alert_type',
              'latitude',
              'longitude',
              'location_is_last_known',
              'tapped_at',
            ])
              column: row[column],
          })
          .timeout(const Duration(seconds: 10));
    } on PostgrestException catch (error) {
      final code = error.code ?? '';
      // This tap was already saved by an earlier try.
      if (code == '23505') return;
      if (isPermanentError(code)) throw TacticalAlertException(error.message);
      rethrow;
    }
  }

  /// 42501 = not an approved responder, P0001 = no station on the account,
  /// 42P01 / 42703 / PGRST2xx = the migration was not run,
  /// 22xxx / 23xxx = invalid data.
  static bool isPermanentError(String code) =>
      const {'42501', 'P0001', '42P01', '42703'}.contains(code) ||
      code.startsWith('PGRST2') ||
      code.startsWith('22') ||
      code.startsWith('23');

  static ResidentLocation? _lastFix;

  /// How old a remembered GPS point may be and still be sent.
  static const Duration lastFixMaxAge = Duration(minutes: 30);

  /// Uses [read] to get the current point. When it is slow or fails, the last
  /// point this app read is sent instead, marked "last known". This matters on
  /// Chrome, which has no phone-style "last known position".
  static Future<ResidentLocation?> readWithFallback(
    Future<ResidentLocation?> Function() read, {
    Duration timeout = const Duration(seconds: 8),
    DateTime? now,
  }) async {
    try {
      final location = await read().timeout(timeout);
      if (location != null) return _lastFix = location;
    } catch (_) {
      // Use the remembered point below.
    }

    final last = _lastFix;
    if (last == null) return null;
    final age = (now ?? DateTime.now()).difference(last.capturedAt);
    return age <= lastFixMaxAge ? last.asLastKnown() : null;
  }

  /// Current GPS point. After 8 seconds the remembered or the phone's last
  /// known point is used, so the responder does not wait in the rain.
  static Future<ResidentLocation?> _readGps() async {
    final location = await readWithFallback(
      () async => (await LocationService().getCurrentLocation()).location,
    );
    if (location != null) return location;

    // Not supported on Chrome: send() then sends the alert without GPS.
    final position = await Geolocator.getLastKnownPosition();
    if (position == null) return null;
    return ResidentLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy,
      capturedAt: position.timestamp,
      isLastKnown: true,
    );
  }
}
