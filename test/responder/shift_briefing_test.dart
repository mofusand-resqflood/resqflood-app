// RQF-383: shift briefing with one full day of sample data.
// No network or Supabase is used.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/reports/shift_briefing_screen.dart';
import 'package:resqflood_app/services/shift_briefing_service.dart';

const day = <String, dynamic>{
  'cases': [
    {
      'case_ref': 'RQ-1',
      'title': 'Family on roof',
      'priority': 'P1',
      'status': 'pending',
      'latest_note': 'Boat could not reach',
    },
    {
      'case_ref': 'RQ-2',
      'title': 'Car stuck',
      'priority': 'P3',
      'status': 'resolved',
    },
  ],
  'open_issues': [
    {
      'case_ref': 'RQ-1',
      'title': 'Family on roof',
      'priority': 'P1',
      'status': 'pending',
    },
  ],
  'road_changes': [
    {
      'road_name': 'Jalan A',
      'status': 'verified',
      'note': 'Obstacle: Fallen Tree',
    },
  ],
  'equipment_problems': [
    {'name': 'Boat 2', 'status': 'maintenance', 'notes': 'Engine stalls'},
  ],
};

ShiftBriefingService service({
  Object? response,
  bool online = true,
  List<Map<String, dynamic>>? saved,
}) {
  return ShiftBriefingService(
    invokeFunction: () async {
      if (response == null) throw Exception('function down');
      return response;
    },
    viewReader: () async {
      if (!online) throw Exception('offline');
      return day;
    },
    rowInserter: (row) async {
      saved?.add(row);
      return 'log-1';
    },
    userIdReader: () => 'user-1',
  );
}

void main() {
  test('falls back to a summary of the logged data only', () async {
    final briefing = await service().generate();

    expect(briefing.usedAi, isFalse);
    for (final expected in [
      'RQ-1: Family on roof',
      'Boat could not reach',
      'Jalan A (verified): Obstacle: Fallen Tree',
      'Boat 2: maintenance - Engine stalls',
      '2. OPEN ISSUES (1)',
    ]) {
      expect(briefing.summaryText, contains(expected));
    }
  });

  test('offline gives an error, not an empty briefing', () async {
    expect(
      service(online: false).generate(),
      throwsA(isA<ShiftBriefingException>()),
    );
  });

  testWidgets('generate, edit, share and save', (tester) async {
    final saved = <Map<String, dynamic>>[];
    final shared = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ShiftBriefingScreen(
          service: service(
            response: {'summary_text': 'AI text', 'used_ai': true, 'data': day},
            saved: saved,
          ),
          sharer: (text) async => shared.add(text),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('generate_briefing_button')));
    await tester.pumpAndSettle();
    expect(find.text('AI summary - check before sending'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('briefing_editor')),
      'Edited text',
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('share_briefing_button')));
    await tester.tap(find.byKey(const Key('share_briefing_button')));
    await tester.pump();
    expect(shared, ['Edited text']);

    await tester.ensureVisible(find.byKey(const Key('save_briefing_button')));
    await tester.tap(find.byKey(const Key('save_briefing_button')));
    await tester.pumpAndSettle();
    expect(saved.single['summary_text'], 'Edited text');
    expect(saved.single['created_by'], 'user-1');
    expect(saved.single['used_ai'], isTrue);
    expect(find.text('Saved'), findsOneWidget);
  });
}
