// ResQFlood | First Responder | Home
// RQF-366: Live Alerts. Joins three Supabase Realtime sources into one list,
// newest first:
//  * public.case_updates  (resident quick updates)
//  * public.blocked_roads (verified road closures)
//  * public.panic_alerts  (station panic alerts, RQF-361)
//
// What a responder sees is decided by the database policies (RLS), not by
// this file. If one source fails, the other two keep working. The feed shows
// an error only when all three fail.
import 'dart:async';
 
import 'package:supabase_flutter/supabase_flutter.dart';
 
import '../models/live_alert.dart';
import '../models/panic_alert.dart';
import 'panic_alert_service.dart';
 
typedef LiveRowStream = Stream<List<Map<String, dynamic>>>;
 
class LiveAlertsService {
  LiveAlertsService({
    LiveRowStream? caseUpdates,
    LiveRowStream? roadReports,
    Stream<List<PanicAlert>>? panicAlerts,
    DateTime Function()? now,
    this.maxAge = const Duration(hours: 24),
    this.maxItems = 30,
  }) : _caseUpdates = caseUpdates ?? _supabaseRows('case_updates'),
       _roadReports = roadReports ?? _supabaseRows('blocked_roads'),
       _panicAlerts =
           panicAlerts ?? PanicAlertService.instance.watchStationAlerts(),
       _now = now ?? DateTime.now;
 
  /// Resident updates and road closures older than this are not shown.
  /// Panic alerts are never hidden by age.
  final Duration maxAge;
 
  /// The feed never holds more than this many items.
  final int maxItems;
 
  final LiveRowStream _caseUpdates;
  final LiveRowStream _roadReports;
  final Stream<List<PanicAlert>> _panicAlerts;
  final DateTime Function() _now;
 
  /// Returns an empty stream when Supabase is not started (for example in
  /// widget tests), so the feed never crashes because of this feature.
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
 
  static const String _updates = 'updates';
  static const String _roads = 'roads';
  static const String _panics = 'panics';
 
  /// Call once per listener. The first list is sent only after all three
  /// sources have answered (or failed), so old alerts are not reported as new.
  Stream<List<LiveAlert>> watch() {
    late StreamController<List<LiveAlert>> controller;
    final subscriptions = <StreamSubscription<dynamic>>[];
    final reported = <String>{};
    final failed = <String>{};
    var updates = <LiveAlert>[];
    var roads = <LiveAlert>[];
    var panics = <LiveAlert>[];
 
    void emit() {
      if (reported.length < 3 || controller.isClosed) return;
      final cutoff = _now().toUtc().subtract(maxAge);
      final others = <LiveAlert>[
        ...updates.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
        ...roads.where((a) => a.timestamp.toUtc().isAfter(cutoff)),
      ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final room = maxItems > panics.length ? maxItems - panics.length : 0;
      final merged = <LiveAlert>[...panics, ...others.take(room)]
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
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
 