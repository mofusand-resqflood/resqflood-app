import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/widgets/case_timeline.dart';
import 'package:resqflood_app/models/case_update.dart';

Map<String, dynamic> _row(
  String id,
  String message,
  String type,
  String role,
  String name,
  DateTime at, {
  String? status,
}) {
  return {
    'id': id,
    'case_id': 'case-1',
    'message': message,
    'update_type': type,
    'status': status,
    'actor_name': name,
    'actor_role': role,
    'created_at': at.toUtc().toIso8601String(),
  };
}

Future<void> _pump(
  WidgetTester tester,
  Stream<List<Map<String, dynamic>>> stream,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CaseTimeline(caseId: 'case-1', updatesStream: stream),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  final today = DateTime.now();
  DateTime at(int h, int m) =>
      DateTime(today.year, today.month, today.day, h, m);

  group('RQF-374 CaseTimeline', () {
    testWidgets('lists all 5 updates with time and who did it', (tester) async {
      final rows = [
        _row(
          '1',
          'Case received',
          'status',
          'dispatcher',
          'Dispatcher Aina',
          at(10, 5),
          status: 'pending',
        ),
        _row(
          '2',
          'Team assigned',
          'status',
          'team_lead',
          'Lead Hassan',
          at(10, 12),
          status: 'assigned',
        ),
        _row(
          '3',
          'Heading to the location',
          'status',
          'field_responder',
          'Responder Lim',
          at(10, 20),
          status: 'in_progress',
        ),
        _row(
          '4',
          'Water rising rapidly',
          'resident',
          'resident',
          'Nur Aisyah',
          at(10, 42),
        ),
        _row(
          '5',
          'On scene',
          'status',
          'first_responder',
          'Responder Lim',
          at(10, 55),
          status: 'on_scene',
        ),
      ];

      await _pump(tester, Stream.value(rows));

      expect(find.text('Case received'), findsOneWidget);
      expect(find.text('Team assigned'), findsOneWidget);
      expect(find.text('Heading to the location'), findsOneWidget);
      expect(find.text('Water rising rapidly'), findsOneWidget);
      expect(find.text('On scene'), findsOneWidget);

      // Time and actor, for example "Water rising rapidly, 10:42 AM".
      expect(find.textContaining('10:42'), findsOneWidget);
      expect(find.textContaining('AM'), findsNWidgets(5));
      expect(find.text('Nur Aisyah · Resident'), findsOneWidget);
      expect(find.text('Lead Hassan · Team Lead'), findsOneWidget);
      expect(find.text('Dispatcher Aina · Dispatcher'), findsOneWidget);
      expect(find.text('Responder Lim · Responder'), findsNWidgets(2));
      expect(find.text('ON SCENE'), findsOneWidget);
    });

    testWidgets('shows the date for updates from an earlier day', (
      tester,
    ) async {
      final earlier = DateTime(2026, 12, 1, 9, 30);
      await _pump(
        tester,
        Stream.value([
          _row(
            '1',
            'Old report',
            'resident',
            'resident',
            'Nur Aisyah',
            earlier,
          ),
        ]),
      );

      expect(find.textContaining('1 Dec, 9:30'), findsOneWidget);
    });

    testWidgets('a new update arrives live', (tester) async {
      final stream = Stream<List<Map<String, dynamic>>>.fromIterable([
        [_row('1', 'Case received', 'status', 'dispatcher', 'Aina', at(9, 0))],
        [
          _row('1', 'Case received', 'status', 'dispatcher', 'Aina', at(9, 0)),
          _row(
            '2',
            'Team assigned',
            'status',
            'team_lead',
            'Hassan',
            at(9, 10),
          ),
        ],
      ]);

      await _pump(tester, stream);
      await tester.pump();

      expect(find.text('Case received'), findsOneWidget);
      expect(find.text('Team assigned'), findsOneWidget);
    });

    testWidgets('says so when the case has no updates yet', (tester) async {
      await _pump(tester, Stream.value(const []));

      expect(
        find.text('No updates recorded for this case yet.'),
        findsOneWidget,
      );
    });

    testWidgets('shows a clear message when loading fails', (tester) async {
      await _pump(tester, Stream.error(StateError('offline')));

      expect(find.byKey(const Key('case_timeline_error')), findsOneWidget);
      expect(find.textContaining('offline'), findsNothing);
    });
  });

  group('RQF-374 CaseUpdate model', () {
    test('reads an older resident row that only has note text', () {
      final update = CaseUpdate.fromJson({
        'id': 'a',
        'case_id': 'case-1',
        'note': 'Water is at my knees',
        'update_type': 'resident',
        'actor_name': 'Nur Aisyah',
        'actor_role': 'resident',
        'created_at': '2026-12-17T02:42:00Z',
      });

      expect(update.message, 'Water is at my knees');
      expect(update.formattedRole, 'Resident');
    });
  });
}
