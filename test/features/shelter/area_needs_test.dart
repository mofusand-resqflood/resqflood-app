import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/needs/needs_screen.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/area_need_card.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/demand_inundation_map.dart';
import 'package:resqflood_app/models/aid_pledge.dart';
import 'package:resqflood_app/models/area_need.dart';
import 'package:resqflood_app/services/needs_service.dart';

Map<String, dynamic> _row({
  String id = 'shelter-1',
  String pps = 'SMK Shah Alam Shelter',
  String area = 'Shah Alam, Selangor',
  String severity = 'high',
  int evacuees = 120,
  int households = 10,
  Object? water = 0.4,
  String road = 'limited',
  int blocked = 2,
  num needFoodWater = 200,
  num suppliedFoodWater = 100,
  num needMedical = 0,
  num suppliedMedical = 0,
  num needBedding = 120,
  num suppliedBedding = 120,
  int? stockMatch = 75,
}) {
  return {
    'shelter_id': id,
    'destination_pps': pps,
    'target_area': area,
    'zone': null,
    'severity': severity,
    'evacuee_count': evacuees,
    'household_count': households,
    'water_level_m': water,
    'road_access': road,
    'blocked_road_count': blocked,
    'need_food_water': needFoodWater,
    'supplied_food_water': suppliedFoodWater,
    'need_medical': needMedical,
    'supplied_medical': suppliedMedical,
    'need_bedding': needBedding,
    'supplied_bedding': suppliedBedding,
    'stock_match_pct': stockMatch,
  };
}

NeedsService _serviceWith(List<Map<String, dynamic>> rows) =>
    NeedsService(rowLoader: (_) async => rows);

void main() {
  group('RQF-414 AreaNeed model', () {
    test('reads one row of the privacy view', () {
      final need = AreaNeed.fromRow(_row());

      expect(need.id, 'shelter-1');
      expect(need.destinationPps, 'SMK Shah Alam Shelter');
      expect(need.targetArea, 'Shah Alam, Selangor');
      expect(need.severity, 'high');
      expect(need.severityLabel, 'High');
      expect(need.evacueeCount, 120);
      expect(need.householdCount, 10);
      expect(need.waterLevelM, 0.4);
      expect(need.roadAccess, 'limited');
      expect(need.stockMatchPct, 75);
      expect(need.supply.length, 3);
      expect(need.supply.first.category, 'Food & Water');
      expect(need.supply.first.percent, 50);
      expect(need.supply[1].hasNeed, isFalse);
      expect(need.supply[1].ratio, isNull);
      expect(need.supply[2].percent, 100);
    });

    test('accepts numbers sent as text and a missing water reading', () {
      final need = AreaNeed.fromRow(
        _row(water: null, stockMatch: null)..['need_bedding'] = '50.000',
      );

      expect(need.waterLevelM, isNull);
      expect(need.stockMatchPct, isNull);
      expect(need.supply[2].needed, 50);
    });

    test('ignores personal fields even if a row ever contained them', () {
      final need = AreaNeed.fromRow({
        ..._row(),
        'full_name': 'Should Not Appear',
        'phone': '0123456789',
        'anonymous_code': 'abc',
      });

      expect(need.toString().contains('Should Not Appear'), isFalse);
      expect(need.destinationPps, 'SMK Shah Alam Shelter');
    });

    test('supply is capped at 100 percent', () {
      const bar = SupplyProgress(category: 'Medical', needed: 10, supplied: 50);
      expect(bar.ratio, 1.0);
      expect(bar.percent, 100);
    });

    test(
      'pledge prefill has the area selected and the most unmet category',
      () {
        final prefill = AreaNeed.fromRow(_row()).toPledgePrefill();

        expect(prefill.sourceLabel, 'Area Needs');
        expect(prefill.targetArea, 'Shah Alam, Selangor');
        expect(prefill.destinationPps, 'SMK Shah Alam Shelter');
        expect(prefill.category, 'Food & Water');
        expect(
          prefill.convoyRequirements,
          containsAll([
            AidPledge.convoy4wdHighClearance,
            AidPledge.convoyWaterproofWrap,
          ]),
        );
      },
    );

    test('a clear road and no water need no convoy requirement', () {
      final prefill = AreaNeed.fromRow(
        _row(road: 'clear', water: null, blocked: 0),
      ).toPledgePrefill();

      expect(prefill.convoyRequirements, isEmpty);
    });
  });

  group('RQF-414 NeedsService privacy', () {
    test('reads only the privacy view and only the allowed columns', () async {
      String? requested;
      final service = NeedsService(
        rowLoader: (columns) async {
          requested = columns;
          return [_row()];
        },
      );

      await service.getAreaNeeds();

      expect(NeedsService.viewName, 'area_need_summary');
      expect(requested, NeedsService.columns.join(','));
    });

    test(
      'no selected column can hold a name, phone number or household code',
      () {
        for (final column in NeedsService.columns) {
          for (final word in NeedsService.personalFieldWords) {
            expect(
              column.contains(word),
              isFalse,
              reason: 'Column $column looks personal ($word)',
            );
          }
        }
        expect(NeedsService.columns.contains('*'), isFalse);
      },
    );

    test('most severe area comes first, then the most evacuees', () async {
      final service = _serviceWith([
        _row(id: 'a', severity: 'low', evacuees: 500),
        _row(id: 'b', severity: 'critical', evacuees: 50),
        _row(id: 'c', severity: 'critical', evacuees: 200),
        _row(id: 'd', severity: 'high', evacuees: 90),
      ]);

      final needs = await service.getAreaNeeds();

      expect(needs.map((n) => n.id), ['c', 'b', 'd', 'a']);
    });
  });

  group('RQF-414 AreaNeedCard', () {
    Future<void> pumpCard(
      WidgetTester tester,
      AreaNeed need, {
      VoidCallback? onPledge,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AreaNeedCard(need: need, onPledge: onPledge ?? () {}),
            ),
          ),
        ),
      );
    }

    testWidgets('shows severity, people, water, road, bars and stock match', (
      tester,
    ) async {
      final need = AreaNeed.fromRow(_row(severity: 'critical'));
      await pumpCard(tester, need);

      expect(find.text('SMK Shah Alam Shelter'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      final peopleText = tester.widget<Text>(
        find.byKey(const Key('area_need_people_shelter-1')),
      );
      expect(peopleText.data, startsWith('120 evacuees'));
      expect(peopleText.data, endsWith('10 households'));
      expect(find.text('Water level: 0.4 m'), findsOneWidget);
      expect(find.text('Road access: Limited'), findsOneWidget);
      expect(find.text('Supply progress'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
      expect(find.text('100 of 200 (50%)'), findsOneWidget);
      expect(find.text('No need reported'), findsOneWidget);
      expect(find.text('Stock match: 75%'), findsOneWidget);
      expect(find.text('Offer Help'), findsOneWidget);
    });

    testWidgets('says so when there is no water reading or stock match', (
      tester,
    ) async {
      final need = AreaNeed.fromRow(
        _row(water: null, stockMatch: null, road: 'clear', blocked: 0),
      );
      await pumpCard(tester, need);

      expect(find.text('Water level: no recent reading'), findsOneWidget);
      expect(find.text('Road access: Clear'), findsOneWidget);
      expect(find.text('Stock match: not available'), findsOneWidget);
    });

    testWidgets('Offer Help calls the callback', (tester) async {
      var tapped = 0;
      final need = AreaNeed.fromRow(_row());
      await pumpCard(tester, need, onPledge: () => tapped++);

      await tester.tap(find.byKey(Key('needs_pledge_button_${need.id}')));

      expect(tapped, 1);
    });
  });

  group('RQF-414 NeedsScreen', () {
    Future<void> pumpScreen(WidgetTester tester, NeedsService service) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NeedsScreen(needsService: service)),
        ),
      );
    }

    testWidgets('lists the areas from the view', (tester) async {
      await pumpScreen(
        tester,
        _serviceWith([
          _row(id: 'a', pps: 'Dewan Klang', area: 'Klang, Selangor'),
          _row(id: 'b'),
        ]),
      );
      expect(find.byKey(const Key('needs_loading')), findsOneWidget);
      await tester.pumpAndSettle();

      expect(find.byType(AreaNeedCard), findsNWidgets(2));
      expect(find.text('Dewan Klang'), findsOneWidget);
    });

    testWidgets('Offer Help opens the pledge form with the area selected', (
      tester,
    ) async {
      await pumpScreen(tester, _serviceWith([_row()]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('needs_pledge_button_shelter-1')));
      await tester.pumpAndSettle();

      expect(find.text('Register New Aid Pledge'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Shah Alam, Selangor'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextFormField, 'SMK Shah Alam Shelter'),
        findsOneWidget,
      );
    });

    testWidgets('shows an error with a retry button when loading fails', (
      tester,
    ) async {
      var calls = 0;
      final service = NeedsService(
        rowLoader: (_) async {
          calls++;
          if (calls == 1) throw Exception('offline');
          return [_row()];
        },
      );
      await pumpScreen(tester, service);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('needs_error')), findsOneWidget);

      await tester.tap(find.byKey(const Key('needs_retry')));
      await tester.pumpAndSettle();

      expect(find.byType(AreaNeedCard), findsOneWidget);
    });

    testWidgets('shows an empty message when there are no areas', (
      tester,
    ) async {
      await pumpScreen(tester, _serviceWith(const []));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('needs_empty')), findsOneWidget);
    });
    testWidgets('filters cards and map by severity', (tester) async {
      await pumpScreen(
        tester,
        _serviceWith([
          _row(id: 'critical-1', pps: 'Critical Shelter', severity: 'critical'),
          _row(id: 'high-1', pps: 'High Shelter', severity: 'high'),
          _row(id: 'low-1', pps: 'Low Shelter', severity: 'low'),
        ]),
      );
      await tester.pumpAndSettle();

      DemandInundationMap currentMap() =>
          tester.widget<DemandInundationMap>(find.byType(DemandInundationMap));

      expect(find.byType(AreaNeedCard), findsNWidgets(3));
      expect(currentMap().areas.length, 3);

      await tester.tap(find.byKey(const Key('need_filter_zone_1')));
      await tester.pumpAndSettle();

      expect(find.byType(AreaNeedCard), findsOneWidget);
      expect(find.text('Critical Shelter'), findsOneWidget);
      expect(find.text('High Shelter'), findsNothing);
      expect(find.text('Low Shelter'), findsNothing);
      expect(currentMap().areas.map((area) => area.id), ['critical-1']);
      expect(currentMap().filterToAreas, isTrue);

      await tester.tap(find.byKey(const Key('need_filter_zone_2')));
      await tester.pumpAndSettle();

      expect(find.byType(AreaNeedCard), findsOneWidget);
      expect(find.text('High Shelter'), findsOneWidget);
      expect(currentMap().areas.map((area) => area.id), ['high-1']);

      await tester.tap(find.byKey(const Key('need_filter_all')));
      await tester.pumpAndSettle();

      expect(find.byType(AreaNeedCard), findsNWidgets(3));
      expect(currentMap().areas.length, 3);
    });

    testWidgets('shows a message when a filter has no matching areas', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        _serviceWith([_row(id: 'low-1', severity: 'low')]),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('need_filter_zone_1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('needs_no_filter_results')), findsOneWidget);
      expect(find.byType(AreaNeedCard), findsNothing);

      final map = tester.widget<DemandInundationMap>(
        find.byType(DemandInundationMap),
      );
      expect(map.areas, isEmpty);
    });

    testWidgets('keeps unsupported category filters disabled', (tester) async {
      await pumpScreen(tester, _serviceWith([_row()]));
      await tester.pumpAndSettle();

      for (final key in [
        'need_filter_potable_water',
        'need_filter_infant_nutrition',
        'need_filter_medical_triage',
      ]) {
        final chip = tester.widget<ChoiceChip>(find.byKey(Key(key)));
        expect(chip.onSelected, isNull, reason: '$key should be disabled');
      }
    });
  });
}
