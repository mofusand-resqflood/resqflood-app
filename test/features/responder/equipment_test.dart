// RQF-380: equipment inventory model, service rules, list and AI suggestion.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/requests/widgets/team_suggestion_card.dart';
import 'package:resqflood_app/features/responder/teams/widgets/equipment_inventory_list.dart';
import 'package:resqflood_app/models/equipment_item.dart';
import 'package:resqflood_app/models/rescue_case.dart';
import 'package:resqflood_app/models/team.dart';
import 'package:resqflood_app/services/equipment_service.dart';
 
EquipmentItem item(
  String id,
  String category,
  String teamId, {
  int quantity = 1,
  bool available = true,
  String teamName = 'Alpha Boat Team',
}) {
  return EquipmentItem(
    id: id,
    name: 'Item $id',
    category: category,
    teamId: teamId,
    quantity: quantity,
    isAvailable: available,
    teamName: teamName,
  );
}
 
RescueCase caseWithTitle(String title) {
  return RescueCase(
    id: 'c1',
    caseRef: 'REQ-1',
    title: title,
    priority: 'P1',
    status: 'pending',
    isDuplicate: false,
    isOfflineSync: false,
    createdAt: DateTime(2026, 12, 14),
  );
}
 
Team team(String id, String name) {
  return Team(id: id, name: name, zoneName: 'Zone', status: 'available');
}
 
EquipmentService fakeService(
  List<EquipmentItem> items, {
  String? role = 'team_lead',
  EquipmentWriter? writer,
}) {
  return EquipmentService(
    streamLoader: () => Stream.value(items),
    roleReader: () async => role,
    writer: writer,
  );
}
 
void main() {
  group('EquipmentItem', () {
    test('reads a database row and labels the category', () {
      final parsed = EquipmentItem.fromJson({
        'id': 'e1',
        'name': 'Rescue Boat',
        'category': 'boat',
        'team_id': 't1',
        'quantity': 2,
        'is_available': true,
        'team_name': 'Alpha Boat Team',
      });
 
      expect(parsed.categoryLabel, 'Boat');
      expect(parsed.quantity, 2);
      expect(parsed.teamName, 'Alpha Boat Team');
      expect(parsed.isReadyForDeployment, isTrue);
    });
 
    test('uses safe defaults for a thin row', () {
      final parsed = EquipmentItem.fromJson({'id': 'e2'});
 
      expect(parsed.category, 'general');
      expect(parsed.quantity, 0);
      expect(parsed.isReadyForDeployment, isFalse);
    });
 
    test('is not ready when unavailable or out of stock', () {
      expect(item('a', 'boat', 't1', available: false).isReadyForDeployment,
          isFalse);
      expect(item('b', 'boat', 't1', quantity: 0).isReadyForDeployment,
          isFalse);
    });
  });
 
  group('EquipmentService without Supabase', () {
    test('gives an error stream instead of crashing', () async {
      await expectLater(
        EquipmentService().watchEquipment(),
        emitsError(isA<Exception>()),
      );
    });
  });
 
  group('AI suggestion rules', () {
    test('flood and trapped cases need a boat and life jackets', () {
      expect(
        EquipmentService.requiredCategories('Family trapped on roof'),
        ['boat', 'life_jackets'],
      );
    });
 
    test('medical cases need a medical kit, others a 4WD truck', () {
      expect(EquipmentService.requiredCategories('Injured elder'),
          ['medical_kit']);
      expect(EquipmentService.requiredCategories('Road blocked'),
          ['4wd_truck']);
    });
 
    test('picks the team with the most ready gear', () {
      final picked = EquipmentService.pickTeam(
        items: [
          item('a', 'boat', 't1', quantity: 1),
          item('b', 'life_jackets', 't1', quantity: 10),
          item('c', 'boat', 't2', quantity: 1),
        ],
        required: ['boat', 'life_jackets'],
        availableTeamIds: {'t1', 't2'},
      );
      expect(picked, 't1');
    });
 
    test('skips unavailable gear and teams that cannot be assigned', () {
      final picked = EquipmentService.pickTeam(
        items: [
          item('a', 'boat', 't1', quantity: 5, available: false),
          item('b', 'boat', 't2', quantity: 0),
          item('c', 'boat', 't3', quantity: 1),
        ],
        required: ['boat'],
        availableTeamIds: {'t1', 't2'},
      );
      expect(picked, isNull);
    });
 
    test('suggestTeamForCase reads the inventory stream', () async {
      final service = fakeService([item('a', 'boat', 't1')]);
      final picked = await service.suggestTeamForCase(
        caseWithTitle('Flood water rising'),
        availableTeamIds: {'t1'},
      );
      expect(picked, 't1');
    });
  });
 
  group('updateEquipment', () {
    test('a team lead update sends quantity and availability', () async {
      Map<String, dynamic>? sent;
      final service = fakeService(
        const [],
        writer: (id, values) async {
          sent = values;
          return [
            {'id': id},
          ];
        },
      );
 
      await service.updateEquipment(
        equipmentId: 'e1',
        quantity: 4,
        isAvailable: false,
      );
 
      expect(sent!['quantity'], 4);
      expect(sent!['is_available'], isFalse);
      expect(sent!['updated_at'], isNotNull);
    });
 
    test('a first responder cannot update', () async {
      final service = fakeService(const [], role: 'first_responder');
      await expectLater(
        service.updateEquipment(
          equipmentId: 'e1',
          quantity: 1,
          isAvailable: true,
        ),
        throwsA(isA<Exception>()),
      );
    });
 
    test('a signed-out user cannot update', () async {
      final service = fakeService(const [], role: null);
      await expectLater(
        service.updateEquipment(
          equipmentId: 'e1',
          quantity: 1,
          isAvailable: true,
        ),
        throwsA(isA<Exception>()),
      );
    });
 
    test('negative quantity is refused', () async {
      final service = fakeService(const []);
      await expectLater(
        service.updateEquipment(
          equipmentId: 'e1',
          quantity: -1,
          isAvailable: true,
        ),
        throwsA(isA<Exception>()),
      );
    });
 
    test('an update that matches no row (RLS) is reported', () async {
      final service = fakeService(
        const [],
        writer: (id, values) async => <Map<String, dynamic>>[],
      );
      await expectLater(
        service.updateEquipment(
          equipmentId: 'e1',
          quantity: 1,
          isAvailable: true,
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
 
  group('EquipmentInventoryList', () {
    final items = [
      item('e1', 'boat', 't1'),
      item('e2', 'life_jackets', 't1', quantity: 10),
      item('e3', '4wd_truck', 't2',
          available: false, teamName: 'Beta Land Team'),
    ];
 
    Future<void> show(
      WidgetTester tester,
      EquipmentService service, {
      required bool canEdit,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EquipmentInventoryList(service: service, canEdit: canEdit),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
 
    testWidgets('groups items by unit with quantity and availability',
        (tester) async {
      await show(tester, fakeService(items), canEdit: false);
 
      expect(find.text('Alpha Boat Team'), findsOneWidget);
      expect(find.text('Beta Land Team'), findsOneWidget);
      expect(find.text('Boat · Qty: 1'), findsOneWidget);
      expect(find.text('Life Jackets · Qty: 10'), findsOneWidget);
      expect(find.text('AVAILABLE'), findsNWidgets(2));
      expect(find.text('UNAVAILABLE'), findsOneWidget);
    });
 
    testWidgets('shows a message when the inventory cannot load',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EquipmentInventoryList(service: EquipmentService()),
          ),
        ),
      );
      await tester.pumpAndSettle();
 
      expect(find.textContaining('Error loading equipment'), findsOneWidget);
    });
 
    testWidgets('view-only users do not see the edit button', (tester) async {
      await show(tester, fakeService(items), canEdit: false);
      expect(find.byKey(const Key('equipment_edit_e1')), findsNothing);
    });
 
    testWidgets('a team lead edits quantity and saves', (tester) async {
      Map<String, dynamic>? sent;
      final service = fakeService(
        items,
        writer: (id, values) async {
          sent = values;
          return [
            {'id': id},
          ];
        },
      );
      await show(tester, service, canEdit: true);
 
      await tester.tap(find.byKey(const Key('equipment_edit_e1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('equipment_qty_plus')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('equipment_save')));
      await tester.pumpAndSettle();
 
      expect(sent!['quantity'], 2);
      expect(sent!['is_available'], isTrue);
      expect(find.text('Inventory updated.'), findsOneWidget);
    });
 
    testWidgets('a refused update shows the message and keeps the dialog',
        (tester) async {
      final service = fakeService(
        items,
        writer: (id, values) async => <Map<String, dynamic>>[],
      );
      await show(tester, service, canEdit: true);
 
      await tester.tap(find.byKey(const Key('equipment_edit_e1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('equipment_save')));
      await tester.pumpAndSettle();
 
      expect(
        find.text('You can only update the equipment of your own unit.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('equipment_save')), findsOneWidget);
    });
  });
 
  group('TeamSuggestionCard', () {
    Future<void> showCard(
      WidgetTester tester,
      EquipmentService service,
      List<Team> teams,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeamSuggestionCard(
              rescueCase: caseWithTitle('Flood water rising'),
              teams: teams,
              service: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
 
    testWidgets('suggests the team that has the gear', (tester) async {
      await showCard(
        tester,
        fakeService([item('a', 'boat', 't1')]),
        [team('t1', 'Alpha Boat Team'), team('t2', 'Beta Land Team')],
      );
 
      expect(find.byKey(const Key('suggestion_team')), findsOneWidget);
      expect(find.text('AI Suggestion: Alpha Boat Team'), findsOneWidget);
    });
 
    testWidgets('warns when no team has ready gear', (tester) async {
      await showCard(
        tester,
        fakeService([item('a', 'boat', 't1', available: false)]),
        [team('t1', 'Alpha Boat Team')],
      );
 
      expect(find.byKey(const Key('suggestion_none')), findsOneWidget);
      expect(find.text('No equipped team available'), findsOneWidget);
    });
 
    testWidgets('never suggests a team that is not in the available list',
        (tester) async {
      await showCard(
        tester,
        fakeService([item('a', 'boat', 't9')]),
        [team('t1', 'Alpha Boat Team')],
      );
 
      expect(find.byKey(const Key('suggestion_none')), findsOneWidget);
    });
  });
}
 