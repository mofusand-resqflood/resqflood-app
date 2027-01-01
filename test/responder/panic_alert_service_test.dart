// RQF-361: panic alert service (send, offline queue, reconnect, cancel)
// and the press-and-hold panic button.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/widgets/live_alerts_feed.dart';
import 'package:resqflood_app/features/responder/shell/panic_button.dart';
import 'package:resqflood_app/models/panic_alert.dart';
import 'package:resqflood_app/services/location_service.dart';
import 'package:resqflood_app/services/panic_alert_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeRemote implements PanicAlertRemote {
  FakeRemote({this.userId = 'member-1'});

  String? userId;
  bool online = true;
  String? refuseWith;
  final List<Map<String, dynamic>> inserted = [];
  final List<String> cancelled = [];
  final StreamController<List<PanicAlert>> feed =
      StreamController<List<PanicAlert>>.broadcast();

  @override
  String? get currentUserId => userId;

  @override
  Future<void> insert(Map<String, dynamic> row) async {
    if (!online) throw const PanicAlertNetworkException('offline');
    if (refuseWith != null) throw PanicAlertException(refuseWith!);
    if (inserted.any((r) => r['client_id'] == row['client_id'])) return;
    inserted.add(row);
  }

  @override
  Future<void> cancel(String clientId, DateTime cancelledAt) async {
    if (!online) throw const PanicAlertNetworkException('offline');
    cancelled.add(clientId);
  }

  @override
  Stream<List<PanicAlert>> watchStationAlerts() => feed.stream;
}

void main() {
  late FakeRemote remote;
  late StreamController<bool> connection;
  late PanicAlertService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    remote = FakeRemote();
    connection = StreamController<bool>.broadcast();
    service = PanicAlertService(
      remote: remote,
      isOnline: () async => remote.online,
      connectionChanges: connection.stream,
      retryInterval: const Duration(hours: 1),
    );
  });

  tearDown(() async {
    await service.dispose();
    await connection.close();
  });

  group('RQF-361 PanicAlertService', () {
    test('online: inserts GPS and client id, alert becomes active', () async {
      final outcome = await service.send(
        latitude: 3.0738,
        longitude: 101.5183,
        accuracyMeters: 12,
      );

      expect(outcome, PanicSendOutcome.sent);
      expect(remote.inserted, hasLength(1));
      final row = remote.inserted.single;
      expect(row['latitude'], 3.0738);
      expect(row['longitude'], 101.5183);
      expect(row['accuracy_m'], 12);
      expect(row['client_id'], isA<String>());
      // Station and member details come from the database trigger.
      expect(row.containsKey('station_id'), isFalse);
      expect(row.containsKey('created_by'), isFalse);
      expect(service.activeAlert.value?.sent, isTrue);
      expect(service.pendingCount.value, 0);
    });

    test('offline: alert is queued, then sent once on reconnect', () async {
      remote.online = false;
      final outcome = await service.send(latitude: 3.1, longitude: 101.6);

      expect(outcome, PanicSendOutcome.queued);
      expect(remote.inserted, isEmpty);
      expect(service.pendingCount.value, 1);
      expect(service.activeAlert.value?.sent, isFalse);

      remote.online = true;
      await service.start();
      connection.add(true);
      await service.flush();

      expect(remote.inserted, hasLength(1));
      expect(service.pendingCount.value, 0);
      expect(service.activeAlert.value?.sent, isTrue);

      // A second flush never sends a duplicate.
      await service.flush();
      expect(remote.inserted, hasLength(1));
    });

    test('cancel before sending: queued alert is never sent', () async {
      remote.online = false;
      await service.send(latitude: 3.1, longitude: 101.6);
      final clientId = service.activeAlert.value!.clientId;

      final outcome = await service.cancel(clientId);
      expect(outcome, PanicCancelOutcome.cancelled);

      remote.online = true;
      await service.flush();
      expect(remote.inserted, isEmpty);
      expect(remote.cancelled, isEmpty);
      expect(service.activeAlert.value, isNull);
    });

    test(
      'cancel after sending: status update sent (queued if offline)',
      () async {
        await service.send(latitude: 3.1, longitude: 101.6);
        final clientId = service.activeAlert.value!.clientId;

        remote.online = false;
        expect(await service.cancel(clientId), PanicCancelOutcome.queued);
        expect(service.activeAlert.value, isNull);
        expect(service.pendingCount.value, 1);

        remote.online = true;
        await service.flush();
        expect(remote.cancelled, [clientId]);
        expect(await service.queuedAlerts(), isEmpty);
      },
    );

    test('server refusal is not queued and is reported', () async {
      remote.refuseWith = 'No station assigned to this account';
      await expectLater(
        service.send(latitude: 3.1, longitude: 101.6),
        throwsA(isA<PanicAlertException>()),
      );
      expect(await service.queuedAlerts(), isEmpty);
    });

    test('no GPS: alert is still sent without a location', () async {
      await service.send();
      expect(remote.inserted.single['latitude'], isNull);
      expect(remote.inserted.single['longitude'], isNull);
    });

    test('another member keeps their queued alert on a shared phone', () async {
      remote.online = false;
      await service.send(latitude: 3.1, longitude: 101.6);

      remote
        ..userId = 'member-2'
        ..online = true;
      await service.flush();
      expect(remote.inserted, isEmpty);

      remote.userId = 'member-1';
      await service.flush();
      expect(remote.inserted, hasLength(1));
    });
  });

  group('RQF-361 PanicButton', () {
    Future<void> pumpButton(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                PanicButton(
                  service: service,
                  locationReader: () async => LocationResult(
                    location: ResidentLocation(
                      latitude: 3.0738,
                      longitude: 101.5183,
                      accuracyMeters: 10,
                      capturedAt: DateTime.utc(2026, 12, 9),
                      isLastKnown: false,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('short press does not send', (tester) async {
      await pumpButton(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('panic_button'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await gesture.up();
      await tester.pump();

      expect(find.byKey(const Key('panic_confirm_dialog')), findsNothing);
      expect(remote.inserted, isEmpty);
    });

    testWidgets('hold 2 s, confirm, sends; then shows Cancel', (tester) async {
      await pumpButton(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('panic_button'))),
      );
      await tester.pump(); // first frame starts the 2 s hold timer
      await tester.pump(const Duration(milliseconds: 2100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('panic_confirm_dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('panic_confirm_yes')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(remote.inserted, hasLength(1));
      expect(remote.inserted.single['latitude'], 3.0738);
      expect(find.byKey(const Key('panic_cancel_button')), findsOneWidget);
    });
  });

  group('RQF-361 LiveAlertsFeed', () {
    testWidgets('shows station alerts and hides when empty', (tester) async {
      final alerts = StreamController<List<PanicAlert>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                LiveAlertsFeed(
                  service: service,
                  alerts: alerts.stream,
                  currentUserId: 'member-1',
                ),
              ],
            ),
          ),
        ),
      );

      alerts.add([
        PanicAlert(
          id: 'a1',
          clientId: 'c1',
          createdBy: 'member-2',
          memberName: 'Lead Ravi',
          memberCode: 'LEAD-001',
          latitude: 3.0738,
          longitude: 101.5183,
          status: PanicAlertStatus.open,
          triggeredAt: DateTime.now().toUtc(),
        ),
      ]);
      await tester.pump();
      expect(
        find.textContaining('Lead Ravi (LEAD-001) needs backup'),
        findsOneWidget,
      );
      expect(find.text('Cancel alert'), findsNothing);

      alerts.add(const []);
      await tester.pump();
      expect(find.byKey(const Key('live_alerts_feed')), findsNothing);
      await alerts.close();
    });
  });
}
