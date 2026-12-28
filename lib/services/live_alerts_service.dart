// ResQFlood | First Responder | Home
// RQF-366: Live Alerts. Joins three Supabase Realtime sources into one list:
//  * public.case_updates  (resident quick updates)
//  * public.blocked_roads (verified road closures + RQF-388 hazards)
//  * public.panic_alerts  (station panic alerts)
// RQF-388: also merges offline-queued road/hazard reports from
// OfflineQueueService so responders see them while offline.
// RQF-431: also merges public.urgent_needs (flagged by shelter managers).

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/live_alert.dart';
import '../models/offline_item.dart';
import '../models/panic_alert.dart';
import 'offline_queue_service.dart';
import 'panic_alert_service.dart';

typedef LiveRowStream = Stream<List<Map<String, dynamic>>>;

class LiveAlertsService {
  LiveAlertsService({
    LiveRowStream? caseUpdates,
    LiveRowStream? roadReports,
    LiveRowStream? urgentNeeds,
    Stream<List<PanicAlert>>? panicAlerts,
    Stream<List<OfflineItem>>? queuedItems,
    DateTime Function()? now,
    this.maxAge = const Duration(hours: 24),
    this.maxItems = 30,
  }) : _caseUpdates = caseUpdates ?? _supabaseRows('case_updates'),
        _roadReports = roadReports ?? _supabaseRows('blocked_roads'),
        _urgentNeeds = urgentNeeds ?? _supabaseRows('urgent_needs'),
        _panicAlerts =
            panicAlerts ?? PanicAlertService.instance.watchStationAlerts(),
        _queuedItems = queuedItems ?? _offlineQueueStream(),
        _now = now ?? DateTime.now;

  final Duration maxAge;
  final int maxItems;

  final LiveRowStream _caseUpdates;
  final LiveRowStream _roadReports;
  final LiveRowStream _urgentNeeds;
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

    void emit() {
      if (reported.length < 3 || controller.isClosed) return;
      final cutoff = _now().toUtc().subtract(maxAge);
      final others = <LiveAlert>[
        ...updates.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
        ...roads.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
        ...needs.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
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