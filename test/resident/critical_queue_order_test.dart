// Critical fix: one failed item no longer blocks the offline queue, and a
// rescue request (SOS) is always sent first.
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/connectivity_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Online implements ConnectivityService {
  @override
  Future<bool> checkConnection() async => true;

  @override
  Stream<bool> get connectionStream => const Stream<bool>.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  final localDb = LocalDatabase.instance;
  final queue = OfflineQueueService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await localDb.setTestDatabase(db);
  });

  tearDown(() async {
    await localDb.closeForTesting();
  });

  test('SOS goes first and a failed report does not block the queue', () async {
    final old = DateTime.utc(2026, 12, 1);
    Future<void> add(String type, String id, int minute) => queue.addToQueue(
      requestType: type,
      payload: '{}',
      clientId: id,
      createdAt: old.add(Duration(minutes: minute)),
    );

    await add('road_report', 'road-1', 0);
    await add('road_report', 'road-2', 1);
    await add('update', 'update-1', 2);
    await add('sos', 'sos-1', 3);

    final sent = <String>[];
    final service = SyncService.forTesting(
      connectivityService: _Online(),
      queueService: queue,
      itemHandler: (OfflineItem item) async {
        sent.add(item.clientId);
        if (item.clientId == 'road-1') throw StateError('server refused');
      },
    );

    await service.syncPendingItems();
    await service.pauseForLogout();

    // road-2 waits behind road-1 (same type). Everything else is sent.
    expect(sent, ['sos-1', 'road-1', 'update-1']);
  });
}
