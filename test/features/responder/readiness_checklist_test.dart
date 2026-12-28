// RQF-390: pre-shift readiness checklist with a team lead account.
// No network or Supabase is used.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/teams/widgets/equipment_inventory_list.dart';
import 'package:resqflood_app/models/equipment_item.dart';
import 'package:resqflood_app/services/equipment_service.dart';

EquipmentItem item({String readiness = 'unchecked', bool available = true}) {
  return EquipmentItem(
    id: 'boat-1',
    name: 'Rescue Boat',
    category: 'boat',
    teamId: 'alpha',
    teamName: 'Alpha Boat Team',
    quantity: 1,
    isAvailable: available,
    readinessStatus: readiness,
  );
}

EquipmentService service(
  List<Map<String, dynamic>> writes, {
  String role = 'team_lead',
  List<EquipmentItem> items = const [],
  bool ownUnit = true,
}) {
  return EquipmentService(
    roleReader: () async => role,
    streamLoader: () => Stream.value(items),
    writer: (id, values) async {
      writes.add(values);
      return ownUnit
          ? [
              {'id': id},
            ]
          : [];
    },
  );
}

Future<void> submit(
  EquipmentService service,
  EquipmentItem item, {
  bool jackets = true,
}) {
  return service.submitReadinessChecklist(
    item: item,
    fuelBatteryOk: true,
    lifeJacketsOk: jackets,
    firstAidOk: true,
    commsOk: true,
  );
}

void main() {
  test('one failed check blocks the item from dispatch', () async {
    final writes = <Map<String, dynamic>>[];
    await submit(service(writes), item(), jackets: false);

    expect(writes.single['readiness_status'], 'low_readiness');
    expect(writes.single['is_available'], isFalse);
    expect(writes.single['last_readiness_check_at'], isNotNull);
    expect(
      EquipmentService.pickTeam(
        items: [item(readiness: 'low_readiness')],
        required: const ['boat'],
        availableTeamIds: const {'alpha'},
      ),
      isNull,
    );
  });

  test('passing again frees only what a failed check blocked', () async {
    final writes = <Map<String, dynamic>>[];
    await submit(service(writes), item(readiness: 'unready', available: false));
    await submit(service(writes), item(available: false));

    expect(writes.first['is_available'], isTrue);
    // Unavailable for another reason (for example maintenance).
    expect(writes.last.containsKey('is_available'), isFalse);
  });

  test('other roles and other units are refused', () async {
    final writes = <Map<String, dynamic>>[];
    await expectLater(
      submit(service(writes, role: 'first_responder'), item()),
      throwsException,
    );
    expect(writes, isEmpty);
    await expectLater(
      submit(service(writes, ownUnit: false), item()),
      throwsException,
    );
  });

  testWidgets('team lead submits, then updates the checklist', (tester) async {
    final writes = <Map<String, dynamic>>[];
    final stream = StreamController<List<EquipmentItem>>();
    addTearDown(stream.close);
    final equipment = EquipmentService(
      roleReader: () async => 'team_lead',
      streamLoader: () => stream.stream,
      writer: (id, values) async {
        writes.add(values);
        stream.add([
          item(
            readiness: values['readiness_status'] as String,
            available: values['is_available'] as bool? ?? true,
          ),
        ]);
        return [
          {'id': id},
        ];
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentInventoryList(service: equipment, canEdit: true),
          ),
        ),
      ),
    );
    stream.add([item()]);
    await tester.pumpAndSettle();

    Future<void> check(List<String> ticks) async {
      await tester.tap(find.byKey(const Key('equipment_checklist_boat-1')));
      await tester.pumpAndSettle();
      for (final tick in ticks) {
        await tester.tap(find.byKey(Key(tick)));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('readiness_save')));
      await tester.pumpAndSettle();
    }

    await check(['check_fuel']);
    expect(writes.last['readiness_status'], 'unready');
    expect(find.text('UNAVAILABLE'), findsOneWidget);
    expect(
      find.byKey(const Key('equipment_readiness_warning')),
      findsOneWidget,
    );

    await check([
      'check_fuel',
      'check_jackets',
      'check_first_aid',
      'check_comms',
    ]);
    expect(writes.last['readiness_status'], 'ready');
    expect(find.text('AVAILABLE'), findsOneWidget);
    expect(find.byKey(const Key('equipment_readiness_warning')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
