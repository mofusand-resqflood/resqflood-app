import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/widgets/case_summary_card.dart';
import 'package:resqflood_app/models/rescue_case.dart';
 
RescueCase _case({
  String ref = 'CASE-101',
  String title = 'Family trapped on roof',
  String priority = 'P1',
  String status = 'pending',
  int headcount = 4,
  List<String> tags = const ['Elderly', 'Child'],
  String description = '',
  double? lat = 3.13900,
  double? lng = 101.68690,
  String source = 'app',
  bool duplicate = false,
}) {
  return RescueCase(
    id: 'id-$ref',
    caseRef: ref,
    title: title,
    priority: priority,
    status: status,
    latitude: lat,
    longitude: lng,
    isDuplicate: duplicate,
    isOfflineSync: source != 'app',
    source: source,
    createdAt: DateTime(2026, 12, 17, 9, 0),
    headcount: headcount,
    vulnerableTags: tags,
    description: description,
  );
}
 
Future<void> _pump(
  WidgetTester tester,
  RescueCase rescueCase, {
  VoidCallback? onDetails,
  Size size = const Size(800, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
 
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CaseSummaryCard(rescueCase: rescueCase, onDetails: onDetails),
        ),
      ),
    ),
  );
}
 
void main() {
  group('RQF-369 CaseSummaryCard', () {
    testWidgets('shows case id, priority, reason, location, headcount, zone, '
        'status and a Details button', (tester) async {
      await _pump(tester, _case());
 
      expect(find.text('CASE-101'), findsOneWidget);
      expect(find.text('CRITICAL'), findsOneWidget);
      expect(find.text('Family trapped on roof'), findsOneWidget);
      expect(find.text('REASON'), findsOneWidget);
      expect(find.text('Elderly'), findsOneWidget);
      expect(find.text('Child'), findsOneWidget);
      expect(find.text('3.13900, 101.68690'), findsOneWidget);
      expect(find.text('4 people'), findsOneWidget);
      expect(find.text('Zone'), findsOneWidget);
      expect(find.text('Not provided'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);
    });
 
    testWidgets('priority badge colours match P1 to P4', (tester) async {
      final expected = {
        'P1': ('CRITICAL', Colors.red),
        'P2': ('HIGH', Colors.orange),
        'P3': ('MEDIUM', Colors.blue),
        'P4': ('LOW', Colors.grey),
      };
 
      for (final entry in expected.entries) {
        await _pump(tester, _case(priority: entry.key));
        final label = entry.value.$1;
        final color = entry.value.$2;
        final text = tester.widget<Text>(find.text(label));
        expect(text.style?.color, color, reason: entry.key);
      }
    });
 
    testWidgets('status words are readable', (tester) async {
      final expected = {
        'pending': 'Pending',
        'assigned': 'Assigned',
        'on_the_way': 'En route',
        'in_progress': 'En route',
        'on_scene': 'On scene',
        'transporting': 'Transporting',
        'resolved': 'Resolved',
      };
 
      for (final entry in expected.entries) {
        await _pump(tester, _case(status: entry.key));
        expect(find.text(entry.value), findsOneWidget, reason: entry.key);
      }
    });
 
    testWidgets('reason uses the description, or says Not provided', (
      tester,
    ) async {
      await _pump(
        tester,
        _case(tags: const [], description: 'Water is at the second floor'),
      );
      expect(find.text('Water is at the second floor'), findsOneWidget);
 
      await _pump(tester, _case(tags: const [], description: ''));
      expect(find.text('Not provided'), findsNWidgets(2)); // reason and zone
    });
 
    testWidgets('one person is singular and missing GPS is explained', (
      tester,
    ) async {
      await _pump(tester, _case(headcount: 1, lat: null, lng: null));
 
      expect(find.text('1 person'), findsOneWidget);
      expect(find.text('Location not available'), findsOneWidget);
    });
 
    testWidgets('source tags show for SMS, offline sync and duplicates', (
      tester,
    ) async {
      await _pump(tester, _case(source: 'sms', duplicate: true));
 
      expect(find.text('SMS'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
    });
 
    testWidgets('Details button calls onDetails', (tester) async {
      var taps = 0;
      await _pump(tester, _case(), onDetails: () => taps++);
 
      await tester.tap(find.text('Details'));
      await tester.pump();
 
      expect(taps, 1);
    });
 
    testWidgets('long text on a small screen does not overflow', (
      tester,
    ) async {
      await _pump(
        tester,
        _case(
          title:
              'Elderly couple and three children trapped on the roof of a '
              'double storey house near the river bank, water rising fast',
          tags: const [
            'Elderly',
            'Child',
            'Disabled',
            'Pregnant',
            'Pets',
            'Needs wheelchair assistance and oxygen supply',
          ],
        ),
        size: const Size(320, 640),
      );
 
      expect(tester.takeException(), isNull);
      expect(find.text('Details'), findsOneWidget);
    });
  });
}
 