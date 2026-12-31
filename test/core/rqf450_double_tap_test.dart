// RQF-450: rapid double taps and lost answers, for all three roles.
// The database part is tested in supabase/tests/rqf450_idempotency_keys.sql.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resqflood_app/core/app_error.dart';
import 'package:resqflood_app/core/submit_guard.dart';
import 'package:resqflood_app/features/resident/sos/widgets/send_options_bar.dart';
import 'package:resqflood_app/features/responder/requests/widgets/accept_mission_button.dart';
import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/qr_scanner_view.dart';
import 'package:resqflood_app/models/household.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/connectivity_service.dart';
import 'package:resqflood_app/services/household_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/mission_accept_service.dart';
import 'package:resqflood_app/services/occupancy_service.dart';
import 'package:resqflood_app/services/offline_queue_service.dart';
import 'package:resqflood_app/services/pod_service.dart';
import 'package:resqflood_app/services/sos_service.dart';
import 'package:resqflood_app/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Online extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.wifi,
  ];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();
}

class _OnlineService implements ConnectivityService {
  @override
  Future<bool> checkConnection() async => true;

  @override
  Stream<bool> get connectionStream => const Stream.empty();
}

/// Follows the rule of the real update: only a free case can be claimed.
class _Cases extends MissionAcceptBackend {
  _Cases({this.assignee, this.teams = const []});

  String? assignee;
  List<({String id, bool available})> teams;
  final claims = <String>[];
  final deployed = <String>[];
  Completer<void>? hold;
  bool loseNextAnswer = false;
  Object? error;

  @override
  String? get userId => 'me';

  @override
  Future<List<({String id, bool available})>> ledTeams(String userId) async =>
      teams;

  @override
  Future<bool> claim(String caseId, String to) async {
    claims.add(to);
    await hold?.future;
    if (error != null) throw error!;
    if (assignee != null) return false;
    assignee = to;
    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw TimeoutException('weak signal');
    }
    return true;
  }

  @override
  Future<String?> assigneeOf(String caseId) async => assignee;

  @override
  Future<void> markDeployed(String teamId) async {
    deployed.add(teamId);
    teams = [(id: teamId, available: false)];
  }
}

class _Households extends HouseholdService {
  @override
  Future<Household> findByCode(String code) async =>
      Household(code: code, peopleCount: 3);

  @override
  Future<List<String>> getPendingScans() async => [];

  @override
  Future<void> removePendingScan(String code) async {}
}

/// Keeps the queue in memory, so widget tests need no database.
class _MemoryQueue implements OfflineQueueService {
  final items = <OfflineItem>[];

  @override
  Stream<List<OfflineItem>> get itemsStream => const Stream.empty();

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
    return items.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Occupancy extends OccupancyService {
  _Occupancy(SupabaseClient client) : super(client: client);

  @override
  Stream<Shelter?> watchMyShelter() => const Stream.empty();
}

/// A session that never expires, so `auth.currentUser` is set.
Future<void> _signIn(SupabaseClient client) async {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token =
      '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': 'manager-1', 'exp': 4102444800})}.c2ln';
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': token,
      'refresh_token': 'refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': 4102444800,
      'user': {
        'id': 'manager-1',
        'aud': 'authenticated',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
}

SupabaseClient _client(
  Future<http.Response> Function(http.Request request) answer,
) {
  final client = SupabaseClient(
    'https://example.test',
    'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient(answer),
  );
  // Not awaited: it would never finish inside a widget test.
  addTearDown(() => unawaited(client.dispose()));
  return client;
}

http.Response _json(http.Request request, Object? body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
      request: request,
    );

const _saved = {
  'people_count': 3,
  'current_occupancy': 3,
  'capacity': 100,
  'status': 'open',
};

const _sos = 'Send Rescue Request';
const _accept = Key('accept_mission_button');

SosRequest _request() => SosRequest(
  emergencyType: 'Evacuation',
  description: '',
  location: 'Taman Universiti',
  peopleAffected: 2,
  medicalEmergency: false,
  createdAt: DateTime(2026, 12, 29),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late ConnectivityPlatform original;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    original = ConnectivityPlatform.instance;
    ConnectivityPlatform.instance = _Online();
  });
  tearDown(() => ConnectivityPlatform.instance = original);

  group('RQF-450 helpers', () {
    test('a second call joins the first one, then a new one can run', () async {
      final guard = SubmitGuard();
      final hold = Completer<int>();
      var runs = 0;
      Future<int> send() {
        runs++;
        return hold.future;
      }

      final both = Future.wait([guard.run('a', send), guard.run('a', send)]);
      hold.complete(7);
      expect(await both, [7, 7]);
      expect(runs, 1);

      await guard.run('a', send);
      expect(runs, 2);
    });

    test('an error reaches both calls and does not block the next', () async {
      final guard = SubmitGuard();
      Future<int> fail() async => throw StateError('no');
      await Future.wait([
        expectLater(guard.run('a', fail), throwsStateError),
        expectLater(guard.run('a', fail), throwsStateError),
      ]);
      expect(await guard.run('a', () async => 1), 1);
    });

    test('a retry keeps its key, a new action gets a new one', () {
      var now = DateTime(2026);
      final keys = IdempotencyKeys(clock: () => now);
      final key = keys.keyFor('a');
      expect(
        key,
        matches(RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')),
      );
      expect(keys.keyFor('a'), key);
      expect(keys.keyFor('b'), isNot(key));

      keys.finish('a');
      final next = keys.keyFor('a');
      expect(next, isNot(key));
      expect(keys.take('a'), next);
      expect(keys.keyFor('a'), isNot(next));

      final old = keys.keyFor('b');
      now = now.add(IdempotencyKeys.maxAge);
      expect(keys.keyFor('b'), isNot(old));
    });
  });

  group('RQF-450 Resident: Send Rescue Request', () {
    testWidgets('two taps before the redraw make one request', (tester) async {
      final hold = Completer<SosRequest?>();
      var asked = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SendOptionsBar(
                buildRequest: () {
                  asked++;
                  return hold.future;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(_sos));
      await tester.tap(find.text(_sos));
      expect(asked, 1);

      await tester.pump();
      expect(find.text(_sos), findsNothing);
      await tester.tap(find.text('Saving / sending...'));
      expect(asked, 1);

      hold.complete(null);
      await tester.pumpAndSettle();
      expect(find.text(_sos), findsOneWidget);
    });

    test('two submits of one case add one queue item', () async {
      final items = <OfflineItem>[];
      var writes = 0;
      final service = SosService.forTesting(
        currentUserId: () => 'resident-1',
        addToQueue:
            ({required requestType, required payload, String? clientId}) async {
              writes++;
              items.add(
                OfflineItem(
                  id: 1,
                  clientId: clientId!,
                  requestType: requestType,
                  payload: payload,
                  createdAt: DateTime(2026),
                ),
              );
              return 1;
            },
        getAllItems: () async => [...items],
        syncPendingItems: () async {},
      );
      final prepared = service.prepare(_request());

      final results = await Future.wait([
        service.submit(prepared),
        service.submit(prepared),
      ]);
      expect(writes, 1);
      expect(results.map((result) => result.id).toSet(), {prepared.id});
    });
  });

  group('RQF-450 First Responder: Accept Mission', () {
    Future<void> open(WidgetTester tester, _Cases cases) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AcceptMissionButton(
              caseId: 'case-1',
              service: MissionAcceptService(backend: cases),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    bool enabled(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byKey(_accept)).enabled;

    testWidgets('two taps accept once, and the button stays off', (
      tester,
    ) async {
      final cases = _Cases()..hold = Completer<void>();
      await open(tester, cases);

      await tester.tap(find.byKey(_accept));
      await tester.tap(find.byKey(_accept));
      await tester.pump();
      expect(enabled(tester), isFalse);
      expect(find.text('ACCEPTING...'), findsOneWidget);

      cases.hold!.complete();
      await tester.pumpAndSettle();
      expect(cases.claims, ['me']);
      expect(enabled(tester), isFalse);
      expect(
        find.text('MISSION ACCEPTED. Proceed to location.'),
        findsOneWidget,
      );
    });

    testWidgets('a timeout shows the banner, and a retry succeeds', (
      tester,
    ) async {
      final cases = _Cases()..loseNextAnswer = true;
      await open(tester, cases);

      await tester.tap(find.byKey(_accept));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('error_banner_timeout')), findsOneWidget);
      expect(enabled(tester), isTrue);

      // The first try was saved. It must not say "another unit".
      await tester.tap(find.byKey(_accept));
      await tester.pumpAndSettle();
      expect(find.textContaining('Another unit'), findsNothing);
      expect(find.textContaining('MISSION ACCEPTED.'), findsOneWidget);
      expect(find.byKey(const Key('error_banner_timeout')), findsNothing);
    });

    testWidgets('no permission shows the standard banner', (tester) async {
      final cases = _Cases()
        ..error = const PostgrestException(
          message: 'new row violates row-level security policy',
          code: '42501',
        );
      await open(tester, cases);
      await tester.tap(find.byKey(_accept));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('error_banner_permission')), findsOneWidget);
      expect(find.textContaining('row-level'), findsNothing);
    });

    test('a team stays the assignee when the answer was lost', () async {
      final cases = _Cases(teams: [(id: 'team-1', available: true)])
        ..loseNextAnswer = true;
      final service = MissionAcceptService(backend: cases);
      await expectLater(
        service.accept('case-1'),
        throwsA(isA<TimeoutException>()),
      );
      expect(await service.accept('case-1'), AcceptOutcome.accepted);
      expect(cases.assignee, 'team-1');
      expect(cases.deployed, ['team-1']);

      // The team is deployed now. Again: still ours.
      expect(await service.accept('case-1'), AcceptOutcome.accepted);
    });

    test('a case of another unit is refused', () async {
      final service = MissionAcceptService(backend: _Cases(assignee: 'other'));
      expect(await service.accept('case-1'), AcceptOutcome.takenByOther);
    });
  });

  group('RQF-450 Shelter Manager: Check In and Check Out', () {
    test('two taps send one request with a key', () async {
      final hold = Completer<void>();
      final sent = <Map<String, dynamic>>[];
      final service = OccupancyService(
        client: _client((request) async {
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
          await hold.future;
          return _json(request, _saved);
        }),
      );
      final both = Future.wait([
        service.checkIn('HH-1001'),
        service.checkIn('HH-1001'),
      ]);
      hold.complete();
      await both;
      expect(sent, hasLength(1));
      expect(sent.single['p_code'], 'HH-1001');

      // Saved, so the next check-in of this household has a new key.
      await service.checkIn('HH-1001');
      expect(
        sent.last['p_idempotency_key'],
        isNot(sent.first['p_idempotency_key']),
      );
    });

    testWidgets('an online try without an answer is queued with its key', (
      tester,
    ) async {
      final sent = <Map<String, dynamic>>[];
      final occupancy = _Occupancy(
        _client((request) async {
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
          throw http.ClientException('Connection reset');
        }),
      );
      final queue = _MemoryQueue();
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ShelterCheckinSheet(
            householdService: _Households(),
            occupancyService: occupancy,
            queueService: queue,
            syncService: SyncService.forTesting(
              connectivityService: _OnlineService(),
              queueService: queue,
              currentUserId: () => 'manager-1',
            ),
            currentUserId: () => 'manager-1',
          ),
        ),
      );
      await tester.pump();
      tester
          .widget<QrScannerView>(find.byType(QrScannerView))
          .onScanned('HH-1001');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('check_in_button')));
      await tester.tap(
        find.byKey(const Key('check_in_button')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(queue.items, hasLength(1));
      expect(
        queue.items.single.decodedPayload['idempotency_key'],
        sent.single['p_idempotency_key'],
      );
    });

    testWidgets('a full shelter shows the capacity banner', (tester) async {
      final queue = _MemoryQueue();
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ShelterCheckinSheet(
            householdService: _Households(),
            occupancyService: _Occupancy(
              _client(
                (request) async => _json(request, {
                  'code': 'P0001',
                  'message':
                      'Shelter capacity would be exceeded. Available places: 2',
                }, 400),
              ),
            ),
            queueService: queue,
            currentUserId: () => 'manager-1',
          ),
        ),
      );
      await tester.pump();
      tester
          .widget<QrScannerView>(find.byType(QrScannerView))
          .onScanned('HH-1001');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('check_in_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('error_banner_capacity')), findsOneWidget);
      expect(find.textContaining('Available places: 2'), findsOneWidget);
      expect(queue.items, isEmpty);
    });

    test('every retry from the queue sends the same key', () async {
      final database = LocalDatabase.instance;
      await database.setTestDatabase(
        await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
      );
      final keys = <Object?>[];
      final queue = OfflineQueueService.instance;
      final sync = SyncService.forTesting(
        connectivityService: _OnlineService(),
        queueService: queue,
        currentUserId: () => 'manager-1',
        shelterRpc: (function, params) async {
          if (function != 'check_out_household') return const [];
          keys.add(params['p_idempotency_key']);
          if (keys.length == 1) throw TimeoutException('weak signal');
          return _saved;
        },
      );
      addTearDown(() async {
        await sync.dispose();
        await database.closeForTesting();
      });

      await queue.queueShelterCheckOut(
        userId: 'manager-1',
        code: 'HH-1001',
        idempotencyKey: 'key-1',
      );
      await sync.syncPendingItems();
      await sync.syncPendingItems(
        nowOverride: DateTime.now().add(const Duration(minutes: 1)),
      );
      expect(keys, ['key-1', 'key-1']);
    });
  });

  group('RQF-450 Shelter Manager: Complete Handover', () {
    late List<String> uploads;
    late List<Map<String, dynamic>> proofs;
    late bool loseNextAnswer;

    Future<PodService> service() async {
      uploads = [];
      proofs = [];
      loseNextAnswer = false;
      final client = _client((request) async {
        if (request.url.path.contains('/storage/')) {
          final path = request.url.path.split('/proof-of-delivery/').last;
          if (uploads.contains(path)) {
            return _json(request, {
              'statusCode': '409',
              'error': 'Duplicate',
              'message': 'The resource already exists',
            }, 400);
          }
          uploads.add(path);
          return _json(request, {'Key': path, 'Id': 'x'});
        }
        proofs.add(jsonDecode(request.body) as Map<String, dynamic>);
        if (loseNextAnswer) {
          loseNextAnswer = false;
          throw http.ClientException('Connection reset');
        }
        return _json(request, null);
      });
      await _signIn(client);
      return PodService(client: client);
    }

    Future<void> submit(PodService pod, {String officer = 'Aiman'}) =>
        pod.submitProofOfDelivery(
          convoyId: 'c1',
          receivedBy: officer,
          photoBytes: Uint8List.fromList([1]),
          signatureBytes: Uint8List.fromList([2]),
        );

    test('two taps save one proof', () async {
      final pod = await service();
      await Future.wait([submit(pod), submit(pod)]);
      expect(proofs, hasLength(1));
      expect(uploads, hasLength(2));
    });

    test(
      'a retry uses the same key and files, a changed form does not',
      () async {
        final pod = await service();
        loseNextAnswer = true;
        await expectLater(
          submit(pod),
          throwsA(
            isA<PodException>().having(
              (e) => e.error.kind,
              'kind',
              AppErrorKind.offline,
            ),
          ),
        );
        await submit(pod);
        expect(proofs, hasLength(2));
        expect(proofs[1], proofs[0]);
        expect(uploads, hasLength(2));

        await submit(pod, officer: 'Nurul');
        expect(
          proofs[2]['p_idempotency_key'],
          isNot(proofs[0]['p_idempotency_key']),
        );
      },
    );
  });
}
