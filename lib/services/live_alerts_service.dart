import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/live_alert.dart';
import 'panic_alert_service.dart';

class LiveAlertsService {
  final _controller = StreamController<List<LiveAlert>>.broadcast();
  final List<LiveAlert> _alerts = [];
  final List<StreamSubscription> _subscriptions = [];

  Stream<List<LiveAlert>> get alertsStream => _controller.stream;

  void startListening() {
    // 1. Listen to new Cases (Medical, Water, Moved)
    _subscriptions.add(
        Supabase.instance.client
            .from('cases')
            .stream(primaryKey: ['id'])
            .order('created_at', ascending: false)
            .limit(10)
            .listen((data) {
          for (var row in data) {
            final caseId = row['id'];
            if (_alerts.any((a) => a.id == caseId)) continue;

            final title = row['title'] ?? '';
            AlertType type = AlertType.medicalNeed;

            if (title.toLowerCase().contains('water')) type = AlertType.waterRising;
            if (title.toLowerCase().contains('moved')) type = AlertType.weHaveMoved;

            _alerts.add(LiveAlert(
              id: caseId,
              type: type,
              title: title,
              message: 'Case ${row['case_ref']} · Priority ${row['priority']}',
              timestamp: DateTime.parse(row['created_at']),
              caseId: caseId,
            ));
          }
          _sortAndEmit();
        })
    );

    // 2. Listen to Blocked Roads
    _subscriptions.add(
        Supabase.instance.client
            .from('blocked_roads')
            .stream(primaryKey: ['id'])
            .order('created_at', ascending: false)
            .limit(5)
            .listen((data) {
          for (var row in data) {
            final roadId = row['id'];
            if (_alerts.any((a) => a.id == roadId)) continue;

            _alerts.add(LiveAlert(
              id: roadId,
              type: AlertType.roadClosure,
              title: 'Road Blocked',
              message: row['road_name'] ?? 'Unknown Road',
              timestamp: DateTime.parse(row['created_at']),
            ));
          }
          _sortAndEmit();
        })
    );

    // 3. Listen to real Panic Alerts (Restored from teammate's service)
    _subscriptions.add(
        PanicAlertService.instance.watchStationAlerts().listen((panicAlerts) {
          for (var panic in panicAlerts) {
            if (_alerts.any((a) => a.id == panic.id)) continue;

            _alerts.add(LiveAlert(
              id: panic.id,
              type: AlertType.panic,
              title: 'PANIC ALERT',
              message: '${panic.displayName} needs backup',
              timestamp: panic.triggeredAt,
              caseId: null,
            ));
          }
          _sortAndEmit();
        })
    );
  }

  void _sortAndEmit() {
    _alerts.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    if (!_controller.isClosed) {
      _controller.add(List.from(_alerts));
    }
  }

  void dispose() {
    for (var sub in _subscriptions) {
      sub.cancel();
    }
    _controller.close();
  }
}