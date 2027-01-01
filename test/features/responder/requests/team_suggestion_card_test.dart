// RQF-372: the suggestion card shows the unit, the equipment and the reason.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/widgets/team_suggestion_card.dart';
import 'package:resqflood_app/models/equipment_item.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/models/team.dart';
import 'package:resqflood_app/services/dispatch_service.dart';
import 'package:resqflood_app/services/equipment_service.dart';

RescueCase deepWaterCase() {
  return RescueCase(
    id: 'c1',
    caseRef: 'REQ-1',
    title: 'Family on the roof',
    priority: 'P1',
    status: 'pending',
    isDuplicate: false,
    isOfflineSync: false,
    createdAt: DateTime(2026, 12, 14),
    headcount: 3,
    aiDepthMinMeters: 1.0,
    aiDepthMaxMeters: 1.2,
  );
}

final teams = [
  Team(
    id: 't-boat',
    name: 'Alpha Boat Team',
    zoneName: 'Zone A',
    status: 'available',
  ),
  Team(
    id: 't-land',
    name: 'Beta Land Team',
    zoneName: 'Zone B',
    status: 'available',
  ),
];

EquipmentItem gear(String id, String category, String teamId) {
  return EquipmentItem(
    id: id,
    name: 'Item $id',
    category: category,
    teamId: teamId,
    quantity: 1,
    isAvailable: true,
  );
}

EquipmentService inventory() {
  return EquipmentService(
    streamLoader: () => Stream.value([
      gear('e1', 'boat', 't-boat'),
      gear('e2', '4wd_truck', 't-land'),
    ]),
  );
}

DispatchService rulesOnly() {
  return DispatchService(remoteCaseRecommender: (c, t, e) async => null);
}

Future<void> showCard(
  WidgetTester tester, {
  required List<Team> teamList,
  DispatchService? dispatch,
  EquipmentService? equipment,
  ValueChanged<String>? onAccept,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TeamSuggestionCard(
            rescueCase: deepWaterCase(),
            teams: teamList,
            dispatchService: dispatch ?? rulesOnly(),
            equipmentService: equipment ?? inventory(),
            onAcceptTeam: onAccept,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String reasonText(WidgetTester tester) {
  return tester.widget<Text>(find.byKey(const Key('suggestion_reason'))).data!;
}

void main() {
  testWidgets('shows the unit, the equipment and the reason', (tester) async {
    await showCard(tester, teamList: teams);

    expect(find.text('Alpha Boat Team'), findsOneWidget);
    expect(find.text('Fibre Rescue Boat'), findsOneWidget);
    expect(find.text('1 available'), findsOneWidget);
    expect(find.text('Rule fallback'), findsOneWidget);
    expect(reasonText(tester), contains('Fibre Rescue Boat'));
  });

  testWidgets('says the stock was not checked when the inventory fails', (
    tester,
  ) async {
    await showCard(tester, teamList: teams, equipment: EquipmentService());

    expect(find.text('Stock not checked'), findsOneWidget);
    expect(reasonText(tester), contains('Stock was not checked'));
  });

  testWidgets('shows the AI badge when the function answers', (tester) async {
    final dispatch = DispatchService(
      remoteCaseRecommender: (c, t, e) async => {
        'recommended_team_id': 't-boat',
        'recommended_team_name': 'Alpha Boat Team',
        'score': 90,
        'reason': 'Alpha has a ready boat for 1.2m water.',
        'source': 'ai',
        'equipment_type': 'Fibre Rescue Boat',
        'equipment_checked': true,
        'equipment_available': true,
        'equipment_quantity': 1,
        'equipment_team_id': 't-boat',
        'equipment_reason': 'A boat is needed.',
      },
    );
    await showCard(tester, teamList: teams, dispatch: dispatch);

    expect(find.text('AI'), findsOneWidget);
    expect(reasonText(tester), 'Alpha has a ready boat for 1.2m water.');
  });

  testWidgets('the accept button sends the suggested team', (tester) async {
    String? accepted;
    await showCard(tester, teamList: teams, onAccept: (id) => accepted = id);

    await tester.tap(find.byKey(const Key('suggestion_accept')));
    await tester.pump();

    expect(accepted, 't-boat');
  });

  testWidgets('no accept button without a handler', (tester) async {
    await showCard(tester, teamList: teams);
    expect(find.byKey(const Key('suggestion_accept')), findsNothing);
  });

  testWidgets('shows a message when there are no teams', (tester) async {
    await showCard(tester, teamList: const []);
    expect(find.byKey(const Key('suggestion_none')), findsOneWidget);
  });
}
