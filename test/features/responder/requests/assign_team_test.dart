// RQF-365: only dispatchers and team leads assign; no double assignment.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/widgets/assign_team_sheet.dart';
import 'package:resqflood_app/models/team.dart';
import 'package:resqflood_app/services/case_service.dart';

class _FakeCaseService extends CaseService {
  _FakeCaseService({this.teams = const [], this.assignError});

  final List<Team> teams;
  final String? assignError;
  final assigned = <String>[];

  @override
  Future<List<Team>> getAvailableTeams() async => teams;

  @override
  Future<void> assignTeam({
    required String caseId,
    required String teamId,
  }) async {
    if (assignError != null) throw Exception(assignError);
    assigned.add('$caseId:$teamId');
  }
}

const _alpha = Team(
  id: 't1',
  name: 'Alpha Boat Team',
  zoneName: 'Zone A',
  status: 'available',
);

Future<void> _open(WidgetTester tester, CaseService service) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AssignTeamSheet(
          caseId: 'case-1',
          caseRef: 'CASE-001',
          caseService: service,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('RQF-365 permission check', () {
    test('a dispatcher and a team lead may assign', () {
      expect(() => CaseService.ensureCanAssign('dispatcher'), returnsNormally);
      expect(() => CaseService.ensureCanAssign('team_lead'), returnsNormally);
    });

    test('every other role is refused', () {
      for (final role in [
        'first_responder',
        'field_responder',
        'resident',
        'shelter_manager',
        null,
      ]) {
        expect(
          () => CaseService.ensureCanAssign(role),
          throwsA(
            predicate(
              (e) => e.toString().contains('Only dispatchers and team leads'),
            ),
          ),
          reason: 'role $role must be refused',
        );
      }
    });
  });

  group('RQF-365 double assignment', () {
    test('a free case can be assigned', () {
      expect(
        () => CaseService.ensureNotAssigned({'assigned_team_id': null}),
        returnsNormally,
      );
    });

    test('a case that already has a team is refused', () {
      expect(
        () => CaseService.ensureNotAssigned({'assigned_team_id': 't9'}),
        throwsA(
          predicate((e) => e.toString().contains('already been assigned')),
        ),
      );
    });

    test('a missing case is reported', () {
      expect(
        () => CaseService.ensureNotAssigned(null),
        throwsA(predicate((e) => e.toString().contains('Case not found'))),
      );
    });
  });

  group('RQF-365 assign team sheet', () {
    testWidgets('lists the available teams', (tester) async {
      await _open(tester, _FakeCaseService(teams: [_alpha]));
      expect(find.text('Assign Team to CASE-001'), findsOneWidget);
      // The name shows in the suggestion card and in the team list.
      expect(find.text('Alpha Boat Team'), findsWidgets);
      expect(find.text('Zone: Zone A'), findsOneWidget);
    });

    testWidgets('no available teams says so', (tester) async {
      await _open(tester, _FakeCaseService());
      expect(find.text('No available teams found.'), findsOneWidget);
    });

    testWidgets('Assign sends the case and the team', (tester) async {
      final service = _FakeCaseService(teams: [_alpha]);
      await _open(tester, service);
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();
      expect(service.assigned, ['case-1:t1']);
    });

    testWidgets('a refused assignment shows the reason and stays open', (
      tester,
    ) async {
      final service = _FakeCaseService(
        teams: [_alpha],
        assignError: 'This case has already been assigned to a team.',
      );
      await _open(tester, service);
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();
      expect(
        find.text('This case has already been assigned to a team.'),
        findsOneWidget,
      );
      expect(find.text('Zone: Zone A'), findsOneWidget);
    });
  });
}
