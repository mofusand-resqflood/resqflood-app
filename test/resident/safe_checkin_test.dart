// RQF-339: tests for the batch Safe Check-In and the low-battery
// last-known GPS alert (mock battery, online and offline).
// No real SMS app, GPS, battery or network: everything is faked.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/profile/emergency_contacts_screen.dart';
import 'package:resqflood_app/models/emergency_contact.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/emergency_alert_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/location_service.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/share_link_service.dart';
import 'package:resqflood_app/services/tracking_request_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _userId = 'resident-1';

class _FakeLocationService extends LocationService {
  _FakeLocationService(this.result);
  final LocationResult result;

  @override
  Future<LocationResult> getCurrentLocation({
    bool requestPermission = true,
  }) async => result;
}

ShareLinkService _shareService({bool hasLocation = true}) {
  return ShareLinkService(
    locationService: _FakeLocationService(
      hasLocation
          ? LocationResult(
              location: ResidentLocation(
                latitude: 1.559,
                longitude: 103.638,
                accuracyMeters: 12,
                capturedAt: DateTime(2026, 12, 10, 8, 5),
                isLastKnown: false,
              ),
            )
          : const LocationResult(location: null),
    ),
    preferences: SharedPreferences.getInstance,
  );
}

EmergencyContact _contact(String id, String phone) => EmergencyContact(
  id: id,
  residentId: _userId,
  name: 'Contact $id',
  phone: phone,
);

class _QueuedCall {
  _QueuedCall(
    this.kind,
    this.phones,
    this.message,
    this.lat,
    this.lng,
    this.battery,
  );
  final EmergencyAlertKind kind;
  final List<String> phones;
  final String message;
  final double? lat;
  final double? lng;
  final int? battery;
}

class _Recorder {
  final List<_QueuedCall> calls = [];

  Future<int> call({
    required EmergencyAlertKind kind,
    required List<String> recipientPhones,
    required String message,
    double? latitude,
    double? longitude,
    int? batteryPercent,
  }) async {
    calls.add(
      _QueuedCall(
        kind,
        recipientPhones,
        message,
        latitude,
        longitude,
        batteryPercent,
      ),
    );
    return calls.length;
  }
}

class _FakeTrackingCache implements TrackingRequestCacheStore {
  _FakeTrackingCache(this.request);
  SosRequest? request;

  @override
  Future<SosRequest?> read(String userId) async => request;

  @override
  Future<void> write(String userId, SosRequest request) async =>
      this.request = request;

  @override
  Future<void> clear(String userId) async => request = null;
}

SosRequest _sos({String status = 'pending'}) => SosRequest(
  id: 'sos-1',
  residentId: _userId,
  emergencyType: 'flood',
  description: 'Water rising',
  location: 'Taman Banjir',
  peopleAffected: 3,
  medicalEmergency: false,
  createdAt: DateTime(2026, 12, 10, 7, 0),
  status: status,
  latitude: 1.5,
  longitude: 103.7,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Messages and SMS link', () {
    final link = ShareLinkService.buildMapLink(1.559, 103.638);

    test('safe check-in has status, coordinates and map link', () {
      final text = ShareLinkService.buildSafeCheckInMessage(
        mapLink: link,
        source: ShareLocationSource.currentGps,
        latitude: 1.559,
        longitude: 103.638,
        capturedAt: DateTime(2026, 12, 10, 8, 5),
      );

      expect(text, contains('SAFE CHECK-IN'));
      expect(text, contains('Status: I am safe.'));
      expect(text, contains('GPS: 1.559000,103.638000'));
      expect(text, contains(link.toString()));
      expect(text, contains('Location time:'));
    });

    test('low battery alert has the battery level and last known GPS', () {
      final text = ShareLinkService.buildLowBatteryAlertMessage(
        batteryPercent: 9,
        mapLink: link,
        source: ShareLocationSource.lastKnown,
        latitude: 1.559,
        longitude: 103.638,
      );

      expect(text, contains('LOW BATTERY ALERT'));
      expect(text, contains('battery is at 9%'));
      expect(text, contains('My last known location:'));
      expect(text, contains('GPS: 1.559000,103.638000'));
    });

    test('10% and lower counts as low battery', () {
      expect(ShareLinkService.isLowBattery(10), isTrue);
      expect(ShareLinkService.isLowBattery(9), isTrue);
      expect(ShareLinkService.isLowBattery(0), isTrue);
      expect(ShareLinkService.isLowBattery(11), isFalse);
    });

    test('SMS link has every number and encodes the message', () {
      final uri = ShareLinkService.buildBatchSmsUri(
        phoneNumbers: ['012-345 6789', '+60 11-222 3333'],
        message: 'I am safe\nSee you',
      )!;

      expect(uri.scheme, 'sms');
      expect(uri.toString(), startsWith('sms:0123456789,+60112223333?body='));
      // Spaces must be %20, not "+", so the SMS app shows them as spaces.
      expect(uri.toString(), contains('I%20am%20safe%0ASee%20you'));
    });

    test('no usable number gives no link', () {
      expect(
        ShareLinkService.buildBatchSmsUri(
          phoneNumbers: ['', ' '],
          message: 'x',
        ),
        isNull,
      );
    });
  });

  group('Send Safe Check-In', () {
    final contacts = [_contact('a', '0123456789'), _contact('b', '0198765432')];

    test('online: opens the SMS app for all chosen contacts', () async {
      Uri? opened;
      final queue = _Recorder();
      final service = EmergencyAlertService(
        shareLinkService: _shareService(),
        isOnline: () async => true,
        smsLauncher: (uri) async {
          opened = uri;
          return true;
        },
        queueAlert: queue.call,
      );

      final result = await service.sendSafeCheckIn(contacts);

      expect(result.outcome, SafeCheckInOutcome.opened);
      expect(result.count, 2);
      expect(opened.toString(), contains('0123456789,0198765432'));
      expect(Uri.decodeComponent(opened.toString()), contains('1.559000'));
      expect(queue.calls, isEmpty);
    });

    test('offline: saves the check-in in the queue with coordinates', () async {
      var launched = false;
      final queue = _Recorder();
      final service = EmergencyAlertService(
        shareLinkService: _shareService(),
        isOnline: () async => false,
        smsLauncher: (uri) async => launched = true,
        queueAlert: queue.call,
      );

      final result = await service.sendSafeCheckIn(contacts);

      expect(result.outcome, SafeCheckInOutcome.queued);
      expect(launched, isFalse);
      expect(queue.calls, hasLength(1));
      expect(queue.calls.single.kind, EmergencyAlertKind.safeCheckIn);
      expect(queue.calls.single.phones, ['0123456789', '0198765432']);
      expect(queue.calls.single.lat, 1.559);
      expect(queue.calls.single.lng, 103.638);
    });

    test('online but no SMS app: saves it in the queue', () async {
      final queue = _Recorder();
      final service = EmergencyAlertService(
        shareLinkService: _shareService(),
        isOnline: () async => true,
        smsLauncher: (uri) async => false,
        queueAlert: queue.call,
      );

      final result = await service.sendSafeCheckIn(contacts);

      expect(result.outcome, SafeCheckInOutcome.queuedSmsUnavailable);
      expect(queue.calls, hasLength(1));
    });

    test('no location and no contacts send nothing', () async {
      final queue = _Recorder();
      EmergencyAlertService make(ShareLinkService share) =>
          EmergencyAlertService(
            shareLinkService: share,
            isOnline: () async => true,
            smsLauncher: (uri) async => true,
            queueAlert: queue.call,
          );

      expect(
        (await make(_shareService(hasLocation: false))
                .sendSafeCheckIn(contacts))
            .outcome,
        SafeCheckInOutcome.noLocation,
      );
      expect(
        (await make(_shareService()).sendSafeCheckIn(const [])).outcome,
        SafeCheckInOutcome.noContacts,
      );
      expect(queue.calls, isEmpty);
    });

    test('Location Sharing off sends nothing', () async {
      SharedPreferences.setMockInitialValues({
        ShareLinkService.locationSharingKey: false,
      });
      final queue = _Recorder();
      final service = EmergencyAlertService(
        shareLinkService: _shareService(),
        isOnline: () async => true,
        smsLauncher: (uri) async => true,
        queueAlert: queue.call,
      );

      final result = await service.sendSafeCheckIn(contacts);

      expect(result.outcome, SafeCheckInOutcome.sharingOff);
      expect(queue.calls, isEmpty);
    });
  });

  group('Low battery alert (mock battery)', () {
    LowBatteryAlertService make({
      required _Recorder queue,
      required int? battery,
      SosRequest? sos,
      List<EmergencyContact>? contacts,
    }) {
      return LowBatteryAlertService(
        readBattery: () async => battery,
        currentUserId: () => _userId,
        trackingCache: _FakeTrackingCache(sos),
        readContacts: (_) async => contacts,
        shareLinkService: _shareService(),
        queueAlert: queue.call,
        preferences: SharedPreferences.getInstance,
      );
    }

    final contacts = [_contact('a', '0123456789'), _contact('b', '0198765432')];

    test('9% during an active SOS queues the alert for all contacts', () async {
      final queue = _Recorder();
      final service = make(
        queue: queue,
        battery: 9,
        sos: _sos(),
        contacts: contacts,
      );

      expect(await service.checkOnce(), LowBatteryOutcome.queued);

      final call = queue.calls.single;
      expect(call.kind, EmergencyAlertKind.lowBattery);
      expect(call.phones, ['0123456789', '0198765432']);
      expect(call.battery, 9);
      expect(call.lat, 1.559);
      expect(call.message, contains('battery is at 9%'));
    });

    test('exactly 10% also queues the alert', () async {
      final queue = _Recorder();
      final service = make(
        queue: queue,
        battery: 10,
        sos: _sos(),
        contacts: contacts,
      );

      expect(await service.checkOnce(), LowBatteryOutcome.queued);
    });

    test('11% queues nothing', () async {
      final queue = _Recorder();
      final service = make(
        queue: queue,
        battery: 11,
        sos: _sos(),
        contacts: contacts,
      );

      expect(await service.checkOnce(), LowBatteryOutcome.batteryOk);
      expect(queue.calls, isEmpty);
    });

    test('no active SOS queues nothing', () async {
      final queue = _Recorder();

      expect(
        await make(
          queue: queue,
          battery: 5,
          sos: null,
          contacts: contacts,
        ).checkOnce(),
        LowBatteryOutcome.noActiveSos,
      );
      expect(
        await make(
          queue: queue,
          battery: 5,
          sos: _sos(status: 'rescued'),
          contacts: contacts,
        ).checkOnce(),
        LowBatteryOutcome.noActiveSos,
      );
      expect(queue.calls, isEmpty);
    });

    test('unreadable battery queues nothing', () async {
      final queue = _Recorder();
      final service = make(
        queue: queue,
        battery: null,
        sos: _sos(),
        contacts: contacts,
      );

      expect(await service.checkOnce(), LowBatteryOutcome.batteryOk);
      expect(queue.calls, isEmpty);
    });

    test('no emergency contacts queues nothing', () async {
      final queue = _Recorder();
      final service = make(queue: queue, battery: 5, sos: _sos());

      expect(await service.checkOnce(), LowBatteryOutcome.noContacts);
      expect(queue.calls, isEmpty);
    });

    test('queues only once for the same SOS request', () async {
      final queue = _Recorder();
      final service = make(
        queue: queue,
        battery: 8,
        sos: _sos(),
        contacts: contacts,
      );

      expect(await service.checkOnce(), LowBatteryOutcome.queued);
      expect(await service.checkOnce(), LowBatteryOutcome.alreadyQueued);
      expect(queue.calls, hasLength(1));
    });
  });

  group('Offline SQLite queue', () {
    final localDb = LocalDatabase.instance;
    final queueService = OfflineQueueService.instance;

    setUp(() async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await localDb.setTestDatabase(db);
    });

    tearDown(() async {
      await localDb.closeForTesting();
    });

    test('saves and lists the alerts by kind', () async {
      await queueService.queueEmergencyAlert(
        kind: EmergencyAlertKind.safeCheckIn,
        recipientPhones: ['0123456789'],
        message: 'safe',
        latitude: 1.559,
        longitude: 103.638,
      );
      await queueService.queueEmergencyAlert(
        kind: EmergencyAlertKind.lowBattery,
        recipientPhones: ['0123456789', '0198765432'],
        message: 'low',
        batteryPercent: 7,
      );

      final safe = await queueService.openEmergencyAlerts(
        EmergencyAlertKind.safeCheckIn,
      );
      final low = await queueService.openEmergencyAlerts(
        EmergencyAlertKind.lowBattery,
      );

      expect(safe, hasLength(1));
      expect(safe.single.requestType, 'emergency_alert');
      expect(safe.single.decodedPayload['latitude'], 1.559);
      expect(low, hasLength(1));
      expect(low.single.decodedPayload['battery_percent'], 7);
      expect(await queueService.getQueuedCount(), 2);
    });

    test('reconnect: delivering a queued alert opens the SMS app', () async {
      await queueService.queueEmergencyAlert(
        kind: EmergencyAlertKind.lowBattery,
        recipientPhones: ['0123456789', '0198765432'],
        message: 'ResQFlood LOW BATTERY ALERT',
        batteryPercent: 8,
      );
      final item = (await queueService.getPendingItemsInOrder()).single;

      Uri? opened;
      await EmergencyAlert.deliver(
        item,
        launcher: (uri) async {
          opened = uri;
          return true;
        },
      );

      expect(opened.toString(), startsWith('sms:0123456789,0198765432?body='));
    });

    test('delivery fails (so it is retried) when no SMS app opens', () async {
      await queueService.queueEmergencyAlert(
        kind: EmergencyAlertKind.safeCheckIn,
        recipientPhones: ['0123456789'],
        message: 'safe',
      );
      final item = (await queueService.getPendingItemsInOrder()).single;

      expect(
        () => EmergencyAlert.deliver(item, launcher: (uri) async => false),
        throwsStateError,
      );
    });

    test('an alert with no contacts is rejected', () async {
      final item = OfflineItem(
        id: 1,
        requestType: 'emergency_alert',
        payload: jsonEncode({'kind': 'safe_check_in', 'message': 'x'}),
        createdAt: DateTime(2026, 12, 10),
      );

      expect(() => EmergencyAlert.deliver(item), throwsStateError);
    });
  });

  group('Emergency contacts screen', () {
    testWidgets('choose contacts and send the Safe Check-In', (tester) async {
      final remote = _FakeRemote()
        ..rows['a'] = _contact('a', '0123456789')
        ..rows['b'] = _contact('b', '0198765432')
        ..rows['c'] = _contact('c', '0111111111');
      final sent = <List<EmergencyContact>>[];
      final alerts = _FakeAlertService(sent);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: EmergencyContactsScreen(
              repository: EmergencyContactsRepository(
                remote: remote,
                cache: const EmergencyContactsCache(),
                currentUserId: () => _userId,
              ),
              alertService: alerts,
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      expect(find.text('0 of 3 chosen'), findsOneWidget);

      // Nothing chosen: no message is sent.
      await tester.tap(find.byKey(const Key('sendSafeCheckInButton')));
      await tester.pump();
      expect(find.text('Choose at least one contact first.'), findsOneWidget);
      expect(sent, isEmpty);

      await tester.tap(find.byKey(const Key('emergencyContactCheck_a')));
      await tester.tap(find.byKey(const Key('emergencyContactCheck_c')));
      await tester.pump();
      expect(find.text('2 of 3 chosen'), findsOneWidget);

      await tester.tap(find.byKey(const Key('sendSafeCheckInButton')));
      await tester.pump();
      await tester.pump();

      expect(sent, hasLength(1));
      expect(sent.single.map((c) => c.id), ['a', 'c']);
      expect(find.textContaining('ready for 2 contact(s)'), findsOneWidget);
    });

    testWidgets('Choose all and Clear all', (tester) async {
      final remote = _FakeRemote()
        ..rows['a'] = _contact('a', '0123456789')
        ..rows['b'] = _contact('b', '0198765432');

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: EmergencyContactsScreen(
              repository: EmergencyContactsRepository(
                remote: remote,
                cache: const EmergencyContactsCache(),
                currentUserId: () => _userId,
              ),
              alertService: _FakeAlertService([]),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      await tester.tap(find.byKey(const Key('safeCheckInSelectAll')));
      await tester.pump();
      expect(find.text('2 of 2 chosen'), findsOneWidget);
      expect(find.text('Clear all'), findsOneWidget);

      await tester.tap(find.byKey(const Key('safeCheckInSelectAll')));
      await tester.pump();
      expect(find.text('0 of 2 chosen'), findsOneWidget);
    });

    testWidgets('shows the offline message when the check-in is queued', (
      tester,
    ) async {
      final remote = _FakeRemote()..rows['a'] = _contact('a', '0123456789');
      final alerts = _FakeAlertService([], SafeCheckInOutcome.queued);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: EmergencyContactsScreen(
              repository: EmergencyContactsRepository(
                remote: remote,
                cache: const EmergencyContactsCache(),
                currentUserId: () => _userId,
              ),
              alertService: alerts,
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      await tester.tap(find.byKey(const Key('emergencyContactCheck_a')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('sendSafeCheckInButton')));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('You are offline'), findsOneWidget);
    });
  });
}

class _FakeAlertService implements EmergencyAlertService {
  _FakeAlertService(this.sent, [this.outcome = SafeCheckInOutcome.opened]);

  final List<List<EmergencyContact>> sent;
  final SafeCheckInOutcome outcome;

  @override
  Future<SafeCheckInResult> sendSafeCheckIn(
    List<EmergencyContact> contacts,
  ) async {
    sent.add(contacts);
    return SafeCheckInResult(outcome, count: contacts.length);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemote implements EmergencyContactsRemote {
  final Map<String, EmergencyContact> rows = {};

  @override
  Future<List<EmergencyContact>> fetchAll(String residentId) async =>
      rows.values.where((c) => c.residentId == residentId).toList();

  @override
  Future<EmergencyContact> insert(EmergencyContact contact) async => contact;

  @override
  Future<EmergencyContact> update(EmergencyContact contact) async => contact;

  @override
  Future<void> delete({required String residentId, required String id}) async {
    rows.remove(id);
  }
}
