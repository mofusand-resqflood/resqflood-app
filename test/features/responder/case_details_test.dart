// RQF-370: Case Details helpers (status words, who a case is assigned to).
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/case_details_screen.dart';
import 'package:resqflood_app/services/mission_service.dart';
 
void main() {
  group('RQF-370 CaseStatusMap', () {
    test('maps the older case words to mission words and back', () {
      expect(CaseStatusMap.toMission('in_progress'), 'on_the_way');
      expect(CaseStatusMap.toMission('resolved'), 'rescued');
      expect(CaseStatusMap.toMission('assigned'), 'assigned');
      expect(CaseStatusMap.toMission('on_scene'), 'on_scene');
 
      expect(CaseStatusMap.fromMission('on_the_way'), 'in_progress');
      expect(CaseStatusMap.fromMission('rescued'), 'resolved');
      expect(CaseStatusMap.fromMission('transporting'), 'transporting');
    });
 
    test('shows a readable label for every phase', () {
      expect(CaseStatusMap.label('pending'), 'PENDING');
      expect(CaseStatusMap.label('assigned'), 'ASSIGNED');
      expect(CaseStatusMap.label('in_progress'), 'EN ROUTE');
      expect(CaseStatusMap.label('on_scene'), 'ON SCENE');
      expect(CaseStatusMap.label('transporting'), 'TRANSPORTING TO PPS');
      expect(CaseStatusMap.label('resolved'), 'COMPLETED');
      expect(CaseStatusMap.label('something_new'), 'SOMETHING NEW');
    });
 
    test('the mission buttons offer the right next step for a case', () {
      MissionStep? next(String caseStatus) => MissionStatusFlow.nextStep(
        CaseStatusMap.toMission(caseStatus),
      );
 
      expect(next('assigned'), MissionStep.enRoute);
      expect(next('in_progress'), MissionStep.onScene);
      expect(next('on_scene'), MissionStep.transporting);
      expect(next('transporting'), MissionStep.completed);
      expect(next('resolved'), isNull);
    });
  });
 
  group('RQF-370 CaseAccept', () {
    test('assigns the team the responder leads', () {
      expect(
        CaseAccept.pickAssignee(
          userId: 'user-1',
          ledTeamIds: const ['team-9', 'team-10'],
        ),
        'team-9',
      );
    });
 
    test('assigns the responder when they lead no team', () {
      expect(
        CaseAccept.pickAssignee(userId: 'user-1', ledTeamIds: const []),
        'user-1',
      );
    });
  });
}
 