// ResQFlood | First Responder | Testing
//
// RQF-447: PPS drop-off before Completed, optional household QR scan and the
// notice on the Shelter Manager's Home tab.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/home/widgets/mission_status_buttons.dart';
import 'package:resqflood_app/features/responder/maps/widgets/nearby_shelters_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/qr_scanner_view.dart';
import 'package:resqflood_app/features/shelter/home/widgets/responder_arrivals_card.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/mission_service.dart';

import 'mission_status_order_test.dart' show FakeMissionBackend;

final _pps = Shelter(
  id: 'pps-1',
  name: 'Dewan Seri Muda',
  address: 'Seksyen 25',
  latitude: 3.07,
  longitude: 101.5,
  capacity: 100,
  currentOccupancy: 75,
  status: 'open',
  distance: 800,
);

const _dropoff = PpsDropoff(
  shelterId: 'pps-1',
  shelterName: 'Dewan Seri Muda',
  householdCode: 'HH-8402',
);

PpsDropoffResult _saved(PpsDropoff dropoff) => PpsDropoffResult(
  shelterName: dropoff.shelterName,
  result: dropoff.householdCode == null ? 'not_scanned' : 'checked_in',
  managerNotified: true,
  householdCode: dropoff.householdCode,
  peopleCount: 4,
);

void main() {
  const id = FakeMissionBackend.requestId;
  tearDown(ChosenPps.clear);

  group('RQF-447 MissionService', () {
    test('saves the drop-off before the mission is Completed', () async {
      final backend = FakeMissionBackend(status: 'transporting');
      final service = MissionService(
        backend: backend,
        recordDropoff: (missionId, dropoff) async {
          expect(missionId, id);
          expect(backend.status, 'transporting');
          return _saved(dropoff);
        },
      );

      final update = await service.updateStatus(
        requestId: id,
        step: MissionStep.completed,
        dropoff: _dropoff,
      );

      expect(backend.status, 'rescued');
      expect(update.dropoff?.result, 'checked_in');
    });

    test('a refused drop-off keeps the mission open', () async {
      final backend = FakeMissionBackend(status: 'transporting');
      final service = MissionService(
        backend: backend,
        recordDropoff: (_, _) async =>
            throw const PpsDropoffException('No household was found'),
      );

      await expectLater(
        service.updateStatus(
          requestId: id,
          step: MissionStep.completed,
          dropoff: _dropoff,
        ),
        throwsA(isA<PpsDropoffException>()),
      );
      expect(backend.status, 'transporting');
      expect(backend.caseUpdates, isEmpty);
    });

    test('the order rule is checked before the drop-off', () async {
      var calls = 0;
      final service = MissionService(
        backend: FakeMissionBackend(status: 'on_scene'),
        recordDropoff: (_, dropoff) async {
          calls++;
          return _saved(dropoff);
        },
      );

      await expectLater(
        service.updateStatus(
          requestId: id,
          step: MissionStep.completed,
          dropoff: _dropoff,
        ),
        throwsA(isA<MissionStatusOrderException>()),
      );
      expect(calls, 0);
    });

    test('tells the responder when nobody was notified or checked in', () {
      final result = PpsDropoffResult.fromJson(const {
        'shelter_name': 'PPS A',
        'result': 'shelter_full',
        'people_count': 8,
        'household_code': 'HH-8402',
        'manager_notified': false,
      });
      expect(result.message, contains('not checked in: the PPS is full'));
      expect(result.message, contains('Tell the PPS yourself'));
    });
  });

  group('RQF-447 Completed dialog', () {
    Future<(FakeMissionBackend, List<PpsDropoff>)> open(
      WidgetTester tester, {
      Object? error,
    }) async {
      final backend = FakeMissionBackend(status: 'transporting');
      final sent = <PpsDropoff>[];
      final broadcast = LocationBroadcastService(upsertWriter: (_) async {});
      addTearDown(broadcast.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MissionStatusButtons(
                broadcastService: broadcast,
                requestId: id,
                requestStatus: 'transporting',
                loadShelters: () async => [_pps],
                queueOffline: (_, _) async => throw StateError('no queue'),
                missionService: MissionService(
                  backend: backend,
                  recordDropoff: (_, dropoff) async {
                    if (error != null) throw error;
                    sent.add(dropoff);
                    return _saved(dropoff);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      return (backend, sent);
    }

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('mission_complete_confirm')));
      await tester.pumpAndSettle();
    }

    testWidgets('select a PPS, scan the household and confirm', (tester) async {
      final (backend, sent) = await open(tester);

      // Scanning needs a PPS first.
      expect(find.byKey(const Key('dropoff_scan_household')), findsNothing);
      await tester.tap(find.byKey(const Key('dropoff_select_pps')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dewan Seri Muda'));
      await tester.pumpAndSettle();
      expect(find.text('Drop-off PPS: Dewan Seri Muda'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dropoff_scan_household')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final scanner = tester.widget<QrScannerView>(find.byType(QrScannerView));
      // Two quick reads of the same QR must close only the camera page.
      unawaited(scanner.onScanned('HH-8402'));
      unawaited(scanner.onScanned('HH-8402'));
      await tester.pumpAndSettle();
      expect(find.text('HH-8402'), findsOneWidget);

      await confirm(tester);
      expect(sent.single.shelterId, 'pps-1');
      expect(sent.single.householdCode, 'HH-8402');
      expect(backend.status, 'rescued');
      expect(
        find.textContaining('HH-8402 is checked in (4 people)'),
        findsOneWidget,
      );
    });

    testWidgets('starts with the PPS chosen on the map; the scan is optional', (
      tester,
    ) async {
      ChosenPps.choose(_pps);
      final (backend, sent) = await open(tester);
      await confirm(tester);

      expect(sent.single.shelterId, 'pps-1');
      expect(sent.single.householdCode, isNull);
      expect(backend.status, 'rescued');
    });

    testWidgets('can complete without a PPS', (tester) async {
      final (backend, sent) = await open(tester);
      expect(find.textContaining('will not be notified'), findsOneWidget);
      await confirm(tester);

      expect(sent, isEmpty);
      expect(backend.status, 'rescued');
    });

    testWidgets('Cancel changes nothing', (tester) async {
      ChosenPps.choose(_pps);
      final (backend, sent) = await open(tester);
      await tester.tap(find.byKey(const Key('mission_complete_cancel')));
      await tester.pumpAndSettle();

      expect(sent, isEmpty);
      expect(backend.status, 'transporting');
    });

    testWidgets('shows why the server refused and keeps the PPS', (
      tester,
    ) async {
      ChosenPps.choose(_pps);
      final (backend, _) = await open(
        tester,
        error: const PpsDropoffException('No household was found for HH-1'),
      );
      await confirm(tester);

      expect(
        find.textContaining('The mission is not completed yet'),
        findsOneWidget,
      );
      expect(backend.status, 'transporting');
      expect(ChosenPps.current.value, _pps);
    });
  });

  group('RQF-447 Shelter Manager notice', () {
    final now = DateTime.utc(2026, 12, 29, 10);
    Map<String, dynamic> row(String rowId, String result, {int minutes = 5}) =>
        {
          'id': rowId,
          'household_code': result == 'not_scanned' ? null : 'HH-8402',
          'people_count': 4,
          'check_in_result': result,
          'arrived_at': now
              .subtract(Duration(minutes: minutes))
              .toIso8601String(),
        };

    testWidgets('shows drop-offs and a message only for new ones', (
      tester,
    ) async {
      final rows = StreamController<List<Map<String, dynamic>>>();
      addTearDown(rows.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                ResponderArrivalsCard(arrivals: rows.stream, clock: () => now),
              ],
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('responder_arrivals_card')), findsNothing);

      final first = row('a', 'not_scanned');
      final old = row('old', 'checked_in', minutes: 60 * 25);
      rows.add([first, old]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Please check them in'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      rows.add([row('b', 'checked_in', minutes: 1), first]);
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(2));
      expect(
        find.textContaining('Responder drop-off: HH-8402, 4 people'),
        findsOneWidget,
      );
    });
  });
}
