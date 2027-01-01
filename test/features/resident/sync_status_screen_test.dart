import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/offline/sync_status_screen.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/sos_request.dart';

const _me = 'resident-me';
const _other = 'resident-other';

OfflineItem _item(
  int id,
  String type,
  OfflineItemStatus status, {
  String owner = _me,
  Map<String, dynamic> extra = const {},
  String? lastError,
}) {
  final payload = type == 'sos'
      ? {'version': 2, 'actor_id': owner, ...extra}
      : {'_rqf_owner_id': owner, ...extra};
  return OfflineItem(
    id: id,
    clientId: 'c$id',
    requestType: type,
    payload: jsonEncode(payload),
    status: status,
    createdAt: DateTime(2026, 12, 17, 9, id),
    lastError: lastError,
  );
}

SosRequest _acknowledged(String id, String type) => SosRequest(
  id: id,
  residentId: _me,
  emergencyType: type,
  description: 'Water at the door',
  location: 'Taman Sri Muda',
  peopleAffected: 3,
  medicalEmergency: false,
  createdAt: DateTime(2026, 12, 17, 8, 30),
  status: 'acknowledged',
);

Future<void> _pump(
  WidgetTester tester, {
  List<OfflineItem> items = const [],
  List<SosRequest> acknowledged = const [],
  Future<void> Function()? syncRunner,
  Future<List<SosRequest>> Function(String)? acknowledgedLoader,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: SyncStatusScreen(
        residentId: _me,
        itemsLoader: () async => items,
        itemsStream: const Stream.empty(),
        acknowledgedLoader: acknowledgedLoader ?? (_) async => acknowledged,
        syncRunner: syncRunner ?? () async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('RQF-330 sync status screen', () {
    testWidgets('lists several queued items under Waiting to Send', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [
          _item(
            1,
            'sos',
            OfflineItemStatus.pending,
            extra: {'description': 'Roof rescue needed'},
          ),
          _item(
            2,
            'update',
            OfflineItemStatus.pending,
            extra: {'note': 'Water rising'},
          ),
          _item(
            3,
            'road_report',
            OfflineItemStatus.failed,
            extra: {'road_name': 'Jalan Kebun'},
            lastError: 'No connection',
          ),
          _item(
            4,
            'sos',
            OfflineItemStatus.syncing,
            extra: {'description': 'Medical help'},
          ),
        ],
      );

      expect(find.text('Waiting to Send'), findsOneWidget);
      expect(find.text('4 item(s) waiting to send'), findsOneWidget);
      expect(find.text('Emergency request'), findsNWidgets(2));
      expect(find.text('Quick update'), findsOneWidget);
      expect(find.text('Road report'), findsOneWidget);
      expect(find.text('Roof rescue needed'), findsOneWidget);
      expect(find.text('Waiting'), findsNWidgets(2));
      expect(find.text('Retry needed'), findsOneWidget);
      expect(find.text('Sending'), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
    });

    testWidgets('hides sent items and other residents\' items', (tester) async {
      await _pump(
        tester,
        items: [
          _item(1, 'sos', OfflineItemStatus.pending),
          _item(2, 'sos', OfflineItemStatus.synced),
          _item(3, 'sos', OfflineItemStatus.pending, owner: _other),
        ],
      );

      expect(find.text('1 item(s) waiting to send'), findsOneWidget);
      expect(find.text('Emergency request'), findsOneWidget);
    });

    testWidgets('lists acknowledged requests', (tester) async {
      await _pump(
        tester,
        acknowledged: [
          _acknowledged('r1', 'Flood'),
          _acknowledged('r2', 'Trapped'),
        ],
      );

      expect(find.text('Acknowledged'), findsOneWidget);
      expect(find.text('Flood'), findsOneWidget);
      expect(find.text('Trapped'), findsOneWidget);
      expect(find.text('Request acknowledged'), findsNWidgets(2));
    });

    testWidgets('empty lists say so', (tester) async {
      await _pump(tester);

      expect(find.text('All caught up'), findsOneWidget);
      expect(find.text('No acknowledged requests yet.'), findsOneWidget);
      expect(find.text('Nothing is waiting to send.'), findsOneWidget);
    });

    testWidgets('Sync Now runs the sync and confirms', (tester) async {
      var calls = 0;
      await _pump(
        tester,
        items: [_item(1, 'sos', OfflineItemStatus.pending)],
        syncRunner: () async => calls++,
      );

      await tester.tap(find.text('Sync Now'));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(find.text('Sync check completed.'), findsOneWidget);
    });

    testWidgets('Sync Now is disabled while syncing', (tester) async {
      final done = Completer<void>();
      await _pump(
        tester,
        items: [_item(1, 'sos', OfflineItemStatus.pending)],
        syncRunner: () => done.future,
      );

      await tester.tap(find.text('Sync Now'));
      await tester.pump();

      expect(find.text('Syncing...'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);

      done.complete();
      await tester.pumpAndSettle();
      expect(find.text('Sync Now'), findsOneWidget);
    });

    testWidgets('a failed sync shows a clear message', (tester) async {
      await _pump(tester, syncRunner: () async => throw StateError('offline'));

      await tester.tap(find.text('Sync Now'));
      await tester.pumpAndSettle();

      expect(
        find.text('Sync could not be completed. Please try again.'),
        findsOneWidget,
      );
    });

    testWidgets('acknowledged load failure does not hide the queue', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [_item(1, 'sos', OfflineItemStatus.pending)],
        acknowledgedLoader: (_) async => throw StateError('offline'),
      );

      expect(
        find.text(
          'Acknowledged requests could not be loaded. Pull down to retry.',
        ),
        findsOneWidget,
      );
      expect(find.text('1 item(s) waiting to send'), findsOneWidget);
    });
  });
}
