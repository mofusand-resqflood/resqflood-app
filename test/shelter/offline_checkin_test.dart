// ResQFlood | Shelter Manager | Testing: weak-signal check-in (RQF-437)
//
// The database functions are tested in
// supabase/tests/rqf437_offline_checkin.sql.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/qr_scanner_view.dart';
import 'package:resqflood_app/models/household.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/connectivity_service.dart';
import 'package:resqflood_app/services/household_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/occupancy_service.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _manager = 'manager-1';

class _FakeConnectivity implements ConnectivityService {
  bool connected = false;
  final _controller = StreamController<bool>.broadcast();

  void setConnected(bool value) {
    connected = value;
    _controller.add(value);
  }

  @override
  Future<bool> checkConnection() async => connected;

  @override
  Stream<bool> get connectionStream async* {
    yield connected;
    yield* _controller.stream;
  }
}

/// Follows the rules of the database functions for one shelter.
class _FakeServer {
  int capacity = 100;
  final people = <String, int>{};
  final inside = <String>{};
  final elsewhere = <String>{};
  final manual = <String, int>{};
  final calls = <String>[];

  /// The next change is saved, but its answer never reaches the phone.
  bool loseNextAnswer = false;

  int get occupancy =>
      inside.fold<int>(0, (sum, code) => sum + people[code]!) +
      manual.values.fold<int>(0, (sum, count) => sum + count);

  Never _refuse(String message) =>
      throw PostgrestException(message: message, code: 'P0001');

  void _checkCapacity(int count) {
    if (occupancy >= capacity) {
      _refuse('This shelter is currently full and cannot accept check-ins');
    }
    if (occupancy + count > capacity) {
      _refuse(
        'Shelter capacity would be exceeded. '
        'Available places: ${capacity - occupancy}',
      );
    }
  }

  Future<dynamic> call(String function, Map<String, dynamic> params) async {
    if (function == 'list_shelter_households') {
      return [
        for (final MapEntry(key: code, value: count) in people.entries)
          {
            'household_code': code,
            'people_count': count,
            'full_name': 'Name $code',
            'already_checked_in':
                inside.contains(code) || elsewhere.contains(code),
            'inside_here': inside.contains(code),
          },
      ];
    }

    final code = params['p_code'] as String?;
    calls.add('$function ${code ?? params['p_people_count']}');

    switch (function) {
      case 'check_in_household':
        if (!people.containsKey(code)) _refuse('No household was found');
        _checkCapacity(people[code]!);
        if (inside.contains(code) || elsewhere.contains(code)) {
          _refuse('This household already has an active shelter check-in');
        }
        inside.add(code!);
      case 'check_out_household':
        if (elsewhere.contains(code)) {
          _refuse('This household is checked in at another shelter');
        }
        if (!inside.remove(code)) _refuse('This household is not checked in');
      case 'check_in_manual_household':
        final id = params['p_id'] as String;
        final count = params['p_people_count'] as int;
        if (!manual.containsKey(id)) {
          _checkCapacity(count);
          manual[id] = count;
        }
    }

    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw TimeoutException('weak signal');
    }
    return {'people_count': 1};
  }
}

/// Keeps the queue in memory, so widget tests need no database.
class _MemoryQueue implements OfflineQueueService {
  final items = <OfflineItem>[];
  final _stream = StreamController<List<OfflineItem>>.broadcast();

  @override
  Stream<List<OfflineItem>> get itemsStream => _stream.stream;

  @override
  Future<List<OfflineItem>> getAllItems() async => [...items];

  @override
  Future<int> addToQueue({
    required String requestType,
    required String payload,
    String? clientId,
    DateTime? createdAt,
  }) async {
    items.add(
      OfflineItem(
        id: items.length + 1,
        clientId: 'item-${items.length + 1}',
        requestType: requestType,
        payload: payload,
        createdAt: createdAt!,
      ),
    );
    _stream.add([...items]);
    return items.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHouseholds extends HouseholdService {
  bool offline = true;
  final pending = <String>[];

  @override
  Future<Household> findByCode(String code) async {
    if (offline) throw Exception('Failed host lookup');
    return Household(code: code, peopleCount: 3, residentName: 'Online');
  }

  @override
  Future<void> savePendingScan(String code) async => pending.add(code);

  @override
  Future<List<String>> getPendingScans() async => [...pending];

  @override
  Future<void> removePendingScan(String code) async => pending.remove(code);
}

class _FakeOccupancy extends OccupancyService {
  final calls = <String>[];
  Object? error;

  @override
  Stream<Shelter?> watchMyShelter() => const Stream.empty();

  @override
  Future<OccupancyChange> checkIn(String householdCode) async {
    calls.add(householdCode);
    if (error != null) throw error!;
    return const OccupancyChange(
      peopleCount: 3,
      currentOccupancy: 3,
      capacity: 100,
      status: 'open',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  final localDb = LocalDatabase.instance;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RQF-437 sync', () {
    final queue = OfflineQueueService.instance;
    late _FakeConnectivity connectivity;
    late _FakeServer server;
    late SyncService sync;

    SyncService newSync() => SyncService.forTesting(
      connectivityService: connectivity,
      queueService: queue,
      currentUserId: () => _manager,
      shelterRpc: server.call,
    );

    Future<void> checkIn(String code) =>
        queue.queueShelterCheckIn(userId: _manager, code: code);

    Future<void> checkOut(String code) =>
        queue.queueShelterCheckOut(userId: _manager, code: code);

    /// Runs one sync. [later] also sends items that wait for a retry.
    Future<void> run({bool later = false}) => sync.syncPendingItems(
      nowOverride: later
          ? DateTime.now().add(const Duration(minutes: 1))
          : null,
    );

    Future<int> waiting() async =>
        (await queue.waitingShelterItems(_manager)).length;

    setUp(() async {
      await localDb.setTestDatabase(
        await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
      );
      connectivity = _FakeConnectivity();
      server = _FakeServer();
      for (var i = 1; i <= 5; i++) {
        server.people['HH-100$i'] = i;
      }
      sync = newSync();
    });

    tearDown(() async {
      await sync.dispose();
      await localDb.closeForTesting();
    });

    test('airplane mode: 5 queued check-ins are sent in order', () async {
      await sync.start();
      sync.authorizeShelterManager(_manager);

      const order = ['HH-1003', 'HH-1001', 'HH-1005', 'HH-1002', 'HH-1004'];
      for (final code in order) {
        await checkIn(code);
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(server.calls, isEmpty);
      expect(await waiting(), 5);

      connectivity.setConnected(true);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(server.calls, [
        for (final code in order) 'check_in_household $code',
      ]);
      expect(server.occupancy, 15);
      expect(await waiting(), 0);
      expect(sync.shelterConflicts.value, isEmpty);

      // The households were saved again after the check-ins.
      final saved = await localDb.readShelterHouseholds(_manager);
      expect(saved.households, hasLength(5));
      expect(saved.households['HH-1003']!.alreadyCheckedIn, isTrue);
      expect(saved.cachedAt, isNotNull);
    });

    test('check-in, check-out and manual household keep their order', () async {
      connectivity.connected = true;
      await checkIn('HH-1001');
      await queue.queueManualHousehold(userId: _manager, peopleCount: 7);
      await checkOut('HH-1001');
      await run();

      expect(server.calls, [
        'check_in_household HH-1001',
        'check_in_manual_household 7',
        'check_out_household HH-1001',
      ]);
      expect(server.occupancy, 7);
    });

    test('a full shelter gives a conflict and does not block others', () async {
      connectivity.connected = true;
      server.capacity = 6;
      sync.authorizeShelterManager(_manager);
      await checkIn('HH-1004'); // 4 of 6
      await checkIn('HH-1003'); // 7 of 6: refused
      await checkIn('HH-1002'); // 6 of 6
      await queue.queueManualHousehold(userId: _manager, peopleCount: 2);
      await run();

      expect(server.inside, {'HH-1004', 'HH-1002'});
      expect(await waiting(), 0);

      final conflicts = sync.shelterConflicts.value;
      expect(conflicts.map((conflict) => conflict.title), [
        'Shelter is full: HH-1003 was NOT checked in',
        'Shelter is full: Household without QR (2 people) was NOT checked in',
      ]);
      expect(conflicts.first.reason, contains('Available places: 2'));

      // The conflicts are still there after the app restarts.
      await sync.dispose();
      sync = newSync()..authorizeShelterManager(_manager);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(sync.shelterConflicts.value, hasLength(2));

      // Places became free: try again.
      server.inside.clear();
      for (final conflict in [...sync.shelterConflicts.value]) {
        await sync.retryShelterConflict(conflict);
      }
      await run();
      expect(server.inside, {'HH-1003'});
      expect(server.manual.values, [2]);
      expect(sync.shelterConflicts.value, isEmpty);
    });

    test('a lost answer does not make a conflict or a second save', () async {
      connectivity.connected = true;
      server.capacity = 3;

      // The lost check-in fills the shelter, so the retry is refused.
      server.loseNextAnswer = true;
      await checkIn('HH-1003');
      await run();
      expect(await waiting(), 1);
      await run(later: true);
      expect(await waiting(), 0);
      expect(server.occupancy, 3);

      server.loseNextAnswer = true;
      await checkOut('HH-1003');
      await run();
      await run(later: true);
      expect(await waiting(), 0);
      expect(server.occupancy, 0);

      server.loseNextAnswer = true;
      await queue.queueManualHousehold(userId: _manager, peopleCount: 3);
      await run();
      await run(later: true);
      expect(await waiting(), 0);
      expect(server.occupancy, 3);

      expect(sync.shelterConflicts.value, isEmpty);
    });

    test('a household in another shelter is a conflict, not full', () async {
      connectivity.connected = true;
      server.elsewhere.add('HH-1001');
      await checkIn('HH-1001');
      await run();

      final conflict = sync.shelterConflicts.value.single;
      expect(conflict.isCapacity, isFalse);
      expect(conflict.title, 'HH-1001 was NOT checked in');

      await sync.dismissShelterConflict(conflict);
      expect(sync.shelterConflicts.value, isEmpty);
      expect(await localDb.readShelterConflicts(_manager), isEmpty);
    });

    test('a failed item keeps its place in the queue', () async {
      connectivity.connected = true;
      server.loseNextAnswer = true;
      await checkIn('HH-1001');
      await checkIn('HH-1002');
      await run();
      expect(server.calls, ['check_in_household HH-1001']);
      expect(await waiting(), 2);

      await run(later: true);
      expect(server.calls.last, 'check_in_household HH-1002');
      expect(await waiting(), 0);
    });

    test('the same tap twice adds one item, and items have an owner', () async {
      await checkIn('hh-1001');
      await checkIn('HH-1001');
      expect(await waiting(), 1);
      await checkOut('HH-1001');
      await checkIn('HH-1001');
      expect(await waiting(), 3);

      expect(await queue.waitingShelterItems('manager-2'), isEmpty);
      expect(() => checkIn('not a code'), throwsArgumentError);
      expect(
        () => queue.queueManualHousehold(userId: _manager, peopleCount: 0),
        throwsArgumentError,
      );
    });

    test('only a shelter manager sends shelter items', () {
      for (final type in LocalDatabase.shelterRequestTypes) {
        expect(
          SyncService.roleForRequestType(type),
          SyncAccountRole.shelterManager,
        );
      }
      expect(SyncService.roleForRequestType('sos'), SyncAccountRole.resident);
      expect(
        SyncService.roleForRequestType(LocalDatabase.requestTypeMissionStatus),
        SyncAccountRole.responder,
      );
    });
  });

  group('RQF-437 household cache', () {
    test('is separate for each manager, and updates one household', () async {
      await localDb.saveShelterHouseholds(
        userId: _manager,
        rows: [
          {'household_code': 'HH-1001', 'people_count': 4},
          {'household_code': 'damaged'},
        ],
      );
      await localDb.rememberShelterHousehold(
        _manager,
        const Household(
          code: 'HH-1002',
          peopleCount: 2,
          medicalNotes: 'Asthma',
        ),
        checkedIn: true,
      );

      final saved = await localDb.readShelterHouseholds(_manager);
      expect(saved.households.keys, ['HH-1001', 'HH-1002']);
      expect(saved.households['HH-1002']!.medicalNotes, 'Asthma');
      expect(saved.households['HH-1002']!.alreadyCheckedIn, isTrue);

      final other = await localDb.readShelterHouseholds('manager-2');
      expect(other.households, isEmpty);
    });
  });

  group('RQF-437 check-in screen', () {
    late _MemoryQueue queue;
    late _FakeHouseholds households;
    late _FakeOccupancy occupancy;
    late SyncService sync;

    Future<void> open(
      WidgetTester tester, {
      List<ShelterSyncConflict> conflicts = const [],
    }) async {
      // Made here, so its futures belong to the clock of the widget test.
      sync = SyncService.forTesting(
        connectivityService: _FakeConnectivity(),
        queueService: queue,
        currentUserId: () => _manager,
        shelterRpc: _FakeServer().call,
      );
      sync.shelterConflicts.value = conflicts;
      tester.view.physicalSize = const Size(360, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ShelterCheckinSheet(
            householdService: households,
            occupancyService: occupancy,
            queueService: queue,
            syncService: sync,
            currentUserId: () => _manager,
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> scan(WidgetTester tester, String code) async {
      final next = find.text('Scan next household');
      if (next.evaluate().isNotEmpty) {
        await tester.tap(next);
        await tester.pump();
      }
      await tester
          .widget<QrScannerView>(find.byType(QrScannerView))
          .onScanned(code);
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    setUp(() {
      queue = _MemoryQueue();
      households = _FakeHouseholds();
      occupancy = _FakeOccupancy();
    });

    testWidgets('offline: finds a saved household, checks it in and out', (
      tester,
    ) async {
      await tester.runAsync(
        () => localDb.saveShelterHouseholds(
          userId: _manager,
          rows: [
            {
              'household_code': 'HH-1001',
              'full_name': 'Aminah',
              'people_count': 4,
            },
          ],
        ),
      );
      await open(tester);
      await scan(tester, 'HH-1001');
      expect(find.text('Aminah'), findsOneWidget);
      expect(find.textContaining('NOT been checked in'), findsOneWidget);

      await tap(tester, 'check_in_button');
      expect(find.text('1 waiting to be sent'), findsOneWidget);
      expect(find.text('1. Check-in HH-1001'), findsOneWidget);
      expect(find.textContaining('completed successfully'), findsNothing);
      expect(households.pending, isEmpty);

      // The waiting check-in counts, so now only a check-out is possible.
      await scan(tester, 'HH-1001');
      await tap(tester, 'check_out_button');
      expect(find.text('2. Check-out HH-1001'), findsOneWidget);
      expect(occupancy.calls, isEmpty);
    });

    testWidgets('offline: an unknown household shows no false details', (
      tester,
    ) async {
      await open(tester);
      await scan(tester, 'HH-9999');
      expect(
        find.byKey(const Key('household_details_missing')),
        findsOneWidget,
      );
      expect(find.textContaining('No special requirements'), findsNothing);

      await tap(tester, 'check_in_button');
      expect(find.text('1. Check-in HH-9999'), findsOneWidget);
    });

    testWidgets('online: waits behind the queue, and falls back to it', (
      tester,
    ) async {
      households.offline = false;
      await open(tester);
      await scan(tester, 'HH-1001');
      await tap(tester, 'check_in_button');
      expect(occupancy.calls, ['HH-1001']);
      expect(queue.items, isEmpty);

      // The signal drops between the scan and the tap.
      occupancy.error = Exception('Failed host lookup');
      await scan(tester, 'HH-1002');
      await tap(tester, 'check_in_button');
      expect(find.text('1. Check-in HH-1002'), findsOneWidget);

      occupancy.error = null;
      await scan(tester, 'HH-1003');
      await tap(tester, 'check_in_button');
      expect(find.text('2. Check-in HH-1003'), findsOneWidget);
      expect(occupancy.calls, ['HH-1001', 'HH-1002']);
    });

    testWidgets('shows a conflict, tries it again or removes it', (
      tester,
    ) async {
      const conflict = ShelterSyncConflict(
        clientId: 'c1',
        requestType: LocalDatabase.requestTypeShelterCheckIn,
        payload: {'household_code': 'HH-1001', 'people_count': 4},
        reason: 'Shelter capacity would be exceeded. Available places: 1',
      );
      await open(tester, conflicts: [conflict]);
      expect(
        find.text('Shelter is full: HH-1001 was NOT checked in'),
        findsOneWidget,
      );
      expect(find.textContaining('Available places: 1'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Shelter is full'), findsNothing);
      expect(find.text('1. Check-in HH-1001'), findsOneWidget);

      sync.shelterConflicts.value = [conflict];
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Shelter is full'), findsNothing);
      expect(queue.items, hasLength(1));
    });
  });
}
