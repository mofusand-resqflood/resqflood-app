// RQF-445: post-flood recovery report, online and offline.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/reports/recovery_reports_view.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/i_am_safe_sheet.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/post_flood_report_sheet.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/connectivity_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/recovery_report_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Connectivity implements ConnectivityService {
  bool connected = false;

  @override
  Future<bool> checkConnection() async => connected;

  @override
  Stream<bool> get connectionStream => const Stream.empty();
}

class _Reports extends RecoveryReportService {
  @override
  Future<List<RecoveryReport>> latest({int limit = 100}) async => [
    RecoveryReport(
      reportedAt: DateTime(2027, 1, 2, 10),
      electricityOk: false,
      cleanWaterOk: true,
      roadAccessOk: true,
      structuralDamage: true,
      notes: 'Roof leak',
      latitude: 3.1,
      longitude: 101.6,
    ),
  ];
}

Future<void> _openSafeSheet(
  WidgetTester tester, {
  required bool closes,
  required void Function() onForm,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => IAmSafeSheet(
                onSafeAtHome: () async => closes,
                onArrivedAtPps: () async => closes,
                onClosed: (_) async => onForm(),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Confirm I am safe at home'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Yes, I am safe'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('queue', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await LocalDatabase.instance.setTestDatabase(db);
    });

    tearDown(() async => LocalDatabase.instance.closeForTesting());

    test('a report waits while offline and is sent when online', () async {
      final sent = <OfflineItem>[];
      final connectivity = _Connectivity();
      final sync = SyncService.forTesting(
        connectivityService: connectivity,
        queueService: OfflineQueueService.instance,
        itemHandler: (item) async => sent.add(item),
        currentUserId: () => 'resident-1',
      );

      await OfflineQueueService.instance.queueRecoveryReport(
        clientId: 'report-1',
        requestId: 'case-1',
        electricityOk: false,
        cleanWaterOk: true,
        roadAccessOk: true,
        structuralDamage: true,
        photoBase64: 'aGVsbG8=',
        latitude: 3.1,
        longitude: 101.6,
      );

      await sync.syncPendingItems();
      expect(sent, isEmpty);
      expect(
        await OfflineQueueService.instance.pendingRecoveryReports(),
        hasLength(1),
      );

      connectivity.connected = true;
      await sync.syncPendingItems();

      expect(sent.single.decodedPayload['request_id'], 'case-1');
      expect(sent.single.decodedPayload['photo_base64'], 'aGVsbG8=');
      expect(
        await OfflineQueueService.instance.pendingRecoveryReports(),
        isEmpty,
      );
    });
  });

  testWidgets('the form opens after the request is closed', (tester) async {
    var opened = false;
    await _openSafeSheet(tester, closes: true, onForm: () => opened = true);
    expect(opened, isTrue);
  });

  testWidgets('no form when closing the request failed', (tester) async {
    var opened = false;
    await _openSafeSheet(tester, closes: false, onForm: () => opened = true);
    expect(opened, isFalse);
  });

  testWidgets('submitting sends the ticked answers', (tester) async {
    Map<String, dynamic>? sent;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostFloodReportSheet(
            requestId: 'case-1',
            onSubmit: (payload) async {
              sent = payload;
              return false;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Electricity is available'));
    await tester.ensureVisible(find.text('Submit report'));
    await tester.tap(find.text('Submit report'));
    await tester.pump();

    expect(sent!['electricity_ok'], isTrue);
    expect(sent!['clean_water_ok'], isFalse);
    expect(sent!['request_id'], 'case-1');
  });

  testWidgets('coordinators see the reports', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RecoveryReportsView(service: _Reports())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('No electricity: 1.'), findsOneWidget);
    expect(find.text('Notes: Roof leak'), findsOneWidget);
    expect(find.text('GPS: 3.10000, 101.60000'), findsOneWidget);
  });

  test('photo type follows the file contents', () {
    expect(
      RecoveryReportService.imageType(Uint8List.fromList([0x89, 0x50, 0, 0])),
      'image/png',
    );
    expect(
      RecoveryReportService.imageType(Uint8List.fromList([0xFF, 0xD8, 0, 0])),
      'image/jpeg',
    );
  });
}
