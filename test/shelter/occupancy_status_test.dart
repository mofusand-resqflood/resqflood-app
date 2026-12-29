// ResQFlood | Shelter Manager | Testing: occupancy, status, flag need (RQF-431)
//
// The 85% and 100% rule itself runs in the database. It is tested in
// supabase/tests/rqf431_occupancy.sql. This file tests what the app does with
// the result.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resqflood_app/features/resident/nearby/widgets/open_shelters_list.dart';
import 'package:resqflood_app/features/responder/home/widgets/mini_operational_map.dart';
import 'package:resqflood_app/features/responder/maps/widgets/nearby_shelters_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/shelter_checkin_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/checkin_actions_bar.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/flag_need_sheet.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/qr_scanner_view.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/demand_inundation_map.dart';
import 'package:resqflood_app/models/area_need.dart';
import 'package:resqflood_app/models/household.dart';
import 'package:resqflood_app/models/live_alert.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/models/urgent_need.dart';
import 'package:resqflood_app/services/household_service.dart';
import 'package:resqflood_app/services/live_alerts_service.dart';
import 'package:resqflood_app/services/nearby_service.dart';
import 'package:resqflood_app/services/occupancy_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Shelter _shelter(int occupied, String status, {int capacity = 100}) => Shelter(
  id: 'shelter-$occupied',
  name: 'Shelter $occupied',
  address: 'Address',
  latitude: 3.07,
  longitude: 101.51,
  capacity: capacity,
  currentOccupancy: occupied,
  status: status,
  distance: 1000,
);

final _open = _shelter(84, 'open');
final _nearlyFull = _shelter(85, 'nearly_full');
final _full = _shelter(100, 'full');

Household _household({int people = 4, bool inside = false}) =>
    Household(code: 'HH-8402', peopleCount: people, alreadyCheckedIn: inside);

class _FakeHouseholds extends HouseholdService {
  bool inside = false;

  @override
  Future<Household> findByCode(String code) async => _household(inside: inside);

  @override
  Future<List<String>> getPendingScans() async => [];

  @override
  Future<void> removePendingScan(String code) async {}
}

class _FakeOccupancy extends OccupancyService {
  final live = StreamController<Shelter?>();
  final calls = <String>[];
  Object? error;

  OccupancyChange _change(String call, int occupied, String status) {
    calls.add(call);
    if (error != null) throw error!;
    return OccupancyChange(
      peopleCount: 4,
      currentOccupancy: occupied,
      capacity: 100,
      status: status,
    );
  }

  @override
  Stream<Shelter?> watchMyShelter() => live.stream;

  @override
  Future<OccupancyChange> checkIn(String householdCode) async =>
      _change('in $householdCode', 88, 'nearly_full');

  @override
  Future<OccupancyChange> checkOut(String householdCode) async =>
      _change('out $householdCode', 84, 'open');

  @override
  Future<void> broadcastUrgentNeed({
    required UrgentNeedType type,
    int? peopleCount,
    String details = '',
  }) async {
    calls.add('need ${type.value} $peopleCount $details');
    if (error != null) throw error!;
  }
}

class _FakeNearby extends NearbyService {
  @override
  Stream<List<Shelter>> getOpenShelters() =>
      Stream.value([_open, _nearlyFull, _full]);
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(360, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pump();
}

bool _enabled(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled;

Color? _colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.color;

void main() {
  group('RQF-431 OccupancyService', () {
    late List<(String, Map<String, dynamic>)> requests;

    OccupancyService service(http.Response Function() answer) {
      requests = [];
      final client = SupabaseClient(
        'https://example.test',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add((
            request.url.path.split('/').last,
            jsonDecode(request.body) as Map<String, dynamic>,
          ));
          final response = answer();
          return http.Response(
            response.body,
            response.statusCode,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      return OccupancyService(client: client);
    }

    http.Response saved(int occupied, String status) => http.Response(
      jsonEncode({
        'people_count': 4,
        'current_occupancy': occupied,
        'capacity': 100,
        'status': status,
      }),
      200,
    );

    test('checkIn and checkOut each make one database call', () async {
      var occupancy = service(() => saved(85, 'nearly_full'));
      var change = await occupancy.checkIn('HH-8402');
      expect(requests.single.$1, 'check_in_household');
      // RQF-450: every call also has an idempotency key.
      expect(requests.single.$2, {
        'p_code': 'HH-8402',
        'p_idempotency_key': isA<String>(),
      });
      expect(change.currentOccupancy, 85);
      expect(change.status, 'nearly_full');

      occupancy = service(() => saved(81, 'open'));
      change = await occupancy.checkOut('HH-8402');
      expect(requests.single.$1, 'check_out_household');
      expect(change.currentOccupancy, 81);
      expect(change.status, 'open');
    });

    test('a refused check-in is an error, not a success', () async {
      final occupancy = service(
        () => http.Response(
          jsonEncode({'message': 'Shelter capacity would be exceeded.'}),
          400,
        ),
      );
      await expectLater(
        occupancy.checkIn('HH-8402'),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('broadcastUrgentNeed sends the need', () async {
      final occupancy = service(() => http.Response('"id-1"', 200));
      await occupancy.broadcastUrgentNeed(
        type: UrgentNeedType.medical,
        peopleCount: 3,
        details: 'Insulin',
      );
      expect(requests.single.$1, 'broadcast_urgent_need');
      expect(requests.single.$2, {
        'p_need_type': 'medical',
        'p_people_count': 3,
        'p_details': 'Insulin',
      });
    });
  });

  group('RQF-431 actions bar', () {
    Future<void> pumpBar(
      WidgetTester tester, {
      Shelter? shelter,
      Household? household,
    }) => _pump(
      tester,
      CheckinActionsBar(
        shelter: shelter,
        household: household,
        onCheckIn: () {},
        onCheckOut: () {},
        onFlagNeed: () {},
      ),
    );

    testWidgets('only the right button works', (tester) async {
      await pumpBar(tester, shelter: _open);
      expect(_enabled(tester, 'check_in_button'), isFalse);
      expect(_enabled(tester, 'check_out_button'), isFalse);
      expect(_enabled(tester, 'flag_need_button'), isTrue);

      await pumpBar(tester, shelter: _open, household: _household());
      expect(_enabled(tester, 'check_in_button'), isTrue);
      expect(_enabled(tester, 'check_out_button'), isFalse);

      await pumpBar(
        tester,
        shelter: _full,
        household: _household(inside: true),
      );
      expect(_enabled(tester, 'check_in_button'), isFalse);
      expect(_enabled(tester, 'check_out_button'), isTrue);
    });

    testWidgets('check-in stops at the capacity', (tester) async {
      await pumpBar(
        tester,
        shelter: _nearlyFull,
        household: _household(people: 15),
      );
      expect(_enabled(tester, 'check_in_button'), isTrue);

      await pumpBar(
        tester,
        shelter: _nearlyFull,
        household: _household(people: 16),
      );
      expect(_enabled(tester, 'check_in_button'), isFalse);
      expect(
        find.text('Only 15 places are left for 16 people.'),
        findsOneWidget,
      );

      await pumpBar(tester, shelter: _full, household: _household());
      expect(_enabled(tester, 'check_in_button'), isFalse);
      expect(find.text('This shelter is full.'), findsOneWidget);

      // Capacity 0 means that no limit is set.
      await pumpBar(
        tester,
        shelter: _shelter(500, 'open', capacity: 0),
        household: _household(),
      );
      expect(_enabled(tester, 'check_in_button'), isTrue);
    });
  });

  group('RQF-431 check-in screen', () {
    late _FakeHouseholds households;
    late _FakeOccupancy occupancy;

    Future<void> openAndScan(WidgetTester tester) async {
      await _pump(
        tester,
        ShelterCheckinSheet(
          householdService: households,
          occupancyService: occupancy,
        ),
      );
      await tester
          .widget<QrScannerView>(find.byType(QrScannerView))
          .onScanned('HH-8402');
      await tester.pump();
    }

    setUp(() {
      households = _FakeHouseholds();
      occupancy = _FakeOccupancy();
    });

    testWidgets('checks in, and the live occupancy follows', (tester) async {
      await openAndScan(tester);
      occupancy.live.add(_open);
      await tester.pumpAndSettle();
      expect(find.text('Occupancy: 84 / 100'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);

      await tester.tap(find.byKey(const Key('check_in_button')));
      await tester.pumpAndSettle();
      expect(occupancy.calls, ['in HH-8402']);
      expect(
        find.textContaining('People in the shelter now: 88'),
        findsOneWidget,
      );

      occupancy.live.add(_shelter(88, 'nearly_full'));
      await tester.pumpAndSettle();
      expect(find.text('Occupancy: 88 / 100'), findsOneWidget);
      expect(find.text('Nearly Full'), findsOneWidget);

      // A lost connection must not leave an old count on the screen.
      occupancy.live.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('live_occupancy')), findsNothing);
    });

    testWidgets('checks out a household that is inside', (tester) async {
      households.inside = true;
      await openAndScan(tester);
      await tester.tap(find.byKey(const Key('check_out_button')));
      await tester.pumpAndSettle();

      expect(occupancy.calls, ['out HH-8402']);
      expect(
        find.textContaining('Check-out completed successfully'),
        findsOneWidget,
      );
    });

    testWidgets('shows why the database refused', (tester) async {
      occupancy.error = const PostgrestException(
        message: 'Shelter capacity would be exceeded. Available places: 2',
      );
      await openAndScan(tester);
      await tester.tap(find.byKey(const Key('check_in_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Available places: 2'), findsOneWidget);
      expect(find.textContaining('completed successfully'), findsNothing);
    });
  });

  group('RQF-431 flag need', () {
    late _FakeOccupancy occupancy;

    Future<List<bool?>> openSheet(WidgetTester tester) async {
      final results = <bool?>[];
      occupancy = _FakeOccupancy();
      await _pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                results.add(await FlagNeedSheet.show(context, occupancy)),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return results;
    }

    Future<void> send(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('broadcast_need_button')));
      await tester.pumpAndSettle();
    }

    testWidgets('sends the need to Command', (tester) async {
      final results = await openSheet(tester);
      await send(tester);
      expect(find.text('Choose what is needed.'), findsOneWidget);
      expect(occupancy.calls, isEmpty);

      await tester.tap(find.byKey(const Key('need_type_medical')));
      await tester.enterText(find.byKey(const Key('need_people_field')), '3');
      await tester.enterText(
        find.byKey(const Key('need_details_field')),
        'Insulin',
      );
      await send(tester);

      expect(occupancy.calls, ['need medical 3 Insulin']);
      expect(results, [true]);
    });

    testWidgets('keeps the form when sending fails', (tester) async {
      final results = await openSheet(tester);
      occupancy.error = Exception('Failed host lookup');
      await tester.tap(find.byKey(const Key('need_type_medical')));
      await tester.enterText(
        find.byKey(const Key('need_details_field')),
        'Insulin',
      );
      await send(tester);

      expect(results, isEmpty);
      expect(find.text('Insulin'), findsOneWidget);
      expect(find.byKey(const Key('flag_need_error')), findsOneWidget);
    });

    test('Command sees it in Live Alerts', () async {
      final now = DateTime.utc(2026, 12, 25, 8);
      final alerts = await LiveAlertsService(
        caseUpdates: Stream.value(const []),
        roadReports: Stream.value(const []),
        panicAlerts: Stream.value(const []),
        queuedItems: Stream.value(const []),
        urgentNeeds: Stream.value([
          {
            'id': 'n1',
            'shelter_name': 'Dewan A',
            'need_type': 'medical',
            'people_count': 3,
            'details': 'Insulin',
            'created_at': now.toIso8601String(),
          },
        ]),
        now: () => now,
      ).watch().firstWhere((list) => list.isNotEmpty);

      expect(alerts.single.type, LiveAlertType.urgentNeed);
      expect(alerts.single.title, 'Urgent need: Medical help');
      expect(alerts.single.message, 'Dewan A · 3 people · Insulin');
    });
  });

  group('RQF-431 status for every role', () {
    testWidgets('Resident list', (tester) async {
      await _pump(
        tester,
        SingleChildScrollView(
          child: OpenSheltersList(nearbyService: _FakeNearby()),
        ),
      );
      await tester.pump();
      expect(_colorOf(tester, 'Open'), _open.statusColor);
      expect(_colorOf(tester, 'Nearly Full'), _nearlyFull.statusColor);
      expect(_colorOf(tester, 'Full'), _full.statusColor);
    });

    testWidgets('First Responder list', (tester) async {
      await _pump(
        tester,
        NearbySheltersSheet(
          loadShelters: () async => [_open, _nearlyFull, _full],
        ),
      );
      await tester.pump();
      expect(_colorOf(tester, 'Open'), _open.statusColor);
      expect(_colorOf(tester, 'Nearly Full'), _nearlyFull.statusColor);
      expect(_colorOf(tester, 'Full'), _full.statusColor);
    });

    testWidgets('First Responder map', (tester) async {
      await _pump(
        tester,
        SingleChildScrollView(
          child: MiniOperationalMap(
            data: MiniOperationalMapData(ppsLocations: [_nearlyFull, _full]),
            showTiles: false,
          ),
        ),
      );
      expect(find.byTooltip(RegExp(r'\(Nearly Full\)')), findsOneWidget);
      expect(find.byTooltip(RegExp(r'\(Full\)')), findsOneWidget);
    });

    testWidgets('Shelter Manager map', (tester) async {
      final zones = await tester.runAsync(FloodZoneData.loadSample);
      await _pump(
        tester,
        SingleChildScrollView(
          child: DemandInundationMap(
            areas: [
              AreaNeed.fromRow({
                'shelter_id': zones!.sectors.first.shelterId,
                'shelter_status': 'nearly_full',
              }),
            ],
            onAreaSelected: (_) {},
            loadZones: () async => zones,
            showTiles: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nearly Full'), findsOneWidget);
    });
  });
}
