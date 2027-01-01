import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/shell/profile_sheet.dart';
import 'package:resqflood_app/features/responder/teams/teams_screen.dart';
import 'package:resqflood_app/services/duty_status_service.dart';

class _FakeDutyStatusService extends DutyStatusService {
  _FakeDutyStatusService({
    this.onDuty = true,
    this.failLoad = false,
    this.failSave = false,
    this.team,
  });

  bool onDuty;
  bool failLoad;
  bool failSave;
  MyTeamInfo? team;
  int saveCalls = 0;

  @override
  Future<bool> getMyDutyStatus() async {
    if (failLoad) throw StateError('load failed');
    return onDuty;
  }

  @override
  Future<bool> setMyDutyStatus(bool value) async {
    saveCalls++;
    if (failSave) throw StateError('save failed');
    onDuty = value;
    return onDuty;
  }

  @override
  Future<MyTeamInfo?> getMyTeam() async => team;
}

Widget _sheet(
  _FakeDutyStatusService duty, {
  Future<void> Function()? onSignOut,
}) {
  return MaterialApp(
    home: Scaffold(
      body: ProfileSheet(
        dutyStatusService: duty,
        stationId: 'STN-01',
        memberId: 'MEM-12',
        fullName: 'Afina Soleha',
        onSignOut: onSignOut,
      ),
    ),
  );
}

bool _switchValue(WidgetTester tester) {
  return tester
      .widget<SwitchListTile>(find.byKey(const Key('responder_duty_switch')))
      .value;
}

void main() {
  group('RQF-360 ProfileSheet duty status', () {
    testWidgets('shows name, member ID, team and the saved duty status', (
      tester,
    ) async {
      final duty = _FakeDutyStatusService(
        onDuty: false,
        team: const MyTeamInfo(teamName: 'Alpha Team', stationName: 'STN-01'),
      );

      await tester.pumpWidget(_sheet(duty));
      await tester.pumpAndSettle();

      expect(find.text('Afina Soleha'), findsOneWidget);
      expect(find.textContaining('ID MEM-12'), findsOneWidget);
      expect(find.textContaining('Team: Alpha Team'), findsOneWidget);
      expect(_switchValue(tester), isFalse);
    });

    testWidgets('says the team is not assigned when there is none', (
      tester,
    ) async {
      await tester.pumpWidget(_sheet(_FakeDutyStatusService()));
      await tester.pumpAndSettle();

      expect(find.textContaining('Team: not assigned yet'), findsOneWidget);
    });

    testWidgets('saves the new duty status when the switch is toggled', (
      tester,
    ) async {
      final duty = _FakeDutyStatusService(onDuty: false);

      await tester.pumpWidget(_sheet(duty));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('responder_duty_switch')));
      await tester.pumpAndSettle();

      expect(duty.saveCalls, 1);
      expect(duty.onDuty, isTrue);
      expect(_switchValue(tester), isTrue);
      expect(find.text('You are now On Duty.'), findsOneWidget);
    });

    testWidgets('keeps the old status when saving fails', (tester) async {
      final duty = _FakeDutyStatusService(onDuty: false, failSave: true);

      await tester.pumpWidget(_sheet(duty));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('responder_duty_switch')));
      await tester.pumpAndSettle();

      expect(_switchValue(tester), isFalse);
      expect(
        find.text('Duty status could not be saved. Please retry.'),
        findsOneWidget,
      );
    });

    testWidgets('disables the switch and offers Retry when loading fails', (
      tester,
    ) async {
      final duty = _FakeDutyStatusService(failLoad: true);

      await tester.pumpWidget(_sheet(duty));
      await tester.pumpAndSettle();

      final tile = tester.widget<SwitchListTile>(
        find.byKey(const Key('responder_duty_switch')),
      );
      expect(tile.onChanged, isNull);
      expect(find.byKey(const Key('responder_duty_retry')), findsOneWidget);

      duty.failLoad = false;
      await tester.tap(find.byKey(const Key('responder_duty_retry')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('responder_duty_retry')), findsNothing);
      expect(_switchValue(tester), isTrue);
    });

    testWidgets('Sign Out asks for confirmation first', (tester) async {
      var signOutCalls = 0;

      await tester.pumpWidget(
        _sheet(
          _FakeDutyStatusService(),
          onSignOut: () async {
            signOutCalls++;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('responder_sign_out_button')));
      await tester.pumpAndSettle();

      expect(find.text('Sign out?'), findsOneWidget);
      expect(signOutCalls, 0);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Sign out?'), findsNothing);
      expect(signOutCalls, 0);

      await tester.tap(find.byKey(const Key('responder_sign_out_button')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign Out'),
        ),
      );
      await tester.pumpAndSettle();

      expect(signOutCalls, 1);
    });
  });

  group('RQF-360 TeamsScreen duty status', () {
    testWidgets('shows the saved duty status and the team', (tester) async {
      final duty = _FakeDutyStatusService(
        onDuty: true,
        team: const MyTeamInfo(teamName: 'Alpha Team', stationName: 'STN-01'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TeamsScreen(dutyStatusService: duty)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('teams_duty_text'))).data,
        'On Duty',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('teams_team_text'))).data,
        'Alpha Team',
      );
    });

    testWidgets('shows Off Duty and a message when there is no team', (
      tester,
    ) async {
      final duty = _FakeDutyStatusService(onDuty: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TeamsScreen(dutyStatusService: duty)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('teams_duty_text'))).data,
        'Off Duty',
      );
      expect(find.text('You are not assigned to a team yet.'), findsOneWidget);
    });

    testWidgets('shows an error with Retry when the status cannot load', (
      tester,
    ) async {
      final duty = _FakeDutyStatusService(failLoad: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TeamsScreen(dutyStatusService: duty)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Unable to load your saved duty status.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
