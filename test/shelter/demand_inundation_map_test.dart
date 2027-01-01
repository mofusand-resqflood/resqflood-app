// RQF-416: demand and inundation map, tested with the 4 sample sectors.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/needs/needs_screen.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/demand_inundation_map.dart';
import 'package:resqflood_app/models/area_need.dart';
import 'package:resqflood_app/services/needs_service.dart';

const _klang = '20000000-0000-4000-8000-000000000002';
const _shahAlam = '20000000-0000-4000-8000-000000000001';
const _seksyen7 = '5e1e0000-0000-4000-8000-000000000001';
const _petalingJaya = '20000000-0000-4000-8000-000000000003';

Map<String, dynamic> _row(String id, String name, String severity, int? match) {
  return {
    'shelter_id': id,
    'destination_pps': name,
    'target_area': '$name area',
    'severity': severity,
    'stock_match_pct': match,
  };
}

final _rows = [
  _row(_klang, 'Dewan Klang', 'critical', 0),
  _row(_shahAlam, 'SMK Shah Alam Shelter', 'high', 62),
  _row(_seksyen7, 'SMK Seksyen 7', 'high', 100),
  _row(_petalingJaya, 'PJ Community Hall', 'moderate', null),
];

Finder _pin(String sector) => find.byKey(ValueKey('sector_pin_$sector'));

Finder _pinText(String sector, String text) =>
    find.descendant(of: _pin(sector), matching: find.text(text));

void _useSmallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(600, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RQF-416 sample flood zone GeoJSON', () {
    test('has 4 closed zones, each with its own area and pin inside', () async {
      final data = await FloodZoneData.loadSample();

      expect(data.isSample, isTrue);
      expect(data.sectors.length, 4);
      expect(data.sectors.map((s) => s.shelterId).toSet(), {
        _klang,
        _shahAlam,
        _seksyen7,
        _petalingJaya,
      });
      expect(
        data.sectors.map((s) => s.severity).toSet(),
        FloodSeverity.values.toSet(),
      );
      for (final sector in data.sectors) {
        expect(sector.points.length, greaterThanOrEqualTo(4));
        expect(sector.points.first, sector.points.last);
        expect(
          LatLngBounds.fromPoints(sector.points).contains(sector.pin),
          isTrue,
          reason: sector.name,
        );
      }
    });

    test('an unknown severity is rejected, not guessed', () {
      expect(() => FloodSeverity.parse('unknown'), throwsFormatException);
    });
  });

  group('RQF-416 DemandInundationMap', () {
    Future<void> pumpMap(
      WidgetTester tester, {
      List<Map<String, dynamic>>? rows,
      Future<FloodZoneData> Function() loadZones = FloodZoneData.loadSample,
      ValueChanged<AreaNeed>? onAreaSelected,
    }) async {
      _useSmallScreen(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DemandInundationMap(
              areas: (rows ?? _rows).map(AreaNeed.fromRow).toList(),
              onAreaSelected: onAreaSelected ?? (_) {},
              loadZones: loadZones,
              showTiles: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('colours the 4 zones by severity', (tester) async {
      await pumpMap(tester);

      final layer = tester.widget<PolygonLayer>(
        find.byWidgetPredicate((widget) => widget is PolygonLayer),
      );
      expect(layer.polygons.map((p) => p.borderColor), [
        FloodSeverity.critical.color,
        FloodSeverity.high.color,
        FloodSeverity.high.color,
        FloodSeverity.moderate.color,
      ]);
      expect(find.text('Critical flood zone'), findsOneWidget);
      expect(find.text('High flood zone'), findsOneWidget);
      expect(find.text('Moderate flood zone'), findsOneWidget);
      expect(find.byKey(const Key('demand_map_sample_badge')), findsOneWidget);
    });

    testWidgets('each pin shows the stock match of its area', (tester) async {
      await pumpMap(tester);

      expect(_pinText('sector-a', '0%'), findsOneWidget);
      expect(_pinText('sector-b', '62%'), findsOneWidget);
      expect(_pinText('sector-c', '100%'), findsOneWidget);
      expect(_pinText('sector-d', 'N/A'), findsOneWidget);
    });

    testWidgets('each of the 4 pins selects its own area', (tester) async {
      final selected = <String>[];
      await pumpMap(tester, onAreaSelected: (area) => selected.add(area.id));

      for (final sector in ['sector-a', 'sector-b', 'sector-c', 'sector-d']) {
        await tester.tap(_pin(sector));
        await tester.pumpAndSettle();
      }

      expect(selected, [_klang, _shahAlam, _seksyen7, _petalingJaya]);
    });

    testWidgets('a pin without an open area says so', (tester) async {
      var calls = 0;
      await pumpMap(tester, rows: const [], onAreaSelected: (_) => calls++);

      await tester.tap(_pin('sector-a'));
      await tester.pumpAndSettle();

      expect(calls, 0);
      expect(
        find.text('Sector A - Klang has no open area to show.'),
        findsOneWidget,
      );
    });

    testWidgets('shows a message when the zones cannot load', (tester) async {
      await pumpMap(
        tester,
        loadZones: () async => throw const FormatException('bad file'),
      );

      expect(find.byKey(const Key('demand_map_error')), findsOneWidget);
    });
  });

  group('RQF-416 NeedsScreen', () {
    testWidgets('tapping a pin scrolls to and highlights its area card', (
      tester,
    ) async {
      _useSmallScreen(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NeedsScreen(
              needsService: NeedsService(rowLoader: (_) async => _rows),
              showMapTiles: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final card = find.byKey(const Key('area_need_card_$_seksyen7'));
      final other = find.byKey(const Key('area_need_card_$_klang'));
      expect(tester.getTopLeft(card).dy, greaterThan(700));

      await tester.tap(_pin('sector-c'));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(card).dy, inInclusiveRange(0, 350));
      ShapeBorder? shape(Finder finder) =>
          CardTheme.of(tester.element(finder)).shape;
      expect(shape(card), isA<RoundedRectangleBorder>());
      expect((shape(card)! as RoundedRectangleBorder).side.width, 3);
      expect(shape(other), isNull);
    });
  });
}
