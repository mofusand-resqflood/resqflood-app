// RQF-388: hazard pins saved offline show in the live alerts feed as hazard
// alerts (not panic alerts) and carry the hazard type and severity.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/live_alert.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/panic_alert.dart';
import 'package:resqflood_app/services/live_alerts_service.dart';

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('RQF-388 offline hazard alerts', () {
    late StreamController<List<Map<String, dynamic>>> updates;
    late StreamController<List<Map<String, dynamic>>> roads;
    late StreamController<List<PanicAlert>> panics;

    setUp(() {
      updates = StreamController<List<Map<String, dynamic>>>();
      roads = StreamController<List<Map<String, dynamic>>>();
      panics = StreamController<List<PanicAlert>>();
    });

    tearDown(() async {
      await updates.close();
      await roads.close();
      await panics.close();
    });

    Future<List<LiveAlert>> firstFeed(List<OfflineItem> queued) async {
      final service = LiveAlertsService(
        caseUpdates: updates.stream,
        roadReports: roads.stream,
        panicAlerts: panics.stream,
        queuedItems: Stream<List<OfflineItem>>.value(queued),
        now: () => DateTime.utc(2026, 12, 24, 8),
      );
      final seen = <List<LiveAlert>>[];
      final sub = service.watch().listen(seen.add);
      updates.add(const []);
      roads.add(const []);
      panics.add(const []);
      await _settle();
      await sub.cancel();
      return seen.isEmpty ? <LiveAlert>[] : seen.last;
    }

    test(
      'a hazard saved offline is a hazard alert, not a panic alert',
      () async {
        final feed = await firstFeed([
          OfflineItem(
            id: 1,
            clientId: 'c1',
            type: OfflineItemType.roadReport,
            payload: {
              'road_name': 'Jalan Kebun',
              'note': 'Wire on the road',
              'latitude': 3.1,
              'longitude': 101.6,
              'hazard_type': 'live_wire',
              'severity': 'critical',
            },
            createdAt: DateTime.utc(2026, 12, 24, 7, 55),
          ),
        ]);

        expect(feed, hasLength(1));
        final alert = feed.single;
        expect(alert.type, LiveAlertType.roadClosure);
        expect(alert.panic, isNull);
        expect(alert.isHazard, isTrue);
        expect(alert.hazardType, 'live_wire');
        expect(alert.severity, 'CRITICAL');
        expect(alert.title, contains('LIVE WIRE'));
        expect(alert.message, contains('Wire on the road'));
      },
    );

    test('a plain road report saved offline is not a hazard', () async {
      final feed = await firstFeed([
        OfflineItem(
          id: 2,
          clientId: 'c2',
          type: OfflineItemType.roadReport,
          payload: {'road_name': 'Jalan Padi', 'note': ''},
          createdAt: DateTime.utc(2026, 12, 24, 7, 50),
        ),
      ]);

      expect(feed, hasLength(1));
      expect(feed.single.isHazard, isFalse);
      expect(feed.single.type, LiveAlertType.roadClosure);
    });

    test('the alert has no personal data fields', () async {
      final feed = await firstFeed([
        OfflineItem(
          id: 3,
          clientId: 'c3',
          type: OfflineItemType.roadReport,
          payload: {
            'road_name': 'Jalan Sungai',
            'hazard_type': 'strong_current',
            'severity': 'high',
            'reporter_id': 'user-secret-id',
          },
          createdAt: DateTime.utc(2026, 12, 24, 7, 40),
        ),
      ]);

      final text = '${feed.single.title} ${feed.single.message}';
      expect(text, isNot(contains('user-secret-id')));
    });
  });
}
