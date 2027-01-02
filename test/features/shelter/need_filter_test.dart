// RQF-415: each filter chip changes the area list and the map.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/needs/needs_screen.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/area_need_card.dart';
import 'package:resqflood_app/features/shelter/needs/widgets/demand_inundation_map.dart';
import 'package:resqflood_app/services/needs_service.dart';

Map<String, dynamic> _row(
  String id,
  String severity, {
  int water = 0,
  int infants = 0,
  int medical = 0,
}) => {
  'shelter_id': id,
  'destination_pps': 'PPS $id',
  'target_area': 'Area $id',
  'severity': severity,
  'need_medical': medical,
  'need_water': water,
  'infant_count': infants,
};

final _rows = [
  _row('a', 'critical'),
  _row('b', 'high', water: 5),
  _row('c', 'low', infants: 2),
  _row('d', 'moderate', medical: 3),
];

Future<void> _show(
  WidgetTester tester,
  List<Map<String, dynamic>> rows,
) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: NeedsScreen(
          needsService: NeedsService(rowLoader: (_) async => rows),
          showMapTiles: false,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _cards(WidgetTester tester) => tester
    .widgetList<AreaNeedCard>(find.byType(AreaNeedCard))
    .map((card) => card.need.id)
    .toList();

DemandInundationMap _map(WidgetTester tester) =>
    tester.widget(find.byType(DemandInundationMap));

void main() {
  testWidgets('each chip filters the list and the map', (tester) async {
    await _show(tester, _rows);

    final expected = {
      'Zone 1 (Critical)': ['a'],
      'Zone 2 (High Risk)': ['b'],
      'Potable Water': ['b'],
      'Infant Nutrition': ['c'],
      'Medical Triage': ['d'],
      'All Sectors': ['a', 'b', 'd', 'c'],
    };
    for (final entry in expected.entries) {
      await tester.tap(find.widgetWithText(ChoiceChip, entry.key));
      await tester.pumpAndSettle();

      expect(_cards(tester), unorderedEquals(entry.value), reason: entry.key);
      expect(
        _map(tester).areas.map((area) => area.id),
        unorderedEquals(entry.value),
        reason: entry.key,
      );
      expect(_map(tester).filterToAreas, entry.key != 'All Sectors');
    }
  });

  testWidgets('says so when no area matches', (tester) async {
    await _show(tester, [_row('a', 'low')]);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Potable Water'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('needs_no_filter_results')), findsOneWidget);
    expect(_cards(tester), isEmpty);
  });
}
