import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/responder_case_cache.dart';
import 'package:resqflood_app/services/secure_session_storage.dart';
import 'package:resqflood_app/services/session_service.dart';
import 'package:resqflood_app/services/session_work.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MemorySecrets implements SessionSecrets {
  final Map<String, String> values = {};
  bool failClear = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<Map<String, String>> readAll() async => Map.of(values);

  @override
  Future<void> clear() async {
    if (failClear) {
      throw StateError('Simulated secure-storage failure');
    }

    values.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const legacyKey = 'sb-test-auth-token';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SessionWork.release('user-a');

    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
    );

    await LocalDatabase.instance.setTestDatabase(database);
  });

  tearDown(() async {
    await LocalDatabase.instance.closeForTesting();
  });

  test(
    'session moves from legacy prefs to secure storage and survives a new store',
    () async {
      SharedPreferences.setMockInitialValues({
        legacyKey: 'serialized-test-session',
      });

      final secrets = MemorySecrets();

      final first = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      await first.initialize();

      expect(
        await first.accessToken(),
        'serialized-test-session',
      );

      expect(
        (await SharedPreferences.getInstance())
            .containsKey(legacyKey),
        isFalse,
      );

      final second = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      await second.initialize();

      expect(await second.hasAccessToken(), isTrue);
      expect(
        await second.accessToken(),
        'serialized-test-session',
      );
    },
  );

  test(
    'logout fences session persistence until cleanup finishes',
    () async {
      final secrets = MemorySecrets();

      final storage = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      await storage.initialize();
      await storage.persistSession('before-logout');
      await storage.beginLogout();
      await storage.persistSession('late-event');

      expect(await storage.hasAccessToken(), isFalse);

      await storage.clearCredentials();
      await storage.finishLogout();

      storage.isCurrentSession = (_) => false;
      await storage.persistSession(
        'stale-event-after-logout',
      );

      expect(secrets.values, isEmpty);
    },
  );

  test(
    'signout drains sync, clears credentials/caches and retains the SOS outbox',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_role_user-a': 'first_responder',
        'rqf307.active_request.v1.user-a': 'tracking snapshot',
        'resident_last_latitude': 1.6,
        'cached_latest_announcement': 'announcement',
        'language_code': 'ms',
      });

      await OfflineQueueService.instance.addToQueue(
        requestType: 'sos',
        clientId: 'unsent-case-1',
        payload:
            '{"version":2,"actor_id":"user-a","case_id":"unsent-case-1"}',
      );

      final secrets = MemorySecrets();
      secrets.values['responder_saved_session'] =
          'test-biometric-session';

      final cases = ResponderCaseCache();

      expect(
        await cases.save('user-a', [
          {'id': 'case-1', 'status': 'pending'},
        ]),
        isTrue,
      );

      expect(
        (await cases.read('user-a')).single['id'],
        'case-1',
      );
      expect(await cases.read('user-b'), isEmpty);

      final storage = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      await storage.initialize();
      await storage.persistSession('test-session');

      var hasSession = true;
      final order = <String>[];

      final service = SessionService.forTesting(
        storage: storage,
        pauseSync: () async {
          order.add('pause');
        },
        signOutSession: () async {
          order.add('signout');
          hasSession = false;
        },
        hasSession: () => hasSession,
        removeChannels: () async {
          order.add('channels');
        },
      );

      await service.signOut();

      expect(order, ['pause', 'signout', 'channels']);
      expect(service.blocking, isFalse);
      expect(hasSession, isFalse);
      expect(secrets.values, isEmpty);

      final preferences = await SharedPreferences.getInstance();

      expect(
        preferences.getString('auth_role_user-a'),
        isNull,
      );
      expect(
        preferences.getString(
          '${ResponderCaseCache.keyPrefix}user-a',
        ),
        isNull,
      );

      SessionWork.release('user-a');
      expect(await cases.read('user-a'), isEmpty);
      SessionWork.release(null);

      expect(
        preferences.getString(
          'rqf307.active_request.v1.user-a',
        ),
        isNull,
      );
      expect(
        preferences.getDouble('resident_last_latitude'),
        isNull,
      );
      expect(
        preferences.getString('cached_latest_announcement'),
        isNull,
      );

      final outbox =
          await OfflineQueueService.instance.getAllItems();

      expect(outbox, hasLength(1));
      expect(outbox.single.clientId, 'unsent-case-1');
      expect(
        OfflineQueueService.ownerIdOf(outbox.single),
        'user-a',
      );
      expect(
        outbox.single.status,
        OfflineItemStatus.pending,
      );

      expect(
        preferences.getString('language_code'),
        'ms',
      );
      expect(storage.logoutPending, isFalse);

      await storage.persistSession('new-login-session');

      final restarted = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      await restarted.initialize();

      expect(
        await restarted.accessToken(),
        'new-login-session',
      );

      service.dispose();
    },
  );

  test(
    'failed cleanup stays blocked and succeeds when retried',
    () async {
      final secrets = MemorySecrets()..failClear = true;

      final storage = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      await storage.initialize();

      final service = SessionService.forTesting(
        storage: storage,
        pauseSync: () async {},
        signOutSession: () async {},
        hasSession: () => false,
        removeChannels: () async {},
      );

      await expectLater(
        service.signOut(),
        throwsStateError,
      );

      expect(service.blocking, isTrue);
      expect(service.error, isNotNull);
      expect(storage.logoutPending, isTrue);

      secrets.failClear = false;
      await service.signOut();

      expect(service.blocking, isFalse);
      expect(storage.logoutPending, isFalse);

      service.dispose();
    },
  );

  test(
    'interrupted logout is completed before session restoration',
    () async {
      SharedPreferences.setMockInitialValues({
        SecureSessionStorage.logoutPendingKey: true,
        'auth_role_user-a': 'shelter_manager',
      });

      final secrets = MemorySecrets();

      final storage = SecureSessionStorage(
        legacySessionKey: legacyKey,
        secrets: secrets,
      );

      secrets.values[storage.sessionKey] = 'must-not-restore';

      await SessionService.prepareStartup(storage);

      expect(await storage.hasAccessToken(), isFalse);
      expect(secrets.values, isEmpty);

      expect(
        (await SharedPreferences.getInstance())
            .getString('auth_role_user-a'),
        isNull,
      );
    },
  );

  test(
    'logout drains started cache writes and rejects late/foreign writes',
    () async {
      final generation = SessionWork.generation;
      final started = Completer<void>();
      final finish = Completer<void>();

      final write = SessionWork.write(
        generation,
        () async {
          started.complete();
          await finish.future;
        },
        userId: 'user-a',
      );

      await started.future;
      SessionWork.freeze();

      var drained = false;
      final drain = SessionWork.drain().then((_) {
        drained = true;
      });

      await Future<void>.delayed(Duration.zero);
      expect(drained, isFalse);

      finish.complete();
      await write;
      await drain;

      expect(
        await SessionWork.write(
          generation,
          () async {},
        ),
        isFalse,
      );

      SessionWork.release('user-b');

      expect(
        await SessionWork.write(
          SessionWork.generation,
          () async {},
          userId: 'user-a',
        ),
        isFalse,
      );
    },
  );

  test(
    'outbox ownership is explicit and never inferred during replay',
    () {
      OfflineItem item(
        Map<String, dynamic> payload, {
        String type = 'sos',
      }) => OfflineItem(
        requestType: type,
        payload: payload,
        createdAt: DateTime(2026),
      );

      expect(
        OfflineQueueService.ownerIdOf(
          item({'version': 2, 'actor_id': 'user-a'}),
        ),
        'user-a',
      );

      expect(
        OfflineQueueService.ownerIdOf(
          item(
            {'_rqf_owner_id': 'user-b'},
            type: 'road_report',
          ),
        ),
        'user-b',
      );

      expect(
        OfflineQueueService.ownerIdOf(
          item({'description': 'unowned legacy SOS'}),
        ),
        isNull,
      );
    },
  );

  test(
    'a GPS fix started before logout cannot publish for the next login',
    () async {
      final delayedFix = Completer<Position>();
      var writes = 0;

      final service = LocationBroadcastService(
        positionReader: () => delayedFix.future,
        upsertWriter: (_) async {
          writes++;
        },
      );

      addTearDown(service.dispose);

      service.configureTeam(
        teamId: 'team-a',
        stationId: 'station-a',
        responderId: 'user-a',
      );

      final broadcast = service.onMissionStatusUpdated(
        ResponderMissionStatus.enRoute,
      );

      await Future<void>.delayed(Duration.zero);

      SessionWork.freeze();
      LocationBroadcastService.stopAllForLogout();

      // Same-account login must also invalidate the old operation.
      SessionWork.release('user-a');

      service.configureTeam(
        teamId: 'team-b',
        stationId: 'station-b',
        responderId: 'user-a',
      );

      delayedFix.complete(
        Position(
          latitude: 1,
          longitude: 103,
          timestamp: DateTime(2026, 1, 1),
          accuracy: 5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      );

      await broadcast;

      expect(writes, 0);
      expect(service.lastBroadcast, isNull);
    },
  );
}
