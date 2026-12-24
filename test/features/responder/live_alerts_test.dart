// RQF-366: Live Alerts feed (resident updates, road closures, panic alerts).
import 'dart:async';
 
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/widgets/live_alerts_feed.dart';
import 'package:resqflood_app/models/live_alert.dart';
import 'package:resqflood_app/models/panic_alert.dart';
import 'package:resqflood_app/services/live_alerts_service.dart';
 
Map<String, dynamic> _update(
  String id,
  String label,
  String sentence,
  DateTime at,
) => {
  'id': id,
  'request_id': 'req-$id',
  'note': 'QUICK UPDATE: $label\n$sentence\nTapped at: now\n[ref:$id]',
  'created_at': at.toUtc().toIso8601String(),
};
 
Map<String, dynamic> _road(
  String id,
  String status,
  DateTime at, {
  String name = 'Jalan Kebun',
  String note = '',
}) => {
  'id': id,
  'road_name': name,
  'note': note,
  'status': status,
  'created_at': at.toUtc().toIso8601String(),
  'verified_at': status == 'verified' ? at.toUtc().toIso8601String() : null,
};
 
PanicAlert _panic(String id, DateTime at, {String by = 'member-2'}) {
  return PanicAlert(
    id: id,
    clientId: 'c-$id',
    createdBy: by,
    status: PanicAlertStatus.open,
    triggeredAt: at.toUtc(),
    memberName: 'Lead Ravi',
    memberCode: 'LEAD-001',
    latitude: 3.0738,
    longitude: 101.5183,
  );
}
 
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
 
void main() {
  group('RQF-366 LiveAlert from database rows', () {
    final at = DateTime.utc(2026, 12, 14, 5, 0);
 
    test('maps the four resident quick updates', () {
      final water = LiveAlert.fromCaseUpdate(
        _update('u1', 'Water Rising', 'The water level is rising.', at),
      );
      final injured = LiveAlert.fromCaseUpdate(
        _update('u2', 'Someone Injured', 'Someone is injured.', at),
      );
      final medicine = LiveAlert.fromCaseUpdate(
        _update('u3', 'Need Medicine', 'We need medicine.', at),
      );
      final moved = LiveAlert.fromCaseUpdate(
        _update('u4', 'We Have Moved', 'We have moved.', at),
      );
 
      expect(water?.type, LiveAlertType.waterRising);
      expect(water?.title, 'Water Rising');
      expect(water?.message, 'The water level is rising.');
      expect(water?.requestId, 'req-u1');
      expect(injured?.type, LiveAlertType.medicalNeed);
      expect(injured?.title, 'Medical Need');
      expect(medicine?.type, LiveAlertType.medicalNeed);
      expect(moved?.type, LiveAlertType.weHaveMoved);
      expect(moved?.title, 'We Have Moved');
      expect(moved?.timestamp, at);
    });
 
    test('ignores notes that are not resident quick updates', () {
      expect(
        LiveAlert.fromCaseUpdate({
          'id': 'u5',
          'request_id': 'r',
          'note': 'Status: En Route',
          'created_at': at.toIso8601String(),
        }),
        isNull,
      );
      expect(
        LiveAlert.fromCaseUpdate(
          _update('u6', 'Something Else', 'Unknown label.', at),
        ),
        isNull,
      );
      expect(
        LiveAlert.fromCaseUpdate({
          'id': 'u7',
          'request_id': 'r',
          'note': null,
          'created_at': at.toIso8601String(),
        }),
        isNull,
      );
    });
 
    test('shows only verified road closures', () {
      final verified = LiveAlert.fromBlockedRoad(
        _road('r1', 'verified', at, note: 'Water 60 cm'),
      );
      expect(verified?.type, LiveAlertType.roadClosure);
      expect(verified?.title, 'Road closed');
      expect(verified?.message, 'Jalan Kebun · Water 60 cm');
      expect(LiveAlert.fromBlockedRoad(_road('r2', 'pending', at)), isNull);
    });
 
    test('shows the member name for a panic alert', () {
      final alert = LiveAlert.fromPanic(_panic('p1', at));
      expect(alert.type, LiveAlertType.panic);
      expect(alert.message, 'Lead Ravi needs backup');
      expect(alert.panic?.id, 'p1');
    });
  });
 
  group('RQF-366 LiveAlertsService', () {
    final now = DateTime.utc(2026, 12, 14, 5, 0);
    late StreamController<List<Map<String, dynamic>>> updates;
    late StreamController<List<Map<String, dynamic>>> roads;
    late StreamController<List<PanicAlert>> panics;
    late LiveAlertsService service;
 
    setUp(() {
      updates = StreamController<List<Map<String, dynamic>>>();
      roads = StreamController<List<Map<String, dynamic>>>();
      panics = StreamController<List<PanicAlert>>();
      service = LiveAlertsService(
        caseUpdates: updates.stream,
        roadReports: roads.stream,
        panicAlerts: panics.stream,
        now: () => now,
      );
    });
 
    tearDown(() async {
      await updates.close();
      await roads.close();
      await panics.close();
    });
 
    test('waits for all three sources, then lists newest first', () async {
      final results = <List<LiveAlert>>[];
      final sub = service.watch().listen(results.add);
 
      updates.add([
        _update(
          'u1',
          'Water Rising',
          'Water is rising.',
          now.subtract(const Duration(minutes: 10)),
        ),
      ]);
      roads.add([
        _road('r1', 'verified', now.subtract(const Duration(minutes: 5))),
      ]);
      await _settle();
      expect(results, isEmpty);
 
      panics.add([_panic('p1', now.subtract(const Duration(minutes: 1)))]);
      await _settle();
 
      expect(results, hasLength(1));
      expect(results.single.map((a) => a.id).toList(), [
        'panic:p1',
        'road:r1',
        'update:u1',
      ]);
      await sub.cancel();
    });
 
    test('updates the list when a new resident update arrives', () async {
      final results = <List<LiveAlert>>[];
      final sub = service.watch().listen(results.add);
      updates.add(const []);
      roads.add(const []);
      panics.add(const []);
      await _settle();
      expect(results.last, isEmpty);
 
      updates.add([
        _update('u9', 'We Have Moved', 'We moved.', now),
      ]);
      await _settle();
      expect(results.last.single.type, LiveAlertType.weHaveMoved);
      await sub.cancel();
    });
 
    test('drops updates older than 24 hours but keeps panic alerts', () async {
      final results = <List<LiveAlert>>[];
      final sub = service.watch().listen(results.add);
      final old = now.subtract(const Duration(hours: 30));
      updates.add([_update('u1', 'Water Rising', 'Old.', old)]);
      roads.add([_road('r1', 'verified', old)]);
      panics.add([_panic('p1', old)]);
      await _settle();
 
      expect(results.last.map((a) => a.id).toList(), ['panic:p1']);
      await sub.cancel();
    });
 
    test('one failing source does not hide the other two', () async {
      final results = <List<LiveAlert>>[];
      final errors = <Object>[];
      final sub = service.watch().listen(results.add, onError: errors.add);
      updates.addError(StateError('realtime down'));
      roads.add([_road('r1', 'verified', now)]);
      panics.add(const []);
      await _settle();
 
      expect(errors, isEmpty);
      expect(results.last.single.id, 'road:r1');
      await sub.cancel();
    });
 
    test('reports an error only when all three sources fail', () async {
      final errors = <Object>[];
      final sub = service.watch().listen((_) {}, onError: errors.add);
      updates.addError(StateError('down 1'));
      roads.addError(StateError('down 2'));
      panics.addError(StateError('down 3'));
      await _settle();
 
      expect(errors, hasLength(1));
      await sub.cancel();
    });
  });
 
  group('RQF-366 LiveAlertsFeed', () {
    testWidgets('shows updates, road closures and panic alerts', (tester) async {
      final updates = StreamController<List<Map<String, dynamic>>>();
      final roads = StreamController<List<Map<String, dynamic>>>();
      final panics = StreamController<List<PanicAlert>>();
      addTearDown(() async {
        await updates.close();
        await roads.close();
        await panics.close();
      });
 
      LiveAlert? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                LiveAlertsFeed(
                  alerts: panics.stream,
                  caseUpdates: updates.stream,
                  roadReports: roads.stream,
                  currentUserId: 'me',
                  onOpenCase: (alert) => opened = alert,
                ),
              ],
            ),
          ),
        ),
      );
 
      final now = DateTime.now().toUtc();
      updates.add([
        _update(
          'u1',
          'Water Rising',
          'The water level is rising at our location.',
          now,
        ),
      ]);
      roads.add([
        _road(
          'r1',
          'verified',
          now.subtract(const Duration(minutes: 2)),
          name: 'Jalan Sungai',
        ),
      ]);
      panics.add([_panic('p1', now.subtract(const Duration(minutes: 4)))]);
      await tester.pump();
 
      expect(find.text('Water Rising'), findsOneWidget);
      expect(find.text('Road closed'), findsOneWidget);
      expect(find.textContaining('Jalan Sungai'), findsOneWidget);
      expect(
        find.textContaining('Lead Ravi (LEAD-001) needs backup'),
        findsOneWidget,
      );
 
      await tester.tap(find.byKey(const Key('live_alert_update:u1')));
      expect(opened?.requestId, 'req-u1');
    });
 
    testWidgets('is hidden when there are no alerts', (tester) async {
      final updates = StreamController<List<Map<String, dynamic>>>();
      final roads = StreamController<List<Map<String, dynamic>>>();
      final panics = StreamController<List<PanicAlert>>();
      addTearDown(() async {
        await updates.close();
        await roads.close();
        await panics.close();
      });
 
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                LiveAlertsFeed(
                  alerts: panics.stream,
                  caseUpdates: updates.stream,
                  roadReports: roads.stream,
                  currentUserId: 'me',
                ),
              ],
            ),
          ),
        ),
      );
 
      updates.add(const []);
      roads.add(const []);
      panics.add(const []);
      await tester.pump();
 
      expect(find.byKey(const Key('live_alerts_feed')), findsNothing);
    });
  });
}
 