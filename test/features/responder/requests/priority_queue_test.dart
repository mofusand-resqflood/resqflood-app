// RQF-368: priority queue order, status filters and the offline cache.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/requests_screen.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/services/case_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCaseService extends CaseService {
  _FakeCaseService({this.cases = const [], this.fail = false, this.cached});

  final List<RescueCase> cases;
  final bool fail;
  final List<RescueCase>? cached;

  @override
  Stream<List<RescueCase>> getCases() => fail
      ? Stream.error(StateError('offline'))
      : Stream.value(CaseService.sortByPriority(cases));

  @override
  Future<List<RescueCase>> getCachedCases() async =>
      CaseService.sortByPriority(cached ?? const []);
}

RescueCase _case(
  String ref,
  String priority, {
  String status = 'pending',
  String? team,
  int minute = 0,
}) => RescueCase(
  id: ref,
  caseRef: ref,
  title: 'Title $ref',
  priority: priority,
  status: status,
  assignedTeamId: team,
  isDuplicate: false,
  isOfflineSync: false,
  createdAt: DateTime.utc(2026, 12, 15, 10, minute),
);

// Like the 8 sample cases: all priorities, assigned, unassigned and resolved.
final _sample = [
  _case('C-4', 'P4', status: 'resolved', team: 't3'),
  _case('C-3', 'P3'),
  _case('C-1', 'P1'),
  _case('C-2', 'P2', status: 'in_progress', team: 't1'),
  _case('C-5', 'P1', status: 'assigned', team: 't2', minute: 5),
];

Future<void> _open(WidgetTester tester, CaseService service) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: RequestsScreen(caseService: service)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RQF-368 sort order', () {
    test('Critical, High, Medium, Low', () {
      final sorted = CaseService.sortByPriority(_sample);
      expect(sorted.map((c) => c.priority).toList(), [
        'P1',
        'P1',
        'P2',
        'P3',
        'P4',
      ]);
    });

    test('same priority shows the newest case first', () {
      final sorted = CaseService.sortByPriority(_sample);
      expect(sorted.first.caseRef, 'C-5');
      expect(sorted[1].caseRef, 'C-1');
    });

    test('does not change the list it is given', () {
      final copy = List<RescueCase>.of(_sample);
      CaseService.sortByPriority(_sample);
      expect(_sample.map((c) => c.caseRef), copy.map((c) => c.caseRef));
    });
  });

  group('RQF-368 requests screen', () {
    testWidgets('shows cases in priority order with labels', (tester) async {
      await _open(tester, _FakeCaseService(cases: _sample));

      final order = ['C-5', 'C-1', 'C-2', 'C-3', 'C-4'];
      final ys = [
        for (final ref in order) tester.getTopLeft(find.text(ref)).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.text('CRITICAL'), findsNWidgets(2));
      expect(find.text('HIGH'), findsOneWidget);
      expect(find.text('MEDIUM'), findsOneWidget);
      expect(find.text('LOW'), findsOneWidget);
    });

    testWidgets('Unassigned shows only free, open cases', (tester) async {
      await _open(tester, _FakeCaseService(cases: _sample));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Unassigned'));
      await tester.pumpAndSettle();
      expect(find.text('C-1'), findsOneWidget);
      expect(find.text('C-3'), findsOneWidget);
      expect(find.text('C-2'), findsNothing);
      expect(find.text('C-4'), findsNothing);
    });

    testWidgets('Active shows assigned cases that are not resolved', (
      tester,
    ) async {
      await _open(tester, _FakeCaseService(cases: _sample));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Active'));
      await tester.pumpAndSettle();
      expect(find.text('C-2'), findsOneWidget);
      expect(find.text('C-5'), findsOneWidget);
      expect(find.text('C-1'), findsNothing);
      expect(find.text('C-4'), findsNothing);
    });

    testWidgets('Resolved shows only resolved cases', (tester) async {
      await _open(tester, _FakeCaseService(cases: _sample));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Resolved'));
      await tester.pumpAndSettle();
      expect(find.text('C-4'), findsOneWidget);
      expect(find.text('C-1'), findsNothing);
    });

    testWidgets('an empty filter says so', (tester) async {
      await _open(tester, _FakeCaseService(cases: [_case('C-1', 'P1')]));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Resolved'));
      await tester.pumpAndSettle();
      expect(find.text('No Resolved cases found.'), findsOneWidget);
    });

    testWidgets('offline: shows the cached cases with a banner', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeCaseService(fail: true, cached: [_case('C-9', 'P2')]),
      );
      expect(find.text('Offline Mode - Showing Cached Cases'), findsOneWidget);
      expect(find.text('C-9'), findsOneWidget);
    });

    testWidgets('offline with nothing cached says so', (tester) async {
      await _open(tester, _FakeCaseService(fail: true));
      expect(find.text('No cached cases available.'), findsOneWidget);
    });
  });
}
