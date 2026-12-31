// RQF-450: airplane mode and old information, for all three roles.
import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/core/app_error.dart';
import 'package:resqflood_app/core/last_updated_label.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/blocked_roads_list.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/open_shelters_list.dart';
import 'package:resqflood_app/features/resident/tracking/widgets/live_eta_map.dart';
import 'package:resqflood_app/features/responder/home/widgets/current_mission_card.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/checkin_actions_bar.dart';
import 'package:resqflood_app/features/shelter/home/widgets/summary_metrics_grid.dart';
import 'package:resqflood_app/features/shelter/occupancy/occupancy_sheet.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/household.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/models/sos_request.dart';
import 'package:resqflood_app/services/blocked_road_service.dart';
import 'package:resqflood_app/services/dashboard_metrics_service.dart';
import 'package:resqflood_app/services/local_database.dart';
import 'package:resqflood_app/services/location_broadcast_service.dart';
import 'package:resqflood_app/services/mission_service.dart';
import 'package:resqflood_app/services/nearby_service.dart';
import 'package:resqflood_app/services/occupancy_service.dart';
import 'package:resqflood_app/services/session_service.dart';
import 'package:resqflood_app/services/session_work.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Phone extends ConnectivityPlatform {
  final _changes = StreamController<List<ConnectivityResult>>.broadcast();
  ConnectivityResult now = ConnectivityResult.wifi;

  void airplaneMode() {
    now = ConnectivityResult.none;
    _changes.add([now]);
  }

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [now];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _changes.stream;
}

final _hall = Shelter(
  id: 's1',
  name: 'Dewan A',
  address: 'Address',
  latitude: 3,
  longitude: 101,
  capacity: 100,
  currentOccupancy: 84,
  status: 'open',
);

class _Nearby extends NearbyService {
  _Nearby({this.offline = false});
  final bool offline;

  @override
  Stream<List<Shelter>> getOpenShelters() =>
      offline ? Stream.error(StateError('offline')) : Stream.value([_hall]);

  @override
  Future<List<Shelter>> getCachedShelters() async => [_hall];
}

class _Roads extends BlockedRoadService {
  @override
  Stream<List<BlockedRoad>> getVerifiedRoads() =>
      Stream.error(StateError('offline'));
}

class _NoSignalMission implements MissionStatusBackend {
  @override
  Future<Map<String, dynamic>?> fetchCurrentMission({String? requestId}) =>
      throw TimeoutException('offline');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SavedOccupancy extends OccupancyService {
  _SavedOccupancy(this.snapshot);
  final OccupancySnapshot snapshot;

  @override
  Future<OccupancySnapshot> getSnapshot() async => snapshot;

  @override
  Future<VulnerabilitySummary> getVulnerabilitySummary() async =>
      throw StateError('offline');
}

String _ago(Duration age) =>
    DateTime.now().subtract(age).toUtc().toIso8601String();

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late ConnectivityPlatform original;
  late _Phone phone;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    original = ConnectivityPlatform.instance;
    ConnectivityPlatform.instance = phone = _Phone();
  });
  tearDown(() => ConnectivityPlatform.instance = original);

  group('RQF-450 Last Updated label', () {
    test('relative times', () {
      final now = DateTime(2026, 12, 29, 12);
      String text(Duration age) => relativeTime(now.subtract(age), now: now);
      expect(text(const Duration(seconds: 59)), 'just now');
      expect(text(const Duration(minutes: 5)), '5 min ago');
      expect(text(const Duration(minutes: 119)), '1 h ago');
      expect(text(const Duration(hours: 25)), '1 day ago');
      expect(text(const Duration(days: 3)), '3 days ago');
      expect(text(const Duration(minutes: -5)), 'just now');
    });

    testWidgets('is hidden while fresh, then counts on when stale', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 29, 12);
      await _pump(
        tester,
        LastUpdatedLabel(
          updatedAt: now,
          staleAfter: const Duration(minutes: 10),
          clock: () => now,
        ),
      );
      expect(find.textContaining('Last updated'), findsNothing);

      now = now.add(const Duration(minutes: 11));
      await tester.pump(const Duration(seconds: 30));
      expect(
        find.text('Last updated 11 min ago. It may be out of date.'),
        findsOneWidget,
      );
    });
  });

  group('RQF-450 Resident', () {
    testWidgets('airplane mode marks a live shelter list', (tester) async {
      await _pump(tester, OpenSheltersList(nearbyService: _Nearby()));
      expect(find.textContaining('Last updated'), findsNothing);

      phone.airplaneMode();
      await tester.pumpAndSettle();
      expect(find.text('Offline. Last updated just now'), findsOneWidget);
    });

    testWidgets('a saved shelter list shows its age', (tester) async {
      SharedPreferences.setMockInitialValues({
        'resident_last_shelters_at': _ago(const Duration(hours: 2)),
      });
      await _pump(
        tester,
        OpenSheltersList(nearbyService: _Nearby(offline: true)),
      );
      expect(find.text('84/100'), findsOneWidget);
      expect(find.text('Offline. Last updated 2 h ago'), findsOneWidget);
    });

    testWidgets('saved blocked roads show their age', (tester) async {
      SharedPreferences.setMockInitialValues({
        'resident_last_blocked_roads': jsonEncode({
          'updated_at': _ago(const Duration(minutes: 20)),
          'roads': [
            {'id': 'r1', 'road_name': 'Jalan Kebun', 'status': 'verified'},
          ],
        }),
      });
      await _pump(tester, BlockedRoadsList(blockedRoadService: _Roads()));
      expect(find.text('Jalan Kebun'), findsOneWidget);
      expect(find.text('Offline. Last updated 20 min ago'), findsOneWidget);
    });

    test(
      'the road list is saved and read again, and deleted at sign-out',
      () async {
        await BlockedRoadCache.save(SessionWork.generation, [
          BlockedRoad(
            id: 'r1',
            roadName: 'Jalan Kebun',
            note: 'Deep',
            latitude: 3,
            longitude: 101,
            status: 'verified',
          ),
        ]);
        final saved = await BlockedRoadCache.read();
        expect(saved!.roads.single.roadName, 'Jalan Kebun');
        expect(relativeTime(saved.updatedAt), 'just now');

        for (final key in [
          'resident_last_blocked_roads',
          'resident_last_shelters_at',
          'rqf.shelter.occupancy.u1',
          'rqf.shelter.snapshot.u1',
        ]) {
          expect(SessionService.isAccountCacheKey(key), isTrue, reason: key);
        }
      },
    );

    testWidgets('the offline ETA shows its age', (tester) async {
      final now = DateTime(2026, 12, 29, 12);
      await _pump(
        tester,
        LiveEtaMap(
          request: SosRequest(
            id: 'r1',
            emergencyType: 'Evacuation',
            description: '',
            location: '',
            peopleAffected: 1,
            medicalEmergency: false,
            createdAt: now,
            status: 'on_the_way',
            lastKnownEtaMinutes: 12,
            isCached: true,
            lastConfirmedAt: now.subtract(const Duration(minutes: 8)),
          ),
          showTiles: false,
          now: now,
        ),
      );
      expect(find.text('Last-known ETA: 12 min'), findsOneWidget);
      expect(
        find.text('Offline. Last updated 8 min ago (11:52).'),
        findsOneWidget,
      );
    });
  });

  testWidgets('RQF-450 First Responder: the saved mission ETA shows its age', (
    tester,
  ) async {
    await _pump(
      tester,
      CurrentMissionCard(
        broadcastService: LocationBroadcastService(),
        missionService: MissionService(backend: _NoSignalMission()),
        cachedMissionLoader: (_) async => {
          'id': 'case-1',
          'status': 'assigned',
          'last_known_eta_minutes': 9,
          LocalDatabase.caseCachedAtKey: _ago(const Duration(minutes: 40)),
        },
      ),
    );
    expect(find.text('About 9 min'), findsOneWidget);
    expect(find.text('Offline. Last updated 40 min ago'), findsOneWidget);
  });

  group('RQF-450 Shelter Manager', () {
    testWidgets('the last known occupancy shows its age', (tester) async {
      final full = Shelter.fromJson({
        ..._hall.toJson(),
        'current_occupancy': 100,
        'status': 'full',
      });
      await _pump(
        tester,
        CheckinActionsBar(
          shelter: null,
          lastKnown: (
            shelter: full,
            updatedAt: DateTime.now().subtract(const Duration(minutes: 30)),
          ),
          household: const Household(code: 'HH-1001', peopleCount: 3),
          onCheckIn: () {},
          onCheckOut: () {},
          onFlagNeed: () {},
        ),
      );
      expect(find.text('Last known occupancy: 100 / 100'), findsOneWidget);
      expect(find.textContaining('Last updated 30 min ago'), findsOneWidget);
      // An old "full" must not block a check-in. The server decides.
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(const Key('check_in_button')))
            .enabled,
        isTrue,
      );
    });

    testWidgets('the saved occupancy report shows its age', (tester) async {
      final now = DateTime.now();
      final live = OccupancySnapshot(
        shelterName: 'Dewan A',
        capacity: 100,
        currentOccupancy: 84,
        arrivalsLast24Hours: 3,
        hourlyArrivals: [
          for (var i = 0; i < 24; i++)
            HourlyArrival(
              hour: now.subtract(Duration(hours: 23 - i)),
              peopleCount: i == 0 ? 3 : 0,
            ),
        ],
        updatedAt: now.subtract(const Duration(hours: 3)),
      );
      final saved = OccupancySnapshot.fromCache(
        jsonDecode(jsonEncode(live.toJson())) as Map<String, dynamic>,
      );
      expect(saved.isCached, isTrue);
      expect(saved.hourlyArrivals, hasLength(24));

      await _pump(tester, OccupancySheet(service: _SavedOccupancy(saved)));
      expect(find.text('84'), findsOneWidget);
      expect(find.text('Offline. Last updated 3 h ago'), findsOneWidget);
    });

    testWidgets('airplane mode marks Shelter Space on Home', (tester) async {
      final service = DashboardMetricsService(
        shelterResolver: () async => 's1',
        tableStream: (table) =>
            Stream.value(table == 'shelters' ? [_hall.toJson()] : const []),
      );
      await _pump(tester, SummaryMetricsGrid(service: service));
      expect(find.text('16 beds left'), findsOneWidget);
      expect(find.textContaining('Last updated'), findsNothing);

      phone.airplaneMode();
      await tester.pumpAndSettle();
      expect(find.text('Offline. Last updated just now'), findsOneWidget);
    });
  });

  group('RQF-450 error words', () {
    test('each error gets the right kind', () {
      AppErrorKind kind(Object error) => AppError.from(error).kind;

      expect(kind(TimeoutException('x')), AppErrorKind.timeout);
      expect(
        kind(const PostgrestException(message: 'x', code: '57014')),
        AppErrorKind.timeout,
      );
      expect(
        kind(Exception('SocketException: Failed host lookup')),
        AppErrorKind.offline,
      );
      expect(kind(AuthRetryableFetchException()), AppErrorKind.offline);
      expect(kind(const AuthException('expired')), AppErrorKind.permission);
      expect(
        kind(const StorageException('no', statusCode: '403')),
        AppErrorKind.permission,
      );
      expect(
        kind(
          const PostgrestException(
            message: 'You are not authorised to manage this shelter',
            code: 'P0001',
          ),
        ),
        AppErrorKind.permission,
      );
      expect(
        kind(
          const PostgrestException(
            message:
                'This shelter is currently full and cannot accept '
                'check-ins',
            code: 'P0001',
          ),
        ),
        AppErrorKind.capacity,
      );
      expect(kind(StateError('x')), AppErrorKind.other);
    });

    test('technical text is hidden, messages of the app are kept', () {
      expect(
        AppError.from(
          const PostgrestException(message: 'relation "x"', code: '42P01'),
          fallback: 'Try again.',
        ).message,
        'Try again.',
      );
      expect(
        AppError.from(
          const PostgrestException(
            message: 'This household is not checked in',
            code: 'P0001',
          ),
        ).message,
        'This household is not checked in',
      );
    });
  });
}
